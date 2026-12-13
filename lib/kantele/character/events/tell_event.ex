defmodule Kantele.Character.TellEvent do
  use Kalevala.Character.Event

  require Logger

  alias Kantele.Character.CommandView
  alias Kantele.Character.Conn
  alias Kantele.Character.TellView

  # LPC tell.c jam_talk：单人 tell_list ≤12 条，累计 ≤32K 字节
  @jam_talk_limit 12
  @jam_talk_max_bytes 32_768

  def interested?(event) do
    match?("characters:" <> _, event.data.channel_name)
  end

  def broadcast(conn, %{data: %{character: character, text: text}}) when character != nil do
    # jam_talk 阻塞队列检查：发送者对该目标的 tell_list 超限则拒绝
    case check_jam_talk(conn, character.id, text) do
      {:ok, new_temp} ->
        # 把更新后的 jam_talk 写回发送者 meta.temp（session 态）
        conn = put_temp_jam_talk(conn, new_temp)

        conn
        |> put_meta(:reply_to, character.name)
        |> assign(:character, character)
        |> assign(:text, text)
        |> render(TellView, "echo")
        |> prompt(CommandView, "prompt", %{})
        |> maybe_idle_tip(character)
        |> publish_message("characters:#{character.id}", text, [], &publish_error/2)

      {:error, msg} ->
        # 队列已满，拒绝 tell
        conn
        |> render(CommandView, "text", %{text: msg})
        |> prompt(CommandView, "prompt", %{})
        |> assign(:prompt, false)
    end
  end

  def broadcast(conn, event) do
    conn
    |> assign(:name, event.data.name)
    |> render(TellView, "character-not-found")
    |> prompt(CommandView, "prompt", %{})
  end

  def echo(conn, event) do
    character = event.data.character

    # LPC tell.c notice_user：将收到的 tell 缓入接收方 temp["tell_list"]，
    # 供 skip 命令回放（对应 LPC query_temp("tell_list")）。
    conn = maybe_record_tell(conn, conn.character, character, event.data.text)

    conn
    |> maybe_put_reply_to(character)
    |> assign(:character, character)
    |> assign(:id, event.data.id)
    |> assign(:text, event.data.text)
    |> render(TellView, "listen")
    |> prompt(CommandView, "prompt", %{})
  end

  # 记录发话人，供 `reply` 命令回话。
  defp maybe_put_reply_to(conn, nil), do: conn
  defp maybe_put_reply_to(conn, character), do: put_meta(conn, :reply_to, character.name)

  # ------------------------------------------------------------------
  # jam_talk 阻塞队列（session 态，存于 sender.meta.temp["jam_talk"]）
  # key: 目标角色 id，value: [%{from: sender_id, text: msg, time: ts}]
  # 限制：单人目标 ≤12 条，累计 ≤32K 字节。超限拒绝新 tell。
  # ------------------------------------------------------------------

  defp check_jam_talk(conn, target_id, text) do
    sender_id = to_string(conn.character.id)
    jam_talk = Map.get(conn.character.meta.temp, "jam_talk", %{})
    entries = Map.get(jam_talk, target_id, [])

    cond do
      length(entries) >= @jam_talk_limit ->
        {:error, "你对该目标的交谈队列已满，请稍后再试。\n"}

      true ->
        total_bytes =
          Enum.reduce(entries, 0, fn e, acc ->
            acc + byte_size(e.text)
          end)

        cond do
          total_bytes + byte_size(text) >= @jam_talk_max_bytes ->
            {:error, "你对该目标的交谈队列已满，请稍后再试。\n"}

          true ->
            entry = %{"from" => sender_id, "text" => text, "time" => System.system_time(:second)}
            new_entries = entries ++ [entry]
            # 保持最多 @jam_talk_limit 条，旧的先移除
            trimmed = Enum.take(new_entries, -@jam_talk_limit)
            new_jam_talk = Map.put(jam_talk, target_id, trimmed)
            {:ok, Map.put(conn.character.meta.temp, "jam_talk", new_jam_talk)}
        end
    end
  end

  defp put_temp_jam_talk(conn, new_temp) do
    character = %{conn.character | meta: %{conn.character.meta | temp: new_temp}}
    put_character(conn, character)
  end

  # idle 提示：目标空闲 ≥120 秒时向发送者提示（需 Conn 端 idle 计时配套）
  defp maybe_idle_tip(conn, character) do
    idle_since = Map.get(character.meta.temp, "idle_since")

    cond do
      is_nil(idle_since) ->
        conn

      true ->
        idle_seconds = System.system_time(:second) - idle_since

        if idle_seconds >= 120 do
          idle_minutes = div(idle_seconds, 60)

          conn
          |> render(CommandView, "text", %{text: "#{character.name}已经发呆 #{idle_minutes} 分钟了。\n"})
          |> prompt(CommandView, "prompt", %{})
        else
          conn
        end
    end
  end

  # ------------------------------------------------------------------
  # tell_list 接收方缓冲（session 态，存于 receiver.meta.temp["tell_list"]）
  # 每条 entry: %{"name" => 发话人名, "id" => 发话人 id, "text" => 讯息}
  # 上限：单人目标 ≤12 条，对齐 LPC jam_talk/tell_list 限制。
  # ------------------------------------------------------------------

  defp maybe_record_tell(conn, receiver, sender, text) do
    tell_list = Map.get(receiver.meta.temp, "tell_list", [])
    entry = %{"name" => sender.name, "id" => sender.id, "text" => text}

    new_list =
      cond do
        length(tell_list) >= 12 ->
          tell_list

        true ->
          tell_list ++ [entry]
      end

    new_temp = Map.put(receiver.meta.temp, "tell_list", new_list)
    new_receiver = %{receiver | meta: %{receiver.meta | temp: new_temp}}
    put_character(conn, new_receiver)
  end

  def subscribe_error(conn, error) do
    Logger.error("Tried to subscribe to the new channel and failed - #{inspect(error)}")
    conn
  end

  def publish_error(conn, error) do
    Logger.error("Tried to publish to a channel and failed - #{inspect(error)}")
    conn
  end
end
