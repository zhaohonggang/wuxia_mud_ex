defmodule Kantele.World.Item.Needle do
  @moduledoc """
  含沙射影毒针计数（对应 LPC `clone/lonely/sheying.c` 的 `set("zhen", N)`）。

  LPC 里 `zhen` 是**对象上的属性**：`do_shot` 每发一次 `add("zhen", -1)`，
  何铁手 `do_show` 补满时 `set("zhen", 10)` —— 状态跟着**对象实例**走。

  本引擎的物品定义（`%Kalevala.World.Item{}`）是全局共享、只读的，所以与
  `Kantele.World.Item.Liquid` 用同一套两层设计：

  - **定义侧**：`Item.Meta.zhen` 存 `create()` 里的初值（`set("zhen", 10)`）。
  - **运行时侧**：`%Kalevala.World.Item.Instance{}.meta["zhen"]`，每实例独立。

  运行时键缺失时退回定义值，所以**未回填 `zhen` 的物品**与**旧存档里没有该键
  的实例**行为一致（都按「没有毒针概念」处理，`count/2` 返回 0）。

  ## 持久化

  `Kantele.Character.Records` 的 `inventory` 列只存 `item_id`，本模块提供
  `serialize/1` / `restore/2` 让 `zhen` 随背包落盘 —— 只这一个键，不碰
  `:book`（秘籍随机标题按 LPC「驱动重启后重跑 `create()`」的语义每次登录重掷）。
  """

  @key "zhen"

  @doc "定义侧毒针初值（`Item.Meta.zhen`）；非毒针物品返回 nil。"
  def definition(%Kalevala.World.Item{} = item) do
    case Map.get(item, :meta) do
      %{zhen: zhen} when is_integer(zhen) -> zhen
      _ -> nil
    end
  end

  def definition(_), do: nil

  @doc """
  该实例当前剩余的毒针数。

  定义侧也没有 `zhen` 时返回 0（该物品根本不含毒针），调用方据此走
  「你给我看这个干嘛？」分支。
  """
  def count(item, instance) do
    case Map.get(instance_meta(instance), @key) do
      zhen when is_integer(zhen) -> zhen
      _ -> definition(item) || 0
    end
  end

  @doc "该物品是否带毒针概念（定义侧或实例侧有 `zhen`）。"
  def needle_item?(item, instance) do
    is_integer(Map.get(instance_meta(instance), @key)) or is_integer(definition(item))
  end

  @doc "把毒针数写回实例 meta（只写 `zhen` 键，其余 meta 原样保留）。"
  def put_count(instance, zhen) when is_integer(zhen) do
    %{instance | meta: Map.put(instance_meta(instance), @key, zhen)}
  end

  @doc "序列化实例的毒针键，供 `Records` 存进 `inventory` 数组项；无该键返回 `%{}`。"
  def serialize(instance) do
    case Map.get(instance_meta(instance), @key) do
      zhen when is_integer(zhen) -> %{@key => zhen}
      _ -> %{}
    end
  end

  @doc "从存档项恢复毒针键；`entry` 无该键时原样返回实例（旧存档兼容）。"
  def restore(instance, entry) when is_map(entry) do
    case Map.get(entry, @key) do
      zhen when is_integer(zhen) ->
        %{instance | meta: Map.put(instance_meta(instance), @key, zhen)}

      _ ->
        instance
    end
  end

  def restore(instance, _), do: instance

  defp instance_meta(%{meta: meta}) when is_map(meta), do: meta
  defp instance_meta(_), do: %{}
end
