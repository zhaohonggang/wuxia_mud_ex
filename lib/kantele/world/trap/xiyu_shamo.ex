defmodule Kantele.World.Trap.XiyuShamo do
  @moduledoc """
  西域大沙漠（`d/xiyu/shamo.c` 与继承它的 `shamo1.c`–`shamo10.c`）。

  `shamo.c::valid_leave` 对玩家：

  ```c
  water -= (random(2) + 1) * water / 20 + 5;
  food  -= (random(2) + 1) * food  / 20 + 5;
  if (water < 0) water = 0; if (food < 0) food = 0;
  me->set("water", water); me->set("food", food);
  qi   = me->query("max_qi")   * 5 / 100 + random(10);
  jing = me->query("max_jing") * 5 / 100 + random(10);
  if (me->query("qi") < qi || me->query("jing") < jing) {
      write("你已经感到不行了，冥冥中你觉得有人把你抬到天山脚下。\\n");
      me->move(__DIR__"shanjiao"); me->unconcious(); return -1;
  }
  me->receive_damage("qi", qi); me->receive_damage("jing", jing);
  dest = sprintf("/d/xiyu/shamo%d", random(10) + 1);
  me->move(dest);
  switch (random(3)) { ... 三句随机文案 ... }
  return -1;
  ```

  `shamo1.c` / `shamo10.c` 覆写先于基类执行：
  - `shamo1` 走 `east`：`add_temp("out_shamo", 1) >= 3` → `xiyu:silk4`；
  - `shamo10` 走 `west`：`add_temp("out_shamo", -1) <= -3` → `baituo:gebi`；
  - 出站文案 `你累得半死，终於走出了沙漠。\n` 并 `return -1`；
  - 未达阈值时计数仍保留，继续执行基类沙漠迷阵。

  所有 10 间房在 UCL 里以 `condition = "xiyu_shamo(me, dir)"` 标记，
  由 `Kantele.World.Trap.dispatch/3` 按房间 key 分派。
  """

  @faint_text "你已经感到不行了，冥冥中你觉得有人把你抬到天山脚下。\n"
  @escape_text "你累得半死，终於走出了沙漠。\n"
  @shanjiao "xiyu:shanjiao"
  @silk4 "xiyu:silk4"
  @gebi "baituo:gebi"
  @out_key "out_shamo"

  @lost_texts [
    "你顶着风沙走啊走，还是没有走出沙漠。\n",
    "你望着漫天遍野的黄沙，叹了口气，无精打采的走着。\n",
    "你一步步的往前挪着，早已分不出方向。\n"
  ]

  def evaluate(mover, dir, room) do
    room_key = room |> Map.get(:id, "") |> String.split(":") |> List.last()

    {override_effects, escaped, escaped_dest} = check_override(room_key, dir, temp_of(mover))

    cond do
      escaped ->
        {:block, "", override_effects ++ [{:force_move, escaped_dest}, {:text, @escape_text}]}

      true ->
        {:block, "", override_effects ++ base_effects(mover)}
    end
  end

  # shamo1.c / shamo10.c 的出口计数（LPC add_temp 返回加后值）。
  defp check_override("shamo1", "east", current) do
    next = int_value(current) + 1
    {[{:set_temp, @out_key, next}], next >= 3, @silk4}
  end

  defp check_override("shamo10", "west", current) do
    next = int_value(current) - 1
    {[{:set_temp, @out_key, next}], next <= -3, @gebi}
  end

  defp check_override(_room_key, _dir, _current), do: {[], false, nil}

  defp base_effects(mover) do
    if interactive?(mover) do
      vitals = vitals_of(mover)

      water = drain(Map.get(vitals, :water, 0) || 0)
      food = drain(Map.get(vitals, :food, 0) || 0)

      qi_cost = div((Map.get(vitals, :max_qi, 0) || 0) * 5, 100) + :rand.uniform(10) - 1
      jing_cost = div((Map.get(vitals, :max_jing, 0) || 0) * 5, 100) + :rand.uniform(10) - 1

      cond do
        (Map.get(vitals, :qi, 0) || 0) < qi_cost or
            (Map.get(vitals, :jing, 0) || 0) < jing_cost ->
          [
            {:set_vitals, %{water: water, food: food}},
            {:text, @faint_text},
            {:force_move, @shanjiao},
            {:faint}
          ]

        true ->
          dest = "xiyu:shamo#{:rand.uniform(10)}"

          [
            {:set_vitals, %{water: water, food: food}},
            {:damage, :qi, qi_cost},
            {:damage, :jing, jing_cost},
            {:force_move, dest},
            {:text, Enum.random(@lost_texts)}
          ]
      end
    else
      dest = "xiyu:shamo#{:rand.uniform(10)}"
      [{:force_move, dest}, {:text, Enum.random(@lost_texts)}]
    end
  end

  # LPC `value -= (random(2) + 1) * value / 20 + 5; if (value < 0) value = 0;`
  defp drain(value) do
    max(0, value - (div(:rand.uniform(2) * value, 20) + 5))
  end

  defp temp_of(%{meta: %{temp: temp}}) when is_map(temp), do: Map.get(temp, @out_key)
  defp temp_of(_), do: nil

  defp int_value(n) when is_integer(n), do: n
  defp int_value(_), do: 0

  defp interactive?(%{meta: %Kantele.Character.PlayerMeta{}}), do: true
  defp interactive?(%{id: "player:" <> _}), do: true
  defp interactive?(_), do: false

  defp vitals_of(%{meta: %{vitals: vitals}}) when is_map(vitals), do: vitals
  defp vitals_of(_), do: %{}
end
