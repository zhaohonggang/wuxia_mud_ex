defmodule Kantele.World.Trap.LingjiuMen2Guard do
  @moduledoc """
  d/lingjiu/men2.c valid_leave — 书房大门守卫门控（LPC valid_leave）。

  LPC 逻辑（推测）：
    向 east 进书房时，若房间内有「竹剑」守卫，则拦截。
    其它方向不受影响。

  ex 实现：trap/effect 链路，由 `Kantele.World.Trap.dispatch/3` 调用。
  """

  @block_msg "竹剑挡住门口，说道：「书房内无要事，请勿擅入。」\n"

  @doc """
  mover + dir + room -> `{:allow, effects}` | `{:block, msg, effects}`。

  仅在 `east` 方向且房间内有竹剑时阻止；其它方向原样放行。
  """
  def evaluate(%{meta: _meta} = _mover, dir, room) do
    cond do
      dir != "east" ->
        {:allow, []}

      true ->
        characters = Map.get(room, :characters) || %{}

        has_guard =
          Enum.any?(characters, fn {_id, c} ->
            aliases = Map.get(Map.get(c, :meta) || %{}, :aliases) || []
            Enum.member?(aliases, "zhu jian")
          end)

        if has_guard do
          {:block, @block_msg, []}
        else
          {:allow, []}
        end
    end
  end
end
