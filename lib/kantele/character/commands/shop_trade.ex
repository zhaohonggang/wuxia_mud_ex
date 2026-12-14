defmodule Kantele.Character.ShopTrade do
  @moduledoc """
  玩家店铺的 `list` / `buy`（对应 LPC `shopd.c::do_list` / `do_buy` / `player_pay`）

  玩家站在 `*_shop` 房间时，`ListCommand.bare` / `BuyCommand.run` 优先走这里；
  没有玩家店铺状态（或店铺未开门）时回落原 NPC 商店事件流。

  ## 与 LPC 的有意差异
  - LPC 用四种实物货币并区分「有钞找不开」；EX 统一为扁平 `meta.coins`，
    因此不存在找不开零钱的分支，只要总额够就能支付。
  - LPC 用 IP 判断店主与买家是否同源来累加 `vendor_score`；EX 无 IP 访问器，
    改为「买家身份 != 店主身份」时累加。
  - LPC 在线店主直接加到 player balance、离线加到 room balance；EX 统一写入
    店铺持久 `balance`，由店主 `jiezhang` 领取，经济结果等价。
  """

  import Kalevala.Character.Conn

  alias Kantele.Character.CommandView
  alias Kantele.Character.ShopOwnerCommand, as: Owner
  alias Kantele.Economy.Shop
  alias Kantele.World.Item, as: ItemDef

  @max_item_carried 80

  @doc "当前房间是否为玩家店铺且已开门营业"
  def open_shop_in_room(conn) do
    shop_id = conn.character.room_id

    case Shop.shop_definition(shop_id) do
      nil ->
        nil

      _def ->
        case Shop.get_shop(shop_id) do
          {:ok, %{shop_type: type} = shop} when type != 0 -> {shop_id, shop}
          _ -> nil
        end
    end
  end

  @doc "LPC `do_list`：店铺货单 + 店主总件数 + 贵宾提示"
  def list(conn, {shop_id, shop}) do
    buyer = Owner.player_id(conn.character)

    cond do
      buyer in (shop.ban || []) ->
        Owner.reply(conn, "你是这家店铺不受欢迎的人物，无法购买东西。\n")

      Owner.goods_count(shop) == 0 ->
        Owner.reply(conn, "现在#{Owner.shop_name(shop_id)}目前并没有出售任何货物。\n")

      true ->
        rows =
          (shop.goods || %{})
          |> Enum.sort_by(fn {id, _spec} -> id end)
          |> Enum.map(fn {id, spec} ->
            item = ItemDef.fetch(id)
            unit = Map.get(item.meta || %{}, :unit, "个") || "个"
            "  #{item.name}(#{id})：每#{unit}#{Owner.price_str(spec.price)}（现货#{spec.num}#{unit}）\n"
          end)

        text =
          [
            "该店铺目前出售以下物品：\n",
            "-------------------------------------------------------\n",
            rows,
            "-------------------------------------------------------\n"
          ]
          |> List.flatten()
          |> Enum.join()

        text =
          if buyer == shop.owner_id do
            text <> "总共#{Owner.goods_count(shop)}件货物。\n"
          else
            text
          end

        text =
          case Map.get(shop.invite || %{}, buyer) do
            nil -> text
            n -> text <> "您是本店贵宾，购买所有货物均享受#{n}折的优惠。\n"
          end

        Owner.reply(conn, text)
    end
  end

  @doc "LPC `do_buy`：解析 `xN` 数量后缀后逐件成交"
  def buy(conn, {shop_id, shop}, item_name, quantity) do
    buyer_id = Owner.player_id(conn.character)

    cond do
      buyer_id in (shop.ban || []) ->
        Owner.reply(conn, "你是这家店铺不受欢迎的人物，无法购买东西。\n")

      is_nil(item_name) or item_name == "" ->
        Owner.reply(conn, "你要买什么东西？\n")

      length(conn.character.inventory || []) >= @max_item_carried ->
        Owner.reply(conn, "你身上的东西太多了，先处理一下再买东西吧。\n")

      true ->
        case find_good(shop, item_name) do
          nil ->
            Owner.reply(conn, "该店铺并没有出售这样货物。\n")

          {key, item, spec} ->
            settle(conn, shop_id, shop, buyer_id, key, item, spec, quantity)
        end
    end
  end

  defp find_good(shop, name) do
    Enum.find_value(shop.goods || %{}, fn {key, spec} ->
      item = ItemDef.fetch(key)

      if key == name or ItemDef.matches?(item, name), do: {key, item, spec}, else: nil
    end)
  end

  defp settle(conn, shop_id, shop, buyer_id, key, item, spec, quantity) do
    unit_price =
      case Map.get(shop.invite || %{}, buyer_id) do
        nil -> spec.price
        n -> div(spec.price * n, 10)
      end

    total = unit_price * quantity
    available = Map.get(spec, :num, 0)

    cond do
      available < quantity ->
        Owner.reply(conn, "该店铺并没有出售这样货物。\n")

      (conn.character.meta.coins || 0) < total ->
        Owner.reply(
          conn,
          "#{Owner.waiter_name(shop)}冷笑道：穷光蛋，一边呆着去。\n"
        )

      true ->
        commit_purchase(conn, shop_id, shop, buyer_id, key, item, spec, quantity, total)
    end
  end

  defp commit_purchase(conn, shop_id, shop, buyer_id, key, item, spec, quantity, total) do
    character = conn.character
    pay_amount = div(total * 99, 100)

    # 店主在线/离线在 LPC 里分别写 player balance / room balance；EX 统一写
    # 店铺持久 balance，由 jiezhang 领取（经济结果等价，见 moduledoc）。
    goods =
      if Map.get(spec, :num, 0) == quantity do
        Map.delete(shop.goods, key)
      else
        Map.put(shop.goods, key, %{spec | num: spec.num - quantity})
      end

    updates = %{
      goods: goods,
      balance: (shop.balance || 0) + pay_amount,
      vendor_score:
        (shop.vendor_score || 0) +
          if(buyer_id == shop.owner_id, do: 0, else: div(pay_amount, 10_000))
    }

    case Shop.update_shop(shop_id, updates) do
      {:ok, _} ->
        meta = %{character.meta | coins: character.meta.coins - total}

        instances =
          Enum.reduce(1..quantity, character.inventory || [], fn _i, acc ->
            [
              %Kalevala.World.Item.Instance{
                id: Kalevala.World.Item.Instance.generate_id(),
                item_id: key,
                meta: %{}
              }
              | acc
            ]
          end)

        conn = Owner.put_and_save(conn, %{character | meta: meta, inventory: instances})

        text =
          if Map.get(item.meta || %{}, :unit) do
            "#{character.name}从#{Owner.waiter_name(shop)}那里买下了一#{Map.get(item.meta, :unit)}#{item.name}。\n"
          else
            "#{character.name}从#{Owner.waiter_name(shop)}那里买下了#{item.name}。\n"
          end

        conn = Owner.announce(conn, shop_id, text)
        Owner.reply(conn, "你从#{Owner.waiter_name(shop)}手里买下#{item.name}，花了#{total}文铜钱。\n")

      {:error, :not_found} ->
        Owner.reply(conn, "店铺状态异常，购买失败。\n")
    end
  end
end
