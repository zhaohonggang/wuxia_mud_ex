defmodule Kantele.Economy.Shop.Schema do
  @moduledoc """
  玩家城市店铺持久化 Schema（对应 `adm/daemons/shopd.c` 数据落盘）。

  映射 `shops` 表，字段与 `Kantele.Economy.Shop` 运行态一一对应，
  供 S2 店铺持久化使用。S3+ 的字段变更（如新增贵宾/黑户字段）
  仅需在此增列 + 迁移，运行态 struct 不变。
  """

  use Ecto.Schema

  import Ecto.Changeset

  @void_shop "<<VOID_SHOP>>"

  schema "shops" do
    field(:shop_id, :string)
    field(:owner_id, :string, default: @void_shop)
    field(:shop_type, :integer, default: 0)
    field(:goods, :map, default: %{})
    field(:invite, :map, default: %{})
    field(:ban, {:array, :string}, default: [])
    field(:balance, :integer, default: 0)
    field(:vendor_score, :integer, default: 0)
    field(:waiter, :map, default: %{})

    timestamps()
  end

  def changeset(struct, params) do
    struct
    |> cast(params, [
      :shop_id,
      :owner_id,
      :shop_type,
      :goods,
      :invite,
      :ban,
      :balance,
      :vendor_score,
      :waiter
    ])
    |> validate_required([:shop_id])
    |> unique_constraint(:shop_id)
  end

  @doc "将运行态 %Shop{} 转为 changeset 适合的 params map"
  def to_params(state) when is_map(state) do
    %{
      shop_id: state.shop_id,
      owner_id: state.owner_id,
      shop_type: state.shop_type,
      goods: state.goods,
      invite: state.invite,
      ban: state.ban,
      balance: state.balance,
      vendor_score: state.vendor_score,
      waiter: Map.get(state, :waiter, %{})
    }
  end

  @doc "将 Repo 记录转为 %Shop{} 运行态 map（供 Shop.get_shop/1 使用）"
  def to_state(%__MODULE__{} = record) do
    %{
      shop_id: record.shop_id,
      owner_id: record.owner_id,
      shop_type: record.shop_type,
      goods: goods_state_from_db(record.goods || %{}),
      invite: record.invite || %{},
      ban: record.ban || [],
      balance: record.balance || 0,
      vendor_score: record.vendor_score || 0,
      waiter: atomize_waiter_keys(record.waiter || %{})
    }
  end

  def to_state(_), do: nil

  # PostgreSQL/JSON 把 map 键序列化为字符串，读回后需还原为原子键。
  # goods：外层键是物品 base_name（保持字符串），内层键是 :price/:num（还原为原子）
  # invite：扁平映射，键是玩家ID字符串，值为整数折扣，无需转换
  defp goods_state_from_db(goods) when is_map(goods) do
    Map.new(goods, fn {base_name, spec} ->
      {base_name, string_keys_to_atoms(spec)}
    end)
  end

  defp string_keys_to_atoms(map) when is_map(map) do
    Map.new(map, fn {k, v} -> {String.to_atom(k), string_keys_to_atoms(v)} end)
  end

  defp string_keys_to_atoms(other), do: other

  # waiter 是扁平 map（long/nickname/title/name -> 字符串），DB JSON 读回后
  # 键变成字符串；运行态统一用原子键。
  defp atomize_waiter_keys(waiter) when is_map(waiter) do
    Map.new(waiter, fn {k, v} ->
      {if(is_binary(k), do: String.to_atom(k), else: k), v}
    end)
  end
end
