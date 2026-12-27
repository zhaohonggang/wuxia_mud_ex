defmodule Kantele.World.Trap.XiyuNanjiang do
  @moduledoc """
  南疆沙漠（`d/xiyu/nanjiang.c`、`nanjiang1.c`、`nanjiang2.c`、`nanjiang3.c`）
  四间房完全相同的 `valid_leave`：

  ```c
  int valid_leave(object me, string dir)
  {
      int current_water;
      if (!interactive(me)) return ::valid_leave(me, dir);
      current_water = me->query("water");
      if (current_water == 0) {
          write("你已经感到不行了，冥冥中你觉得有人把你抬到天山脚下。\\n");
          me->move(__DIR__"shanjiao");
          me->unconcious();
          return -1;
      }
      if (current_water <= 20) {
          write("你过于缺水，眼冒金星。\\n");
          me->set("water", 0);
      } else me->add("water", -20);
      if (random(2)) {
          me->move(sprintf(__DIR__"nanjiang%d", random(3) + 1));
          return -1;
      }
      return ::valid_leave(me, dir);
  }
  ```

  逐条对齐：
  - `water == 0` → 文案 + 强制送 `xiyu:shanjiao` + 昏迷 + 取消本次移动；
  - `0 < water <= 20` → 「眼冒金星」+ `water = 0`；否则 `water -= 20`；
  - `random(2)` 为一时 `move` 到 `xiyu:nanjiang1..3` 之一并取消移动（迷路）；
  - 非玩家（`!interactive(me)`）完全跳过。

  房间侧通过 UCL `condition = "xiyu_nanjiang(me, dir)"` 标记触发，
  副作用由 `Kantele.Character.TrapEvent` 落地。
  """

  @faint_text "你已经感到不行了，冥冥中你觉得有人把你抬到天山脚下。\n"
  @thirst_text "你过于缺水，眼冒金星。\n"
  @shanjiao "xiyu:shanjiao"

  def evaluate(mover, _dir) do
    if interactive?(mover) do
      water = water_of(mover)

      cond do
        water == 0 ->
          {:block, "", [{:text, @faint_text}, {:force_move, @shanjiao}, {:faint}]}

        true ->
          {water_effects, water} =
            if water <= 20 do
              {[{:text, @thirst_text}, {:set_vitals, %{water: 0}}], 0}
            else
              {[{:set_vitals, %{water: water - 20}}], water - 20}
            end

          if :rand.uniform(2) == 2 do
            dest = "xiyu:nanjiang#{:rand.uniform(3)}"
            {:block, "", water_effects ++ [{:force_move, dest}]}
          else
            {:allow, water_effects}
          end
      end
    else
      {:allow, []}
    end
  end

  def evaluate(_, _), do: {:allow, []}

  defp interactive?(%{meta: %Kantele.Character.PlayerMeta{}}), do: true
  defp interactive?(%{id: "player:" <> _}), do: true
  defp interactive?(_), do: false

  defp water_of(%{meta: %{vitals: vitals}}) when is_map(vitals),
    do: Map.get(vitals, :water, 0) || 0

  defp water_of(_), do: 0
end
