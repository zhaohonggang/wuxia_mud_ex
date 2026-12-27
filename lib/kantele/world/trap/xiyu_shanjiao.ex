defmodule Kantele.World.Trap.XiyuShanjiao do
  @moduledoc """
  天山脚下（`d/xiyu/shanjiao.c::valid_leave`）：

  ```c
  if (! userp(me) && dir == "southwest")
      return 0;
  return ::valid_leave(me, dir);
  ```

  只禁止**非玩家**（NPC）往 southwest 走南疆沙漠；玩家不受影响。
  """

  def evaluate(mover, dir) do
    if dir == "southwest" and not player?(mover) do
      {:block, "", []}
    else
      {:allow, []}
    end
  end

  defp player?(%{meta: %Kantele.Character.PlayerMeta{}}), do: true
  defp player?(%{id: "player:" <> _}), do: true
  defp player?(_), do: false
end
