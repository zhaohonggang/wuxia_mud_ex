defmodule Kantele.World.Trap.ZhongzhouMiaojiaHouting do
  @moduledoc """
  苗家后厅 `valid_leave`（`d/zhongzhou/miaojia_houting.c`）：

  ```c
  if (dir == "north" || dir == "south")
  {
      if ((string)me->query("family/family_name") != "中原苗家"
          & objectp(present("miao renfeng", environment(me))))
          return notify_fail("苗人凤眉头微微一皱，喝道：阁下未免太过放肆，是瞧不起苗某人吗？\\n");
  }
  ```

  苗人凤不 `inherit F_GUARDER`，而是直接覆写 `valid_leave` 自定义文案，
  因此走 trap 通道（与 `XueshanFamilyGuard` 同构），不挂 `meta.guarder`
  （避免误激活 `check_enemy` / `kill_enemy` / 携带者盘查）。
  """

  @dirs ["north", "south"]
  @guard "miao renfeng"
  @msg "苗人凤眉头微微一皱，喝道：阁下未免太过放肆，是瞧不起苗某人吗？\n"

  def evaluate(mover, dir, room) do
    if dir in @dirs and family_name(mover) != "中原苗家" and guard_present?(room, @guard) do
      {:block, @msg, []}
    else
      {:allow, []}
    end
  end

  defp guard_present?(room, guard_name) do
    characters = Map.get(room, :characters) || []

    characters =
      if is_map(characters), do: Map.values(characters), else: characters

    Enum.any?(characters, fn c ->
      Map.get(c, :name) == guard_name or
        guard_name in (Map.get(c, :aliases) || []) or
        guard_name in (Map.get(Map.get(c, :meta) || %{}, :aliases) || [])
    end)
  end

  defp family_name(%{meta: %{family: family}}) when is_map(family),
    do: Map.get(family, :name) || Map.get(family, :family_name)

  defp family_name(_), do: nil
end
