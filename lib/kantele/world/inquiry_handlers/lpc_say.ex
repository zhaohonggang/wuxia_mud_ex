defmodule Kantele.World.InquiryHandlers.LpcSay do
  @moduledoc """
  通用 LPC `say()` / `command("say ...")` / `command("sigh <id>")` /
  `command("nod <id>")` 问询广播（`kind = "lpc_say"`）。

  小昭 `kungfu/class/mingjiao/xiaozhao.c:101-140` 的五个函数式 inquiry 不向
  提问者 `write`，只做房间广播：

  - `ask_wuji`：`command("sigh <id>")` → `say("小昭幽幽地说：……\\n")`
  - `ask_jian` / `ask_gold`：`command("say ……")`
  - `ask_ge`：`command("nod <id>")` → `say("小昭曼声唱道：\\n\\n……\\n\\n")`
  - `ask_qiankun`：两句 `command("say ……\\n")`

  UCL 配置：

      value = {
        kind = "lpc_say"
        say_mode = "raw"          # raw=LPC say() 原文；command=NPC command("say …")
        say = ["……{nl}"]
        emote = {                 # 可选，先于 say 播
          target = "{npc_name}看着你，深深地叹了口气。{nl}"
          others = "{npc_name}看着{name}，深深地叹了口气。{nl}"
        }
      }

  `{nl}` 在 handler 转真实换行（UCL 不接受双反斜杠）；`{npc_name}` /
  `{name}` / `{respect}` 分别替换为 NPC 名、提问者名与 `RANK_D->query_respect`。emote 的 `target` 文案私发给提问者、
  `others` 以 `exclude_actor: true` 广播给房间其他玩家；`say` 则全房间广播
  （对应 LPC `say()` / `command("say")` 的接收列表含 `this_player()`）。
  """

  alias Kantele.World.NpcActions.Helpers

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) == character.id do
      conn
      |> emit_emote(config, data, character)
      |> emit_say(config, data)
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  # LPC `command("sigh <id>")` / `command("nod <id>")`：
  # 提问者看 target 文案；房间其他人看 others 文案（排除提问者避免重复）。
  defp emit_emote(conn, config, data, character) do
    case Map.get(config, "emote") do
      emote when is_map(emote) ->
        npc_name = Map.get(data, :npc_name)
        asker_name = Map.get(data, :asker_name) || character.name
        room_id = Map.get(data, :npc_room_id)

        target = render(Map.get(emote, "target"), npc_name, asker_name)
        others = render(Map.get(emote, "others"), npc_name, asker_name)

        conn =
          if is_binary(target) and byte_size(target) > 0 do
            Helpers.render(conn, target)
          else
            conn
          end

        if is_binary(room_id) and is_binary(others) and byte_size(others) > 0 do
          Helpers.broadcast(conn, room_id, others, exclude_actor: true)
        else
          conn
        end

      _ ->
        conn
    end
  end

  # LPC `say()` 用 raw 原文（含 NPC 自称）；`command("say …")` 由 Helpers.say
  # 补 «NPC说道：» 前缀与行尾换行，所以 command 模式的 UCL 文案不带 {nl}。
  defp emit_say(conn, config, data) do
    room_id = Map.get(data, :npc_room_id)
    npc_name = Map.get(data, :npc_name)
    asker_name = Map.get(data, :asker_name)
    mode = Map.get(config, "say_mode", "command")

    lines =
      case Map.get(config, "say") do
        lines when is_list(lines) -> lines
        line when is_binary(line) -> [line]
        _ -> []
      end

    Enum.reduce(lines, conn, fn line, conn ->
      rendered = render(line, npc_name, asker_name)

      cond do
        not is_binary(room_id) or not is_binary(rendered) or rendered == "" ->
          conn

        mode == "raw" ->
          Helpers.broadcast(conn, room_id, rendered)

        mode in ["command", "say"] ->
          Helpers.say(conn, room_id, npc_name, rendered)

        true ->
          conn
      end
    end)
  end

  defp render(nil, _npc_name, _asker_name), do: nil

  defp render(text, npc_name, asker_name) when is_binary(text) do
    text
    |> String.replace("{npc_name}", to_string(npc_name || ""))
    |> String.replace("{name}", to_string(asker_name || "你"))
    |> String.replace("{respect}", Helpers.respect(nil))
    |> String.replace("{nl}", "\n")
  end

  defp render(_text, _npc_name, _asker_name), do: nil

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
