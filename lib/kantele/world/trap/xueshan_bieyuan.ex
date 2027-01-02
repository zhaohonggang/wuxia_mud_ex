defmodule Kantele.World.Trap.XueshanBieyuan do
  @moduledoc """
  雪山别院 `valid_leave`（`d/xueshan/bieyuan.c`）：

  ```c
  if (me->query("id") == "seng bing" && dir == "east")
      return 0;
  return ::valid_leave(me, dir);
  ```

  「守寺僧兵」不得向东离开别院（进京/出寺），玩家不受影响。LPC 静默 `return 0`
  无提示文案，故 `{:block, "", []}`。
  """

  @guard_names ["seng bing", "守寺僧兵"]

  def evaluate(mover, dir, _room) do
    if dir == "east" and is_guard?(mover) do
      {:block, "", []}
    else
      {:allow, []}
    end
  end

  defp is_guard?(%{name: name}) when is_binary(name), do: name in @guard_names

  defp is_guard?(%{meta: %{aliases: aliases}}) when is_list(aliases),
    do: Enum.any?(aliases, &(&1 in @guard_names))

  defp is_guard?(_), do: false
end
