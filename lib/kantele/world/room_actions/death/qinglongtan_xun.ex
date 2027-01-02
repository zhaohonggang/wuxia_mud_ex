defmodule Kantele.World.RoomActions.Death.Qinglongtan.Xun do
  @moduledoc """
  `d/death/qinglongtan.c` 的 `do_xun`（`add_action("do_xun", "xun")`）。

  - 房间内有青龙：提示"青龙已经现身了，还寻什么呀，赶快战斗吧！"，return 1
  - qinglong < 1：提示"青龙已经被宰了，你再怎么寻也是寻不到的！"，return 1
  - 忙碌：提示"你现在正忙着呢。"，return 1
  - jing < 100 或 qi < 100：提示"你太累了，稍微休息一下吧。"，return 1
  - 否则：广播搜索文案，start_busy(5)，5秒后触发 xun 回调：
    - random(10) < 6：扣 jing/qi 50~100，busy 5，"寻觅了半天…"
    - random(10) < 5：扣 jing/qi 50~100，busy 5，"水藻缠住…"
    - random(10) < 4：扣 jing/qi 300~350 + wound 200~250，busy 5，"头撞岩壁…"
    - 否则：生成青龙 NPC，qinglong - 1，广播青龙现身文案
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @qinglong_key "qinglong"
  @qinglong_npc_id "death:qinglong"
  @xun_delay_ms 5_000

  @already_msg "青龙已经现身了，还寻什么呀，赶快战斗吧！\n"
  @dead_msg "青龙已经被宰了，你再怎么寻也是寻不到的！\n"
  @busy_msg "你现在正忙着呢。\n"
  @tired_jing "你太累了，稍微休息一下吧。\n"
  @tired_qi "你太累了，稍微休息一下吧。\n"

  @search_vision "$N在洞内四处游走，不放过半点蛛丝马迹，仔细的搜寻着洞穴内的一切。\n"
  @fail_vision "$N寻觅了半天，还是没发现青龙出没的迹象，一口气再也憋不住，连忙游到洞的上部换气。\n"
  @algae_vision "结果$N一转身，双脚不小心被岩壁上伸出的水藻缠住，费了好大劲才挣扎开。\n"
  @head_vision "结果$N翻转身体时，“砰”的一声，头撞在了尖突的岩壁上，登时鲜血飞溅，痛得$N“嗷嗷”怪叫不止。\n"
  @appear_vision "\n只听洞穴深处传来震天动地的一声怒嚎，叫声震得你两耳轰鸣，鼓膜隐隐作痛。你周围的碧潭寒水急速卷动，激起滔天波浪，眼前一花，一个庞然大物出现在你面前，四神兽之首的青龙终于现身了。\n\n"

  @impl true
  def run(conn, %{trailing: _arg, room_id: room_id}) do
    character = Helpers.current(conn)

    cond do
      qinglong_present?(room_id) ->
        Helpers.render_to_player(conn, @already_msg)

      not qinglong_available?(room_id) ->
        Helpers.render_to_player(conn, @dead_msg)

      Combat.busy?(character.meta.combat) ->
        Helpers.render_to_player(conn, @busy_msg)

      (character.meta.vitals.jing || 0) < 100 ->
        Helpers.render_to_player(conn, @tired_jing)

      (character.meta.vitals.qi || 0) < 100 ->
        Helpers.render_to_player(conn, @tired_qi)

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @search_vision)
        |> start_busy(character)
        |> schedule_xun(character, room_id)
    end
  end

  defp qinglong_present?(room_id) do
    case Room.npc_characters_by_id(room_id) do
      nil -> false
      npcs -> Enum.any?(npcs, &qinglong?/1)
    end
  end

  defp qinglong?(%{meta: %{aliases: aliases}}) when is_list(aliases),
    do: Enum.member?(aliases, "qing long") or Enum.member?(aliases, "qinglong")

  defp qinglong?(_), do: false

  defp qinglong_available?(room_id) do
    case Room.get_state_by_id(room_id, @qinglong_key) do
      nil -> true
      n when is_integer(n) and n > 0 -> true
      _ -> false
    end
  end

  defp start_busy(conn, character) do
    combat = Combat.start_busy(character.meta.combat || %Combat{}, 5)

    character = %{
      character
      | meta: %{
          character.meta
          | combat: combat
        }
    }

    put_character(conn, character)
  end

  defp schedule_xun(conn, character, room_id) do
    Process.send_after(
      character.pid,
      %Kalevala.Event{
        from_pid: self(),
        topic: "room/qinglongtan_xun",
        data: %{room_id: room_id, character_id: character.id}
      },
      @xun_delay_ms
    )

    conn
  end

  defp put_character(conn, character) do
    Kalevala.Character.Conn.put_character(conn, character)
  end
end
