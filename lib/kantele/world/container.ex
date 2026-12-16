defmodule Kantele.World.Container do
  @moduledoc """
  普通容器的每实例内容（严格对齐 LPC `cmds/std/put.c` / `get.c`）。

  LPC 里容器内容是驱动的 `all_inventory(dest)`（嵌套对象树），EX 没有
  对象树，内容拆在两层互为镜像：

  - **嵌入层** `instance.item.meta[:contents]` —— 房间地面上的容器实例
    读它（`apply_trim` 不裁 `instance.item`，见 `Corpse` 既有约定）；
  - **`instance.meta["contents"]`** —— 玩家背包里的容器实例读它
    （备份（`Records`）只存 `item_id`，重建行实例的 `item` 为
    `%ItemNotLoaded{}`，嵌入层恒空，必须有第二层）。

  `place_contents/2` 双写两层是本模块的核心不变量：任何转移只调
  它（或 `Room.take_container_item/3` 的房间内写回），getter 层才
  能保证「背包里的袋子」与「地上的袋子」同一种读法。

  ## 持久化

  与 `Kantele.World.Item.Liquid` 同套路：`serialize/1` / `restore/2`
  只往返 `"contents"` 一个键，挂进 `Records.serialize_inventory_item/1`
  的 inventory 增量列。内容项是子实例（`%Item.Instance{}`），
  序列化成 `%{"item_id" => .., "meta" => ..}` 后重建（子项的
  `item` 留 `%ItemNotLoaded{}`，读定义走 `Item.instance_item/1`）。

  ## 容量双闸（LPC 两层）

  - 命令层计数闸：`cmds/std/put.c` `sizeof(all_inventory(dest)) >=
    MAX_ITEM_CARRIED`（80）—— `count_full?/1`；
  - 移动层重量闸：`feature/move.c` `encumb + weight > max_encumb`
    —— `encumb_full?/2`；目标在祖先环境链外才查（见调用方分流）。

  尸体继续走 `Kantele.World.Corpse`（`is_corpse` 双路兼容），本模块
  只管普通容器（`is_container` 标记或 `is_corpse` 的内容收发共用
  同一存储，读取统一走 `contents/1`）。
  """

  alias Kantele.World.Item, as: WorldItem

  @contents_key "contents"

  # LPC include/globals.h MAX_ITEM_CARRIED（put.c/get.c 容量闸）
  @max_item_carried 80

  @doc "物品定义是否容器（普通标记或尸体——尸体 is_container()=1）"
  def container?(%{meta: meta}) when is_map(meta) do
    truthy?(Map.get(meta, :is_container)) or truthy?(Map.get(meta, :is_corpse)) or
      truthy?(Map.get(meta, "is_container")) or truthy?(Map.get(meta, "is_corpse"))
  end

  def container?(_), do: false

  @doc """
  统一读每实例内容：先 `instance.meta["contents"]` 层、后嵌入层。

  两层都是镜像（`place_contents/2` 双写），任一层非空即以该层为准；
  双读兜底覆盖「只有嵌入层写过」（尸体 `Corpse.put_contents/2` 旧路径）
  与「只有实例层写过」（直改实例的旧存档）的存量数据。
  """
  def contents(%{meta: meta} = instance) when is_map(meta) do
    primary = Map.get(meta, @contents_key) || Map.get(meta, :contents)

    case primary do
      list when is_list(list) and list != [] -> list
      _ -> embedded_contents(instance)
    end
  end

  def contents(instance), do: embedded_contents(instance)

  @doc """
  双写两层内容（本模块的核心不变量）。

  - `instance.meta["contents"]`：背包路径的权威读层 + 落盘增量键；
  - `instance.item.meta[:contents]`：房间路径的权威读层（仅当
    嵌入定义存在且 meta 是 map；`%ItemNotLoaded{}` 跳过嵌入层双写）。

  任一写失败不炸（P7）：畸形实例原样返回。
  """
  def place_contents(instance, contents) when is_map(instance) and is_list(contents) do
    meta = if is_map(Map.get(instance, :meta)), do: Map.get(instance, :meta), else: %{}

    instance
    |> Map.put(:meta, Map.put(meta, @contents_key, contents))
    |> Map.update(:item, nil, &put_embedded(&1, contents))
  end

  def place_contents(instance, _contents), do: instance

  @doc "命令层计数闸：LPC `sizeof(all_inventory(dest)) >= MAX_ITEM_CARRIED`"
  def count_full?(contents) when is_list(contents),
    do: length(contents) >= @max_item_carried

  def count_full?(_), do: false

  @doc """
  移动层重量闸（LPC `feature/move.c`）：当前内容重量 + 待放重量是否超上限。

  `dest_item` 的定义 `meta.max_encumbrance` 为 nil/0 时恒 false
  （视为不设上限：LPC 未 `set_max_encumbrance` 的容器上限为 0，
  但无上限的「容器」在 put 侧根本到不了本闸——玄铁令的
  `is_container` 是注释，普通物品也不是容器）。
  """
  def encumb_full?(dest_item, contents, add_weight)
      when is_map(dest_item) and is_list(contents) and is_integer(add_weight) do
    case Map.get(dest_item.meta || %{}, :max_encumbrance) do
      max when is_integer(max) and max > 0 ->
        contents_weight(contents) + add_weight > max

      _ ->
        false
    end
  end

  def encumb_full?(_, _, _), do: false

  @doc "容器当前内容总重量（定义 meta.weight 缺失按 0；尸体重量不计）"
  def contents_weight(contents) when is_list(contents) do
    Enum.reduce(contents, 0, fn instance, acc ->
      acc + weight_of_instance(instance)
    end)
  end

  def contents_weight(_), do: 0

  @doc "单个实例的重量（定义 meta.weight；缺失/非整数按 0）"
  def weight_of_instance(instance) do
    item = WorldItem.instance_item(instance)

    case Map.get(item.meta || %{}, :weight) do
      weight when is_integer(weight) -> weight
      _ -> 0
    end
  rescue
    _ -> 0
  catch
    :exit, _ -> 0
  end

  # ---- 持久化（Records inventory 增量列，只往返 contents 一键）----

  @doc """
  序列化实例的 contents 键，供 `Records` 存进 `inventory` 数组项。

  无内容（空 list / 非容器）返回 `%{}`（旧格式，向后兼容）。
  """
  def serialize(instance) do
    case contents(instance) do
      [] -> %{}
      list -> %{@contents_key => Enum.map(list, &serialize_child/1)}
    end
  end

  @doc """
  从存档项恢复 contents；`entry` 无 contents 键时原样返回（旧存档兼容）。
  """
  def restore(instance, entry) when is_map(entry) do
    case Map.get(entry, @contents_key) do
      list when is_list(list) ->
        place_contents(instance, Enum.map(list, &restore_child/1))

      _ ->
        instance
    end
  end

  def restore(instance, _), do: instance

  # ---- 内部 ----

  defp embedded_contents(%{item: %{meta: meta}}) when is_map(meta) do
    case Map.get(meta, :contents) || Map.get(meta, "contents") do
      list when is_list(list) -> list
      _ -> []
    end
  end

  defp embedded_contents(_), do: []

  defp put_embedded(%{meta: meta} = item, contents) when is_map(meta) do
    %{item | meta: Map.put(meta, :contents, contents)}
  end

  defp put_embedded(item, _contents), do: item

  defp serialize_child(instance) do
    %{
      "item_id" => Map.get(instance, :item_id),
      "meta" => stringify_meta(Map.get(instance, :meta) || %{})
    }
  end

  defp restore_child(%{"item_id" => item_id} = entry) do
    meta =
      case Map.get(entry, "meta") do
        map when is_map(map) -> map
        _ -> %{}
      end

    %Kalevala.World.Item.Instance{
      id: Kalevala.World.Item.Instance.generate_id(),
      item_id: item_id,
      created_at: DateTime.utc_now(),
      meta: meta
    }
  end

  defp restore_child(other), do: other

  # Instance.meta 是字符串键 map（Liquid/Needle 约定）；键值非 JSON
  # 标量（MapSet 等）一律丢弃，避免 Records 编码炸（P7）。
  defp stringify_meta(meta) when is_map(meta) do
    Enum.into(meta, %{}, fn {k, v} ->
      {to_string(k), json_safe(v)}
    end)
  rescue
    _ -> %{}
  catch
    :exit, _ -> %{}
  end

  defp stringify_meta(_), do: %{}

  defp json_safe(v) when is_binary(v) or is_integer(v) or is_float(v) or is_boolean(v), do: v
  defp json_safe(nil), do: nil
  defp json_safe(v) when is_list(v), do: Enum.map(v, &json_safe/1)

  defp json_safe(v) when is_map(v) do
    if Map.has_key?(v, :__struct__) do
      nil
    else
      Enum.into(v, %{}, fn {k, val} -> {to_string(k), json_safe(val)} end)
    end
  end

  defp json_safe(_), do: nil

  defp truthy?(true), do: true
  defp truthy?(1), do: true
  defp truthy?("true"), do: true
  defp truthy?(_), do: false
end
