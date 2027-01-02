defmodule Kantele.World.Trap.LingjiuDamenGuard do
  @moduledoc """
  d/lingjiu/damen.c valid_leave — 独尊厅大门守卫门控（LPC valid_leave）。

  LPC 逻辑（推测）：
    向 north 进独尊厅时，若房间内有「梅剑」或「兰剑」守卫，则拦截。
    其它方向不受影响。

  ex 实现：trap/effect 链路，由 `Kantele.World.Trap.dispatch/3` 调用。
  """

  @block_msg "梅剑冷冷地说道：「此处乃独尊厅大门，非经门主许可，旁人不得入内。」\n"

  @doc """
  mover + dir + room -> `{:allow, effects}` | `{:block, msg, effects}`。

  仅在 `north` 方向且房间内有梅剑/兰剑时阻止；其它方向原样放行。
  """
  def evaluate(%{meta: _meta} = _mover, dir, room) do
    cond do
      dir != "north" ->
        {:allow, []}

      true ->
        characters = Map.get(room, :characters) || %{}

        has_guard =
          Enum.any?(characters, fn {_id, c} ->
            aliases = Map.get(Map.get(c, :meta) || %{}, :aliases) || []
            Enum.member?(aliases, "mei jian") or Enum.member?(aliases, "lan jian")
          end)

        if has_guard do
          {:block, @block_msg, []}
        else
          {:allow, []}
        end
    end
  end
end
