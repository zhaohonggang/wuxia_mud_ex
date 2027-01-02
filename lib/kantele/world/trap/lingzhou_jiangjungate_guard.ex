defmodule Kantele.World.Trap.LingzhouJiangjungateGuard do
  @moduledoc """
  d/lingzhou/jiangjungate.c valid_leave — 大将军府大门守卫门控。

  LPC 逻辑：
    向 south 进大将军府时，若房间内有「校尉」守卫且存活，
    且玩家威望 < 10000 且无「特技/trick」，则拦截。
    其它方向不受影响。

  ex 实现：trap/effect 链路，由 `Kantele.World.Trap.dispatch/3` 调用。
  """

  @block_msg "校尉上前挡住你，朗声说道：这位请回吧。老爷不见客。\n"

  @doc """
  mover + dir + room -> `{:allow, effects}` | `{:block, msg, effects}`。

  仅在 `south` 方向且房间内有校尉、玩家威望<10000、无特技 trick 时阻止；
  其它方向原样放行。
  """
  def evaluate(%{meta: _meta} = mover, dir, room) do
    cond do
      dir != "south" ->
        {:allow, []}

      true ->
        characters = Map.get(room, :characters) || %{}

        has_guard =
          Enum.any?(characters, fn {_id, c} ->
            aliases = Map.get(Map.get(c, :meta) || %{}, :aliases) || []
            Enum.member?(aliases, "xiao wei")
          end)

        guard_present = has_guard
        weiwang = Map.get(Map.get(mover, :stats) || %{}, :weiwang) || 0
        weiwang_low = weiwang < 10000

        no_trick =
          not Kantele.Character.SpecialSkills.owned?(Map.get(mover, :attributes) || %{}, "trick")

        if guard_present and weiwang_low and no_trick do
          {:block, @block_msg, []}
        else
          {:allow, []}
        end
    end
  end
end
