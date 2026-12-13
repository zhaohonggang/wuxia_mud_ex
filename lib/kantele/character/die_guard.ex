defmodule Kantele.Character.DieGuard do
  @moduledoc """
  杀戮保护条件 `die_guard`（对应 LPC `kungfu/condition/die_guard.c`）。

  ## LPC 语义

      int dispel() { return 0; }
      int update_condition(object me, int duration) {
          if (duration < 1) {
              tell_object(me, "你的死亡保护期限已满，以后请自己小心了。\\n");
              return 0;
          }
          me->apply_condition("die_guard", duration - 1);
          return 1;
      }

  玩家死亡时 `apply_condition("die_guard", 6000)`，期间免疫被再次击杀（`kill`/`hit`/
  `touxi`/`look` 的 PVP 判定都读 `query_condition("die_guard")`）。本端口把它建模为
  一个纯倒计时 condition：每跳（引擎心跳 1s）`duration` 减一，`< 1` 到期清除。

  ## info 结构

  `%{"duration" => 整数}`（也兼容裸整数 `6000`）。

  ## 已知差异（次要装饰）

  LPC 到期时 `tell_object` 一句「你的死亡保护期限已满……」。本端口 condition daemon
  的 `update_condition/1` 拿不到 conn，无法直接发声；且共享的
  `Conditions.update_condition/2` 契约只支持 `{:expire}`（无消息载荷）。为不改动
  共享契约、不影响其它 condition，这里采用**静默倒计时**——保护窗口机制完整，
  仅到期提示文案缺失（装饰性，非机制）。

  ## 注册

  在 `Kantele.Character.ConditionRegistry` 的 `@daemons` 注册
  `"die_guard" => Kantele.Character.DieGuard`。
  """

  @doc "给 'die_guard' 返回 {:ok, __MODULE__}"
  def daemon("die_guard"), do: {:ok, __MODULE__}
  def daemon(_), do: :error

  @doc "生命周期：每跳 duration 减一，< 1 到期"
  def update_condition(info) do
    d = duration(info) - 1

    if d < 1 do
      {:expire}
    else
      {:continue, %{"duration" => d}}
    end
  end

  @doc "纯计时 condition：无每跳效果"
  def do_effect(state, _cnd, _para), do: {:ok, state}

  @doc "施加时的 info（`%{\"duration\" => n}`）"
  def info(duration) when is_integer(duration), do: %{"duration" => duration}

  defp duration(%{"duration" => d}), do: int(d)
  defp duration(d), do: int(d)

  defp int(n) when is_integer(n), do: n
  defp int(_), do: 0
end
