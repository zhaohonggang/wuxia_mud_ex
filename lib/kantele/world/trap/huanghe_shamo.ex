defmodule Kantele.World.Trap.HuangheShamo do
  @moduledoc """
  西夏沙漠迷阵（`d/huanghe/shamo.c` 与 `d/huanghe/shamo1.c` 的 `valid_leave`）。

  两间房共用完全相同的 `valid_leave`：

  ```c
  int valid_leave(object me, string dir)
  {
      int total_steps = 10;
      if (dir == "north") me->add_temp("shamo/steps", 1);
      if (dir == "south") me->add_temp("shamo/steps", -1);
      if (me->query_temp("shamo/steps") == total_steps) {
          me->move(__DIR__"jingyuan");
          me->delete_temp("shamo/steps");
          write("你走了半天，终于走出了西夏沙漠。\\n");
          return -1;
      }
      if (me->query_temp("shamo/steps") == -total_steps) {
          me->move(__DIR__"qingcheng");
          me->delete_temp("shamo/steps");
          write("你走了半天，终于走出了西夏沙漠。\\n");
          return -1;
      }
      return ::valid_leave(me, dir);
  }
  ```

  与桃花迷阵同构：`north` 累计 +1、`south` -1，满 +10 出至 `huanghe:jingyuan`，
  满 -10 出至 `huanghe:qingcheng`，出阵清计数并 `return -1` 取消普通移动。
  `init()` 的每步扣饮水 10 点 + 口渴广播见 `Kantele.World.RoomItemInit`。
  """

  @total_steps 10
  @steps_key "shamo/steps"
  @escape_msg "你走了半天，终于走出了西夏沙漠。\n"
  @jingyuan "huanghe:jingyuan"
  @qingcheng "huanghe:qingcheng"

  @doc """
  `mover` + `dir` -> `{:allow, effects}` | `{:block, msg, effects}`。
  """
  def evaluate(%{meta: meta}, dir) do
    temp = Map.get(meta, :temp) || %{}
    current = temp_count(temp, @steps_key)

    next =
      cond do
        dir == "north" -> current + 1
        dir == "south" -> current - 1
        true -> current
      end

    cond do
      next == @total_steps ->
        {:block, @escape_msg, [{:delete_temp, @steps_key}, {:force_move, @jingyuan}]}

      next == -@total_steps ->
        {:block, @escape_msg, [{:delete_temp, @steps_key}, {:force_move, @qingcheng}]}

      next == current ->
        {:allow, []}

      true ->
        {:allow, [{:set_temp, @steps_key, next}]}
    end
  end

  def evaluate(_, _), do: {:allow, []}

  defp temp_count(temp, key) do
    case Map.get(temp, key, 0) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end
end
