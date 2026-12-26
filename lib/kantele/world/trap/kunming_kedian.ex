defmodule Kantele.World.Trap.KunmingKedian do
  @moduledoc """
  昆明客栈 `valid_leave`（`d/kunming/kedian.c`）：

  ```c
  if (!me->query_temp("rent_paid") && dir == "westup")
      return notify_fail("元财对你赔笑道：这位客官，请先这里付了钱再上楼住店。\n");
  ```

  `rent_paid` 由 `d/kunming/npc/laoban.c::accept_object` 收 >= 5000 钱时写入
  （见 `Kantele.World.KunmingLaobanAccept`）；离开 `kunming:kedian1` 的
  `eastdown` 出口时由 `RoomLeaveHandlers` 清除。
  """

  @temp_key "rent_paid"
  @deny "元财对你赔笑道：这位客官，请先这里付了钱再上楼住店。\n"

  def evaluate(%{meta: meta} = _mover, dir) do
    paid? = paid?(Map.get(meta, :temp) || %{})

    if dir == "westup" and not paid? do
      {:block, @deny, []}
    else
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
