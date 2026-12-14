defmodule Kantele.Character.ShopAdminCommand do
  @moduledoc """
  店铺查询与巫师管理（对应 LPC `cmds/usr/shop.c` + `shopd.c` 的
  `list_shop` / `open_shop` / `close_shop` / `reset_shop` / `change_owner`）

  `shop list` / `listshop`：所有人可查；`shop open|close|reset|owner`：巫师门
  （LPC `SECURITY_D->valid_grant(me, "(wizard)")`）。

  说明：EX 既有 `shop` 裸命令展示摊位（摆摊玩法，LPC 没有），这里保留为
  EX 扩展；LPC 的「无参列出店铺」映射到 `shop list` / `listshop`。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.ShopOwnerCommand, as: Owner
  alias Kantele.Economy.Shop

  @help """
  指令格式：shop [ open [店铺名称] ]  | [ close [店铺名称] ] |
                 [ reset [店铺名称] ] | [ owner <店铺名称> <店主ID> ]

  查看当前游戏中的店铺经营状况。

  巫师可以用于管理店铺。使用 open 参数开放指定的一个店铺或
  者所有店铺，使用close 参数将关闭指定的一个店铺或者所有店
  铺，reset 参数重新初始化指定的一个店铺或者所有店铺。而使
  用owner 参数则是设置店主的 id。
  """

  def run(conn, %{"rest" => rest}) do
    args = String.trim(to_string(rest || "")) |> String.split(~r/\s+/)

    case args do
      [] ->
        # 裸 `shop` 保留 EX 既有摊位视图（摆摊玩法，LPC 没有）
        Kantele.Character.ShopCommand.run(conn, %{})

      ["list" | _] ->
        list_shops(conn)

      ["open" | names] ->
        with_wizard(conn, fn -> mutate_all(conn, names, :open) end)

      ["close" | names] ->
        with_wizard(conn, fn -> mutate_all(conn, names, :close) end)

      ["reset" | names] ->
        with_wizard(conn, fn -> mutate_all(conn, names, :reset) end)

      ["owner", name, new_owner] ->
        with_wizard(conn, fn -> change_owner(conn, name, new_owner) end)

      _ ->
        Owner.reply(conn, @help)
    end
  end

  # `listshop` 裸命令（LPC `listshop` → SHOP_D->list_shop）
  def run(conn, _params), do: list_shops(conn)

  # 裸 `shop`：保留 EX 既有摊位视图
  def bare(conn, _params), do: Kantele.Character.ShopCommand.run(conn, %{})

  defp with_wizard(conn, fun) do
    if Access.wizardp(conn.character) do
      fun.()
    else
      Owner.reply(conn, "你没有权力使用店铺管理指令。\n")
    end
  end

  defp mutate_all(conn, names, action) do
    targets =
      case names do
        [] -> Shop.shop_definitions()
        names -> Enum.map(names, &Shop.shop_definition/1)
      end

    case Enum.find_index(targets, &is_nil/1) do
      idx when is_integer(idx) ->
        bad = Enum.at(names, idx) || ""
        Owner.reply(conn, "对不起，#{bad}店铺并不存在。\n")

      nil ->
        Enum.each(targets, fn def ->
          case action do
            :open -> apply_open(conn, def)
            :close -> apply_close(conn, def)
            :reset -> apply_reset(conn, def)
          end
        end)

        suffix =
          case action do
            :open -> "店铺成功开放！\n"
            :close -> "店铺成功关闭。\n"
            :reset -> "店铺成功初始化！\n"
          end

        text =
          case names do
            [] -> "所有店铺已处理。\n"
            [name | _] -> name <> suffix
          end

        Owner.reply(conn, text)
    end
  end

  defp apply_open(conn, def) do
    Shop.update_shop(def.id, %{shop_type: 1})
    Owner.announce(conn, def.id, "#{def.name}开门营业了。\n")
  end

  defp apply_close(conn, def) do
    Shop.update_shop(def.id, %{shop_type: 0})
  end

  defp apply_reset(conn, def) do
    Shop.update_shop(def.id, %{
      shop_type: 0,
      owner_id: Shop.void_shop(),
      goods: %{},
      invite: %{},
      ban: [],
      balance: 0,
      waiter: %{}
    })
  end

  defp change_owner(conn, name, new_owner) do
    case Shop.shop_definition(name) do
      nil ->
        Owner.reply(conn, "对不起，#{name}店铺并不存在。\n")

      def ->
        case Shop.update_shop(def.id, %{owner_id: new_owner}) do
          {:ok, _} -> Owner.reply(conn, "#{name}店铺店主修改完毕。\n")
          {:error, :not_found} -> Owner.reply(conn, "#{name}店铺状态异常，请仔细查看。\n")
        end
    end
  end

  defp list_shops(conn) do
    rows =
      Shop.shop_definitions()
      |> Enum.sort_by(& &1.id)
      |> Enum.map(fn def ->
        shop =
          case Shop.get_shop(def.id) do
            {:ok, state} -> state
            {:error, _} -> Shop.default_state(def.id)
          end

        state =
          if Shop.open?(shop.shop_type) and not Shop.unowned?(shop.owner_id),
            do: "营业中",
            else: "暂不营业"

        owner_text =
          if Shop.unowned?(shop.owner_id) do
            "凤天南(系统)"
          else
            "#{shop.owner_id}(#{shop.owner_id})"
          end

        "  店铺：#{def.name}[#{def.lpc_id}]\t 经营状态：#{state}  店铺主人：#{owner_text}\n"
      end)

    text =
      [
        "当前江湖的店铺列表如下：\n",
        "≡--------------------------------------------------------------≡\n",
        rows,
        "≡--------------------------------------------------------------≡\n",
        "总共有#{Shop.shop_count()}家店铺。\n"
      ]
      |> List.flatten()
      |> Enum.join()

    Owner.reply(conn, text)
  end
end
