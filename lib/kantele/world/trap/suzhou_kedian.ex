defmodule Kantele.World.Trap.SuzhouKedian do
  @moduledoc """
  苏州客店 `valid_leave`（`d/suzhou/kedian.c`）。

  LPC 原文：
  ```c
  if (!me->query_temp("rent_paid") && dir == "up")
      return notify_fail("店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n");
  if (me->query_temp("rent_paid") && dir == "west")
      return notify_fail("店小二跑到门边拦住：客官已经付了银子，怎麽不住店就走了呢！\n旁人还以为小店伺候不周呢！\n");
  return ::valid_leave(me, dir);
  ```

  `rent_paid` 由客店住店流程写入 `meta.temp`，离开 `suzhou:kedian3` 的 `out`
  出口时由 `RoomLeaveHandlers` 清除。
  """

  @temp_key "rent_paid"
  @up_deny "店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n"
  @west_deny "店小二跑到门边拦住：客官已经付了银子，怎麽不住店就走了呢！\n旁人还以为小店伺候不周呢！\n"

  def evaluate(%{meta: meta} = mover, dir) do
    paid? = paid?(Map.get(meta, :temp) || %{})

    cond do
      dir == "up" and not paid? ->
        {:block, @up_deny, []}

      dir == "west" and paid? ->
        {:block, @west_deny, []}

      true ->
        {:allow, []}
    end
  end

  def evaluate(_, _), do: {:allow, []}

  defp paid?(temp) do
    case Map.get(temp, @temp_key) do
      nil -> false
      false -> false
      0 -> false
      _ -> true
    end
  end
end
