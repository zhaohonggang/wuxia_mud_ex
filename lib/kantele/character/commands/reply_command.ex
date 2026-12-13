defmodule Kantele.Character.ReplyCommand do
  @moduledoc """
  回复命令：`reply <讯息` / (对应 LPC cmds/std/reply.c)

  把 `<text>` 回复给最近一个密语你（tell）的人。收到 tell 时，接收方
  `meta.reply_to` 被 TellEvent 写成对方名字。无人密语过时提示，不崩溃。

  守卫检查（与 tell 一致）：
  - 目标在线（Presence.characters()，等价 LPC find_player）
  - 目标未屏蔽发送者（meta.env["no_tell"] 黑名单 / meta.env["can_tell"] 白名单）
  - 阻塞队列未超限（meta.temp["jam_talk"]，等价 LPC jam_talk/tell_list，≤12条/≤32K字节）
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Presence

  def run(conn, %{"text" => text}) do
    case conn.character.meta.reply_to do
      nil ->
        conn
        |> render(CommandView, "text", %{text: "你要回复谁呢？\n"})
        |> prompt(CommandView, "prompt", %{})

      name ->
        target = find_player(name)

        cond do
          is_nil(target) ->
            conn
            |> render(CommandView, "text", %{text: "这个用户没有登录，你无法和他交谈。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          not can_tell?(conn.character, target) ->
            conn
            |> render(CommandView, "text", %{text: "这个人不想听你罗嗦啦。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          not jam_talk_ok?(conn.character, target, text) ->
            # 阻塞队列已满（等价 LPC jam_talk/tell_list 超限）
            conn
            |> render(CommandView, "text", %{text: "你对该目标的交谈队列已满，请稍后再试。\n"})
            |> prompt(CommandView, "prompt", %{})
            |> assign(:prompt, false)

          true ->
            conn
            |> event("tell/send", %{"name" => name, "text" => text})
            |> assign(:prompt, false)
        end
    end
  end

  def run(conn, _params), do: run(conn, %{"text" => ""})

  defp find_player(name) do
    key = name |> String.downcase() |> String.trim()

    Enum.find(Presence.characters(), fn c ->
      cname = to_string(c.name) |> String.downcase()
      cname == key
    end)
  end

  defp can_tell?(sender, target) do
    sender_id = to_string(sender.id)
    no_tell = Map.get(target.meta.env, "no_tell")

    cond do
      no_tell == "all" or no_tell == "ALL" ->
        is_sub?(sender_id, Map.get(target.meta.env, "can_tell"))

      is_list(no_tell) and Enum.member?(no_tell, sender_id) ->
        is_sub?(sender_id, Map.get(target.meta.env, "can_tell"))

      true ->
        true
    end
  end

  defp is_sub?(_id, nil), do: false
  defp is_sub?(id, list) when is_list(list), do: Enum.member?(list, id)
  defp is_sub?(_id, _other), do: false

  # jam_talk 阻塞队列检查（与 tell 一致）：单人目标 ≤12 条，累计 ≤32K 字节
  defp jam_talk_ok?(sender, target, text) do
    target_id = to_string(target.id)
    jam_talk = Map.get(sender.meta.temp, "jam_talk", %{})
    entries = Map.get(jam_talk, target_id, [])

    cond do
      length(entries) >= 12 ->
        false

      true ->
        total_bytes =
          Enum.reduce(entries, 0, fn e, acc ->
            acc + byte_size(Map.get(e, "text", ""))
          end)

        total_bytes + byte_size(text) < 32_768
    end
  end
end
