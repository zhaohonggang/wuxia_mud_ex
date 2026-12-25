defmodule Kantele.World.Trap.XuedaoAvalanche do
  @moduledoc """
  血刀道 sroad7.c ｢大雪山口｣ valid_leave 雪崩陷阱。

  LPC 原文（逐行对应）：

      int valid_leave(object me, string dir)
      {
          if (! playerp(me))
              return ::valid_leave(me, dir);

          if (dir == "southup") {   // 原文笔误，实际出口为 southdown
              message_vision(HIW "\n突然间只听得轰隆一声巨响，$N" HIW
                             "脚下踏了个空，竟然是雪崩了！\n" NOR, me);

              if (me->query_dex() / 2 + random(me->query_dex()) < 13) {
                  me->receive_damage("qi", 70);
                  me->receive_wound("qi", 70);
              }

              tell_object(me, HIW "只见大片的积雪从山峰上奔腾而下，铺"
                                  "天盖地扑来，沿途并夹带了不少岩石。赶"
                                  "紧逃命吧！\n\n" NOR);

              if (me->query_dex() / 2 + random(me->query_dex()) >= 15) {
                  me->move(__DIR__"sroad8");
                  return -1;
              } else {
                  me->move(__DIR__"sroad5");
                  return -1;
              }
          }
          return ::valid_leave(me,dir);
      }

  与 LPC 的差异：

  * 原文判断 `dir == "southup"`，但房间只声明了 `southdown` 出口（指向 sroad8），
    该分支在 LPC 中为死代码（大概是笔误）。ex 中以实际出口 `southdown` 触发，符合原意。
  * `message_vision` → `{:vision, template}`（房间广播，$N → {npc}）
  * `tell_object` → 块阻塞消息（仅行动者可见，见下文 `msg`）
  * `receive_damage/wound("qi", 70)` → `{:damage, :qi, 70}` / `{:wound, :qi, 70}`
  * `me->move(__DIR__"sroad8")` → `{:force_move, "xuedao:sroad8"}`
  * `me->move(__DIR__"sroad5")` → `{:force_move, "xuedao:sroad5"}`
  * `return -1` → 返回 `{:block, msg, effects}`，取消本次普通移动
  * 非玩家（NPC）移动不触发：原 `! playerp(me)` 分支在 ex 中由房间进程仅对角色
    调用 check_traps，无需额外判断。
  * LPC 中两次 `random(me->query_dex())` 是两次独立掷骰，ex 中也分别掷两次。

  判定与副作用拆开：`evaluate/3` 只读 mover.meta（stats.dex），返回 effects 数据，
  由 `Kantele.Character.TrapEvent` 落地（见 `taohua_maze.ex` 同模式）。
  """

  alias Kantele.Character.Stats

  # LPC message_vision(HIW "\n突然间只听得轰隆一声巨响，$N" HIW
  #                    "脚下踏了个空，竟然是雪崩了！\n" NOR, me)
  @avalanche_vision "\n突然间只听得轰隆一声巨响，$N脚下踏了个空，竟然是雪崩了！\n"

  # LPC tell_object(me, HIW "只见大片的积雪从山峰上奔腾而下，铺天盖地扑来，"
  #                   "沿途并夹带了不少岩石。赶紧逃命吧！\n\n" NOR)
  @escape_text "只见大片的积雪从山峰上奔腾而下，铺天盖地扑来，沿途并夹带了不少岩石。赶紧逃命吧！\n\n"

  @southdown "southdown"
  @sroad8 "xuedao:sroad8"
  @sroad5 "xuedao:sroad5"
  @damage_threshold 13
  @escape_threshold 15

  @doc """
  mover（完整角色）+ 方向 -> `{:allow, effects}` | `{:block, msg, effects}`。

  仅在 `southdown` 方向触发雪崩；其它方向原样放行（交给 ::valid_leave）。
  """
  def evaluate(mover, dir, _room) do
    if dir == @southdown do
      run_avalanche(mover)
    else
      {:allow, []}
    end
  end

  defp run_avalanche(%{meta: meta} = _mover) do
    stats = Map.get(meta, :stats) || %{}
    dex = max(Stats.dex(stats), 1)

    # 两次独立掷骰，对应 LPC 里两次 `random(me->query_dex())`。
    damage_roll = div(dex, 2) + :rand.uniform(dex) - 1
    escape_roll = div(dex, 2) + :rand.uniform(dex) - 1

    damage_effects =
      if damage_roll < @damage_threshold do
        [{:damage, :qi, 70}, {:wound, :qi, 70}]
      else
        []
      end

    move_effect =
      if escape_roll >= @escape_threshold do
        {:force_move, @sroad8}
      else
        {:force_move, @sroad5}
      end

    effects =
      [{:vision, @avalanche_vision}] ++ damage_effects ++ [move_effect]

    {:block, @escape_text, effects}
  end
end
