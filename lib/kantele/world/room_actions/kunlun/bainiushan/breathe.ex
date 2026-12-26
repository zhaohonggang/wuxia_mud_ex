defmodule Kantele.World.RoomActions.Kunlun.Bainiushan.Breathe do
  @moduledoc """
  白牛山 `d/kunlun/bainiushan.c::do_breathe` 与 `delete_done`。

  LPC 门序逐项复刻：`marks/wo` → `is_busy` → `marks/done` →
  `liangyi-shengong` 120..199 → `can_improve_skill` → `qi/jing >= 40`，
  然后扣 `random(30)` 精/气、`improve_skill("liangyi-shengong", 10 + con*5 + force/2)`、
  置 `marks/done` 并 `call_out("delete_done", 5, me)`。

  ex 桥接：`improve_skill` 沿用项目统一 `SkillUpgrade.improve/2`（等级 +1，
  对应 LPC 学习点按等级曲线）；`delete_done` 以 `Process.send_after` 投递
  `character/temp_clear` 事件到玩家进程（带 `issued_at` 防旧定时器误清）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.{Combat, LearnGate, PlayerMeta, Records, SkillUpgrade, Stats}
  alias Kantele.World.RoomActions.Helpers

  @skill "liangyi-shengong"
  @no_wo "你深深吸了几口气，只觉得寒气冲进五脏六腑，体内的真气几乎提不起来。\n"
  @busy "你正忙着呢。\n"
  @done "寒风凛冽，你刚运过功，身子正十分虚弱，先好好休息一下吧。\n"
  @too_weak "你内功基底太弱，不可以随意控制内息。\n"
  @too_strong "你的两仪神功已经很强了，无法再通过吐纳来增强功力。\n"
  @no_exp "你的实战经验不足，无法继续吐纳练功。\n"
  @tired "你现在已经很疲倦了，休息一下再来吧息。\n"
  @vision "\n$N集聚体内的两仪真气，深深吸进几口气，又缓缓的将其呼出\n体外。$N只觉得全身透彻清凉心定似水，仿佛已物我浑然一体。\n\n"
  @clear_delay 5000

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = current(conn)
    temp = character.meta.temp || %{}
    stats = character.meta.stats || %Stats{}
    combat = character.meta.combat || %Combat{}
    vitals = character.meta.vitals || %{}
    lvl = Stats.skill(stats, @skill)

    cond do
      is_nil(Map.get(temp, "marks/wo")) ->
        Helpers.render_to_player(conn, @no_wo)

      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, @busy)

      Map.get(temp, "marks/done") ->
        Helpers.render_to_player(conn, @done)

      lvl < 120 ->
        Helpers.render_to_player(conn, @too_weak)

      lvl > 199 ->
        Helpers.render_to_player(conn, @too_strong)

      not LearnGate.can_improve_skill?(stats, @skill) ->
        Helpers.render_to_player(conn, @no_exp)

      (vitals.qi || 0) < 40 or (vitals.jing || 0) < 40 ->
        Helpers.render_to_player(conn, @tired)

      true ->
        apply_breathe(conn, character, room_id, stats, vitals)
    end
  end

  defp apply_breathe(conn, character, room_id, stats, vitals) do
    jing_cost = :rand.uniform(30) - 1
    qi_cost = :rand.uniform(30) - 1

    gain = 10 + (stats.con || 0) * 5 + div(Stats.skill(stats, "force"), 2)
    {stats, _improved} = if gain > 0, do: SkillUpgrade.improve(stats, @skill), else: {stats, 0}

    vitals = %{
      vitals
      | jing: max((vitals.jing || 0) - jing_cost, 0),
        qi: max((vitals.qi || 0) - qi_cost, 0)
    }

    issued_at = System.system_time(:millisecond)

    meta =
      character.meta
      |> Map.put(:stats, stats)
      |> Map.put(:vitals, vitals)
      |> PlayerMeta.put_temp("marks/done", issued_at)

    character = %{character | meta: meta}
    Records.save(character)

    if is_pid(character.pid) do
      Process.send_after(
        character.pid,
        %Event{
          from_pid: self(),
          topic: "character/temp_clear",
          data: %{
            key: "marks/done",
            issued_at: issued_at,
            character_id: character.id
          }
        },
        @clear_delay
      )
    end

    conn
    |> Helpers.broadcast_vision(room_id, @vision)
    |> put_character(character)
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
