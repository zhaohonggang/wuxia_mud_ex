defmodule Kantele.World.RoomActions.Quanzhen.Chanfang3.Jingxiu do
  @moduledoc """
  全真禅房（`d/quanzhen/chanfang3.c`）的 `do_jingxiu` / `jingxiu` / `halt_jingxiu`
  （`add_action("do_jingxiu", "jingxiu")`）。

  LPC `do_jingxiu` 七道门（顺序照原版）：

      busy / fighting / jing < max_jing*7/10 / taoism < 250 /
      参数非整数 / cost >= potential - learned_points / cost < 100

  通过后置 `pending/jingxiu = 1`、`potential_cost = cost`、`short_desc`，
  再 `start_busy(jingxiu, halt_jingxiu)`。

  LPC 的 busy 回调由心跳驱动，ex 无对应回调链；本模块保留 `tick/1` 与
  `halt/1` 两个公开函数（逐字对应 `jingxiu(object me)` / `halt_jingxiu(object me)`），
  由 `run/2` 在同一回合按原版循环推进直至 `potential_cost` 耗尽，
  并保留 `pending/jingxiu` / `potential_cost` / `short_desc` 的全部中间状态。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{Combat, PlayerMeta, Records, SkillUpgrade, Stats}
  alias Kantele.World.RoomActions.Helpers

  @skill "taoism"
  @min_skill 250
  @min_cost 100
  @max_tick 3
  @pending "pending/jingxiu"
  @cost_key "potential_cost"
  @short_desc "正坐在地下冥神静修。"

  @busy "等你忙完了手头的事情再说！\n"
  @fighting "你边打架一边静修？真有你的。\n"
  @low_jing "你现在的精不够，无法静修。\n"
  @low_skill "你对道学心法理解太浅，静修获得不了什么进境。\n"
  @no_arg "你要花多少潜能进行静修？\n"
  @no_potential "你现在没有这么多的潜能！\n"
  @min_cost_msg "你至少要花一百点潜能才能有所进步。\n"

  @start_vision "\n{npc}找了一个地方坐了下来，闭目冥神，开始专心研究道学心法。\n\n"
  @done_vision "{npc}静修完毕，面露微笑，站了起来。\n"
  @halt_self "你睁开眼睛，站了起来。\n"
  @halt_room "慢慢的睁开了双眼，站了起来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    character = Helpers.current(conn)
    combat = character.meta.combat || %Combat{}
    vitals = character.meta.vitals || %{}
    stats = character.meta.stats || %Stats{}
    available_potential = Stats.potential(stats)

    cond do
      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, @busy)

      Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, @fighting)

      (vitals.jing || 0) < div((vitals.max_jing || 0) * 7, 10) ->
        Helpers.render_to_player(conn, @low_jing)

      Stats.skill(stats, @skill) < @min_skill ->
        Helpers.render_to_player(conn, @low_skill)

      true ->
        case parse_cost(arg) do
          nil ->
            Helpers.render_to_player(conn, @no_arg)

          cost when cost >= available_potential ->
            Helpers.render_to_player(conn, @no_potential)

          cost when cost < @min_cost ->
            Helpers.render_to_player(conn, @min_cost_msg)

          cost ->
            meta =
              character.meta
              |> PlayerMeta.put_temp(@pending, 1)
              |> PlayerMeta.put_temp(@cost_key, cost)
              |> Map.put(:short_desc, @short_desc)

            character = %{character | meta: meta}
            Records.save(character)

            conn
            |> put_character(character)
            |> Helpers.broadcast_vision(room_id, @start_vision)
            |> drive_ticks(room_id)
        end
    end
  end

  @doc "LPC `jingxiu(object me)` 单拍：返回 `{:continue, character}` 或 `{:done, character}`。"
  def tick(character) do
    cost = PlayerMeta.get_temp(character.meta, @cost_key, 0) || 0
    tick_cost = if cost > 0, do: min(random(cost) + 1, @max_tick), else: 0

    stats = character.meta.stats || %Stats{}
    c_skill = Stats.skill(stats, @skill)
    add = div(Stats.int(stats), 5) + random(c_skill * tick_cost)

    # 项目统一约定：LPC improve_skill(skill, add) 折算为 +add 级；
    # 首次走 SkillUpgrade.improve 触发 skill_improved 回调，其余批量直加，
    # 避免单次静修循环数万次 notices 累积导致超时。
    stats = bulk_improve(stats, @skill, add)

    stats = Stats.spend_potential(stats, tick_cost)

    meta = PlayerMeta.add_temp(character.meta, @cost_key, -tick_cost)
    remaining = PlayerMeta.get_temp(meta, @cost_key, 0) || 0

    meta =
      if remaining > 0 do
        meta
      else
        meta
        |> PlayerMeta.put_temp(@pending, 0)
        |> Map.put(:short_desc, nil)
      end

    character = %{character | meta: %{meta | stats: stats}}
    Records.save(character)

    if remaining > 0, do: {:continue, character}, else: {:done, character}
  end

  @doc "LPC `halt_jingxiu(object me)`：中断静修并广播起身文案。"
  def halt(conn, room_id) do
    character = Helpers.current(conn)
    name = character.name || character.id

    meta =
      character.meta
      |> PlayerMeta.put_temp(@pending, 0)
      |> PlayerMeta.delete_temp(@cost_key)
      |> Map.put(:short_desc, nil)

    character = %{character | meta: meta}
    Records.save(character)

    conn
    |> put_character(character)
    |> Helpers.render_to_player(@halt_self)
    |> Helpers.broadcast_vision(room_id, name <> @halt_room, exclude_actor: true)
  end

  defp drive_ticks(conn, room_id) do
    character = Helpers.current(conn)

    case tick(character) do
      {:continue, character} ->
        drive_ticks(put_character(conn, character), room_id)

      {:done, character} ->
        Helpers.broadcast_vision(put_character(conn, character), room_id, @done_vision)
    end
  end

  defp bulk_improve(stats, _skill, add) when add <= 0, do: stats

  defp bulk_improve(stats, skill, add) do
    {stats, _improved} = SkillUpgrade.improve(stats, skill)
    skills = Map.update(stats.skills, skill, add, &(&1 + add - 1))
    %{stats | skills: skills}
  end

  defp parse_cost(arg) when is_binary(arg) do
    case Integer.parse(String.trim(arg)) do
      {n, ""} when n >= 0 -> n
      _ -> nil
    end
  end

  defp parse_cost(_), do: nil

  # LPC random(n) → 0..n-1
  defp random(n) when is_integer(n) and n > 0, do: :rand.uniform(n) - 1
  defp random(_), do: 0
end
