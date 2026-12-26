defmodule Kantele.World.Trap.XueshanShenghu do
  @moduledoc """
  圣湖迷阵（`d/xueshan/shenghu.c::valid_leave`）。

  LPC 原文：
  ```c
  if (! userp(me) || fam == "大轮寺" || fam == "血刀门")
      total_steps = 1;
  else {
      me->receive_damage("jing", 5);
      me->receive_wound("jing", 5);
      message_vision("\\n突然间$N发现眼前的景象有些迷乱，不禁觉得头晕目眩。\\n\\n", me);
      total_steps = 5;
  }
  if (dir == "east")  me->add_temp("taohua/steps", 1);
  if (dir == "south") me->add_temp("taohua/steps", -1);
  if (me->query_temp("taohua/steps") == total_steps) {
      me->move(__DIR__"hubian1"); me->delete_temp("taohua/steps");
      write("\\n雾气散开，你的眼前豁然开朗起来。\\n\\n"); return -1;
  }
  if (me->query_temp("taohua/steps") == -total_steps) {
      me->move(__DIR__"tulu3"); me->delete_temp("taohua/steps");
      write("\\n雾气散开，你的眼前豁然开朗起来。\\n\\n"); return -1;
  }
  return ::valid_leave(me, dir);
  ```

  返回 `{:allow, effects}` 或 `{:block, msg, effects}`；副作用经 `trap/effect`
  在玩家进程落地（扣精/创、vision、加减 temp、强制传送）。
  """

  @steps_key "taohua/steps"
  @escape_msg "\n雾气散开，你的眼前豁然开朗起来。\n\n"
  @dizzy_vision "\n突然间{npc}发现眼前的景象有些迷乱，不禁觉得头晕目眩。\n\n"
  @hubian1 "xueshan:hubian1"
  @tulu3 "xueshan:tulu3"

  def evaluate(%{meta: meta} = mover, dir) do
    fam = family_name(mover)
    insider? = fam in ["大轮寺", "血刀门"]
    total_steps = if insider?, do: 1, else: 5

    outsider_effects =
      if insider? do
        []
      else
        [
          {:damage, "jing", 5},
          {:wound, "jing", 5},
          {:vision, @dizzy_vision}
        ]
      end

    current = temp_count(Map.get(meta, :temp) || %{}, @steps_key)

    delta =
      cond do
        dir == "east" -> 1
        dir == "south" -> -1
        true -> 0
      end

    next = current + delta

    cond do
      next == total_steps ->
        {:block, @escape_msg,
         outsider_effects ++ [{:delete_temp, @steps_key}, {:force_move, @hubian1}]}

      next == -total_steps ->
        {:block, @escape_msg,
         outsider_effects ++ [{:delete_temp, @steps_key}, {:force_move, @tulu3}]}

      delta == 0 ->
        {:allow, outsider_effects}

      true ->
        {:allow, outsider_effects ++ [{:set_temp, @steps_key, next}]}
    end
  end

  def evaluate(_, _), do: {:allow, []}

  defp temp_count(temp, key) do
    case Map.get(temp, key, 0) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  defp family_name(%{meta: %{family: family}}) when is_map(family),
    do: Map.get(family, :name) || Map.get(family, :family_name)

  defp family_name(_), do: nil
end
