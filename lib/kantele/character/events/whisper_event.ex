defmodule Kantele.Character.WhisperEvent do
  use Kalevala.Character.Event

  require Logger

  alias Kantele.Character.CommandView
  alias Kantele.Character.WhisperView
  alias Kantele.World.NpcActions.Helpers

  def interested?(event) do
    event.data.type == "whisper" && match?("rooms:" <> _, event.data.channel_name)
  end

  def broadcast(conn, %{data: %{character: character, text: text}}) when character != nil do
    sender = conn.character
    room_id = sender.room_id

    options = [
      type: "whisper",
      meta: %{
        for: character
      }
    ]

    conn
    |> assign(:character, character)
    |> assign(:text, text)
    # 整房广播 type: "whisper"，房间内每人收到；echo/2 靠 id 比较分流：
    # 发送者 → echo（“你在X耳边悄声说道：...”）
    # 目标（玩家） → listen（“X在你的耳边悄声说道：...”）
    # 旁观者 → obscured（“X在Y耳边小声地说了些话。”）
    # 这与 LPC whisper.c tell_room(env, ..., ({me, ob})) 排除发送者+接收者后
    # 分别 tell_object 的语义等价（目标若为 NPC，不走 channel，见下方 relay_whisper）。
    |> publish_message("rooms:#{room_id}", text, options, &publish_error/2)
    |> maybe_relay_whisper(character, sender, text)
  end

  def broadcast(conn, event) do
    conn
    |> assign(:name, event.data.name)
    |> render(WhisperView, "character-not-found")
    |> prompt(CommandView, "prompt", %{})
  end

  def echo(conn, event) do
    conn
    |> assign(:whispering_character, event.acting_character)
    |> assign(:character, event.data.meta.for)
    |> assign(:id, event.data.id)
    |> assign(:text, event.data.text)
    |> render(WhisperView, whisper_view(conn, event))
    |> prompt(CommandView, "prompt", %{})
  end

  defp whisper_view(conn, event) do
    cond do
      conn.character.id == event.acting_character.id ->
        "echo"

      conn.character.id == event.data.meta.for.id ->
        "listen"

      true ->
        "obscured"
    end
  end

  # ------------------------------------------------------------------
  # NPC relay_whisper：LPC whisper.c `ob->relay_whisper(me, msg)`
  #
  # 目标为 NPC（NonPlayerMeta）时，向房间广播 NPC 的反应；玩家目标不走此分支。
  # 未登记的 NPC 返回 nil（不做反应），等价于 LPC 中未定义 relay_whisper 的 NPC
  # 静默不响应。
  # ------------------------------------------------------------------
  defp maybe_relay_whisper(conn, target, sender, text) do
    cond do
      npc?(target) ->
        response = relay_whisper_response(target, sender, text)

        case response do
          nil ->
            conn

          _ ->
            conn
            |> Helpers.broadcast(sender.room_id, "#{target.name}对着#{sender.name}#{response}\n")
        end

      true ->
        conn
    end
  end

  defp npc?(%{meta: meta}), do: match?(%Kantele.Character.NonPlayerMeta{}, meta)
  defp npc?(_), do: false

  # 按 NPC 名分派到具体的 relay_whisper 实现（对应 LPC 各 NPC 文件中的
  # `void relay_whisper(object me, string msg)`）。后续可按 NPC 名逐个补全分支。
  defp relay_whisper_response(%{name: npc_name}, _sender, _text) do
    case npc_name do
      _ -> nil
    end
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
