defmodule Kantele.World.Trap.XueshanFamilyGuard do
  @moduledoc """
  大轮寺侧殿 `valid_leave`（`d/xueshan/cedian1.c`、`d/xueshan/cedian2.c`）。

  嘉木活佛 / 萨木活佛均未 `inherit F_GUARDER`，而是直接在 `valid_leave` 里
  `notify_fail` 自定义文案：

  ```c
  if ((! myfam || myfam["family_name"] != "大轮寺")
      && dir == "northup"
      && objectp(present("jiamu huofo", environment(me))))
      return notify_fail("嘉木活佛说道：尔非大轮寺弟子，不能入内。\n");
  ```

  因此走 trap 通道（按方向 + 守卫在场 + 玩家门派判定），不挂 `meta.guarder`
  （避免误激活 `check_enemy` / `kill_enemy` / 携带者盘查）。
  """

  @rules %{
    "xueshan:cedian1" => %{
      dir: "northup",
      guard: "jiamu huofo",
      msg: "嘉木活佛说道：尔非大轮寺弟子，不能入内。\n"
    },
    "xueshan:cedian2" => %{
      dir: "northup",
      guard: "samu huofo",
      msg: "萨木活佛说道：你非大轮寺弟子，不得入内。\n"
    }
  }

  def evaluate(mover, dir, room) do
    case Map.fetch(@rules, Map.get(room, :id)) do
      :error ->
        {:allow, []}

      {:ok, rule} ->
        if dir == rule.dir and family_name(mover) != "大轮寺" and guard_present?(room, rule.guard) do
          {:block, rule.msg, []}
        else
          {:allow, []}
        end
    end
  end

  defp guard_present?(room, guard_name) do
    Enum.any?(Map.get(room, :characters) || %{}, fn {_id, c} ->
      Map.get(c, :name) == guard_name or
        guard_name in (Map.get(Map.get(c, :meta) || %{}, :aliases) || [])
    end)
  end

  defp family_name(%{meta: %{family: family}}) when is_map(family),
    do: Map.get(family, :name) || Map.get(family, :family_name)

  defp family_name(_), do: nil
end
