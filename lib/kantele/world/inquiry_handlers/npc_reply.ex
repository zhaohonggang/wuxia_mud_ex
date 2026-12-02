defmodule Kantele.World.InquiryHandlers.NpcReply do
  @moduledoc """
  少林道果「修木人/修理/木人」服务型问询（`kind = "npc_reply"`）。

  LPC 源 `dao-guo.c#ask_me/0`（逐条忠实，不简化）：

  1. `!ob->query("family") || fam["family_name"] != "少林派"`
     → `RANK_D->query_respect(ob) + "与本派素无来往，不知此话从何谈起？"`；
  2. `command("say 木人打坏了是吧？ 好吧，我跟你去看看。")`
     → NPC 侧房间广播（玩家侧 `channel_changes`）；
  3. `command("follow " + ob->query("id"))`
     → 双向 `follow/set-leader` / `follow/register` 事件，NPC 真实跟随玩家；
  4. `set_temp("pending/daoguo_repair", 1)` → `meta.temp`（保留旧 atom 标记兼容）；
  5. `return "我们走罢！\\n"` → 玩家侧 text 渲染。

  ## 端口映射

  - `query("family")` → `meta.family.name`（见 `Family.name/1`）
  - `RANK_D->query_respect(ob)` → `NpcActions.Helpers.respect/1`
  - `command("say ...")` → `NpcActions.Helpers.say/4`
  - `command("follow <id>")` → `Kalevala.Event`：`follow/set-leader`（NPC）+
    `follow/register`（玩家）
  - `set_temp("pending/daoguo_repair", 1)` → `meta.temp["pending/daoguo_repair"] = 1`
    （同时保留旧 `meta.temp[:pending_daoguo_repair] = true`）

  ## UCL 配置（道果 inquiries）

      inquiries = [
        { key = "修木人" value = { kind = "npc_reply" } },
        { key = "修理" value = { kind = "npc_reply" } },
        { key = "木人" value = { kind = "npc_reply" } }
      ]

  可选覆盖：`family`、`family_deny`、`vision_name`、`npc_say`、`reply`。
  未配置时全部走 LPC 原文，旧配置零回归。
  """

  import Kalevala.Character.Conn, only: [prompt: 4, put_character: 2, render: 4]

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.Character.Family
  alias Kantele.World.NpcActions.Helpers

  @default_family "少林派"
  @default_family_deny "与本派素无来往，不知此话从何谈起？"
  @default_npc_say "木人打坏了是吧？ 好吧，我跟你去看看。"
  @default_reply "我们走罢！\n"
  @default_npc_name "道果禅师"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id ->
        conn

      not shaolin_disciple?(character, config) ->
        family_denial(conn, character, config)

      true ->
        follow_and_reply(conn, character, config, data)
    end
  end

  def run(conn, _config, _data), do: conn

  # LPC family == "少林派"：family name 存于 meta.family.name
  defp shaolin_disciple?(character, config) do
    expected = Map.get(config, "family") || @default_family

    case Map.get(character.meta || %{}, :family) do
      family when is_map(family) -> Family.name(family) == expected
      _ -> false
    end
  end

  defp family_denial(conn, character, config) do
    text = Map.get(config, "family_deny") || @default_family_deny
    reply(conn, Helpers.respect(character) <> text <> "\n")
  end

  # LPC `command("say ...")` → `command("follow <id>")` → `return "我们走罢！\n"`。
  # say 与 follow 都在玩家进程发起：say 走房间广播频道；follow 用事件落地到
  # 两个角色进程（NPC 记录 leader，玩家登记 follower），顺序与 LPC 一致。
  defp follow_and_reply(conn, character, config, data) do
    npc_name = Map.get(config, "vision_name") || Map.get(data, :npc_name) || @default_npc_name
    room_id = Map.get(data, :npc_room_id)
    npc_pid = Map.get(data, :npc_pid)

    conn = put_repair_temp(conn)
    conn = maybe_npc_say(conn, room_id, npc_name, config)
    conn = maybe_follow(conn, character, data, npc_pid, npc_name, room_id)

    reply(conn, Map.get(config, "reply") || @default_reply)
  end

  defp put_repair_temp(conn) do
    character = current(conn)
    temp = Map.get(character.meta, :temp) || %{}

    temp =
      temp
      # LPC set_temp("pending/daoguo_repair", 1)
      |> Map.put("pending/daoguo_repair", 1)
      # 旧 ex 测试/调用方读 atom 键，保留兼容
      |> Map.put(:pending_daoguo_repair, true)

    put_character(conn, %{character | meta: %{character.meta | temp: temp}})
  end

  defp maybe_npc_say(conn, room_id, npc_name, config) do
    text = Map.get(config, "npc_say") || @default_npc_say

    if is_binary(room_id) and is_binary(text) do
      Helpers.say(conn, room_id, npc_name, text)
    else
      conn
    end
  end

  defp maybe_follow(conn, character, data, npc_pid, npc_name, room_id) do
    if is_pid(npc_pid) do
      npc_ref = %{
        id: Map.get(data, :npc_id),
        pid: npc_pid,
        name: npc_name,
        room_id: room_id
      }

      player_ref = %{
        id: character.id,
        pid: self(),
        name: character.name,
        room_id: character.room_id
      }

      send(npc_pid, %Event{
        from_pid: self(),
        topic: "follow/set-leader",
        data: %{leader: player_ref}
      })

      send(self(), %Event{
        from_pid: self(),
        topic: "follow/register",
        data: %{follower: npc_ref}
      })
    end

    conn
  end

  defp reply(conn, text) when is_binary(text) do
    # UCL 的 Elias 字符串不接受反斜杠，换行在 UCL 里写 {nl}。
    text = String.replace(text, "{nl}", "\n")

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, _text), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
