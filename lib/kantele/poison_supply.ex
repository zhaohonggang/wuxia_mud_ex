defmodule Kantele.PoisonSupply do
  @moduledoc """
  LPC `kungfu/condition/poison-supply.c` 的 ex 实装：蛇每次咬击后通过
  `apply_condition("poison-supply", 1)` 启动，每 tick 恢复 `snake_poison/remain`
  （加 `supply`，封顶 `maximum`），恢满后条件到期移除。

  原 LPC：

      int update_condition(object me, int parameter)
      {
          mapping p = me->query("snake_poison");
          if (! p) return 0;
          p["remain"] = p["remain"] + p["supply"];
          if (p["remain"] > p["maximum"]) {
              p["remain"] = p["maximum"];
              return 0;
          }
          return 1;
      }

  ex 侧以纯函数形态实现：`update_condition/1` 接收 condition info
  （即完整的 `snake_poison` map，含 `level/perhit/maximum/remain/supply/id`），
  返回 `{:continue, new_cond}` 或 `{:expire}`。

  条件由 `SnakeVenom.strike/6` 透出 `poison_supply_info`，在
  `CombatEvent.attacker_cost/2` 中经 `ConditionEvent.grant/3` 落到蛇自身，
  开启 `condition/tick` 心跳。`ConditionEvent.tick_vitals/1` 负责把条件里的
  `remain` 同步回 `meta.env["snake_poison/remain"]`。
  """

  @name "poison-supply"

  @doc "ConditionRegistry 入口：给 `\"poison-supply\"` 返回 `{:ok, PoisonSupply}`"
  def daemon("poison-supply"), do: {:ok, __MODULE__}
  def daemon(_), do: :error

  @doc """
  每 tick 恢复毒液。按 LPC 原样：remain + supply，封顶 maximum，恢满后到期。

  `cond` 形状（来自 `meta.env` 的 `snake_poison/*` 归整）：

      %{"level" => integer, "perhit" => integer, "maximum" => integer,
        "remain" => integer, "supply" => integer, "id" => binary}
  """
  def update_condition(cond) when is_map(cond) do
    remain = int_or(Map.get(cond, "remain"))
    supply = int_or(Map.get(cond, "supply"))
    maximum = int_or(Map.get(cond, "maximum"))

    new_remain = min(remain + supply, maximum)
    new_cond = Map.put(cond, "remain", new_remain)

    if remain + supply > maximum do
      # 恢满：按 LPC return 0，条件到期移除（remain 已写回 maximum）
      {:expire, new_cond}
    else
      {:continue, new_cond}
    end
  end

  def update_condition(_cond), do: {:expire, %{}}

  @doc "条件生效时的立即副作用：poison-supply 无即时效果，仅每 tick 恢复"
  def do_effect(_state, _cnd, _para), do: {:ok, %{}}

  @doc "可驱散（LPC `apply_condition` 可被 `dispel_condition` 清除）"
  def dispel_condition(_info, _ctx), do: :ok

  # ---- internal ----

  defp int_or(value) when is_integer(value), do: value
  defp int_or(_), do: 0
end
