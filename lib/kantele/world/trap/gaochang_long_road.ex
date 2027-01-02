defmodule Kantele.World.Trap.GaochangLongRoad do
  @moduledoc """
  d/gaochang/zoulang2.c valid_raise 长甬道门控（LPC valid_leave）。

  LPC 逻辑：
    if (dir == "north") {
        i = (int)me->query_temp("long_road");
        i = i + 1;
        if (i == 4) {
            me->delete_temp("long_road");
            return 1;          // 第 4 次放行并重置
        } else {
            me->set_temp("long_road", i);
            return notify_fail(...);  // 前 3 次阻止并累计
        }
    }
    // 南行/其它方向：不受影响

  ex 实现：trap/effect 链路，由 `Kantele.World.Trap.dispatch/3` 调用。
  """

  @max_attempts 3
  @block_msg "霎时间，只听前面一个阴森森的声音喝道：“我已经在这里安 安静静地住了一千年，最讨厌人来打扰我。只要有谁敢大胆过 来，就立刻给我死。”你顿时只觉得心底涌气一股寒意，脚下直哆嗦，不禁放慢了脚步。\n"

  @doc """
  mover + dir -> `{:allow, effects}` | `{:block, msg, effects}`。

  仅在 `north` 方向触发计数门控；其它方向原样放行。
  """
  def evaluate(%{meta: meta}, dir) do
    cond do
      dir != "north" ->
        {:allow, []}

      true ->
        temp = Map.get(meta, :temp) || %{}
        count = Map.get(temp, "long_road", 0)

        cond do
          count < @max_attempts ->
            # 前 3 次：阻止，计数 +1，私发提示
            new_count = count + 1

            effects = [
              {:set_temp, "long_road", new_count},
              {:text, @block_msg}
            ]

            {:block, @block_msg, effects}

          true ->
            # 第 4 次：放行，删除计数
            effects = [{:delete_temp, "long_road"}]
            {:allow, effects}
        end
    end
  end
end
