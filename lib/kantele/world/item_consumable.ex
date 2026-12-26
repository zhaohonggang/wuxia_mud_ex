defmodule Kantele.World.Item.Consumable do
  @moduledoc """
  可消耗物品的**每实例**余量（对应 LPC `food_remaining` / `remaining` / `mi_count`）。

  物品定义是全局共享的，吃一口/喝一口不能改到所有玩家，因此与
  `Kantele.World.Item.Liquid` / `Kantele.World.Item.Needle` 同构：

  - 定义侧 `Kalevala.World.Item.meta.<key>` 存 `create()` 给的初值；
  - 运行时余量写 `%Kalevala.World.Item.Instance{}.meta` 的字符串键；
  - 实例键缺失时回落到定义值，旧存档行为不变。
  """

  # #27 `d/gumu/obj/ping.c::create()` 的 `set("jian", 5)`（蜂浆瓶余量）。
  @keys [:food_remaining, :remaining, :mi_count, :jian]

  @doc "定义侧初值；无该概念返回 nil。"
  def definition(%Kalevala.World.Item{} = item, key) when key in @keys do
    meta = Map.get(item, :meta) || %{}

    case Map.get(meta, key) do
      value when is_integer(value) -> value
      _ -> nil
    end
  end

  def definition(_item, _key), do: nil

  @doc "实例当前余量；旧实例无键时回落定义侧。"
  def count(item, instance, key) when key in @keys do
    meta = instance_meta(instance)

    case Map.get(meta, key_to_string(key)) do
      value when is_integer(value) -> value
      _ -> definition(item, key)
    end
  end

  @doc "把余量写回实例 meta（只写该键，其余原样保留）。"
  def put_count(instance, key, value) when key in @keys and is_integer(value) do
    %{instance | meta: Map.put(instance_meta(instance), key_to_string(key), value)}
  end

  @doc "序列化实例余量，供 `Records` 存进背包项；无余量键返回 `%{}`。"
  def serialize(instance) do
    meta = instance_meta(instance)

    Enum.reduce(@keys, %{}, fn key, acc ->
      string_key = key_to_string(key)

      case Map.get(meta, string_key) do
        value when is_integer(value) -> Map.put(acc, string_key, value)
        _ -> acc
      end
    end)
  end

  @doc "从存档项恢复余量；无余量键时原样返回实例（旧存档兼容）。"
  def restore(instance, entry) when is_map(entry) do
    restored =
      Enum.reduce(@keys, %{}, fn key, acc ->
        string_key = key_to_string(key)

        case Map.get(entry, string_key) do
          value when is_integer(value) -> Map.put(acc, string_key, value)
          _ -> acc
        end
      end)

    if restored == %{} do
      instance
    else
      %{instance | meta: Map.merge(instance_meta(instance), restored)}
    end
  end

  def restore(instance, _entry), do: instance

  defp key_to_string(key), do: Atom.to_string(key)

  defp instance_meta(%{meta: meta}) when is_map(meta), do: meta
  defp instance_meta(_), do: %{}
end
