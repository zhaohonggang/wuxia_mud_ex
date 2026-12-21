defmodule Kantele.Character.ShopOwnerCommand do
  @moduledoc """
  店主命令共享原语（对应 LPC `inherit/char/waiter.c` + `adm/daemons/shopd.c`）

  LPC 里这些动词由伙计的 `init()` 按「玩家 id == 店铺 owner」动态挂载；EX 是
  全局命令，所以在每个命令入口做同一道门。玩家身份用角色名（小写）而不是
  `character.id` —— 后者每次登录随机生成，无法跨登录保持店主/贵宾/黑户身份。
  """

  import Kalevala.Character.Conn

  alias Kantele.Character.CommandView
  alias Kantele.Economy.Money
  alias Kantele.Economy.Shop
  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @max_goods 80
  @max_vip 30
  @max_ban 30
  @max_price 50_000_000

  @doc "LPC `me->query(\"id\")` 的 EX 等价：角色名（跨登录稳定）"
  def player_id(%{name: name}) when is_binary(name), do: String.downcase(name)
  def player_id(_), do: ""

  @doc "当前角色是否在店铺房间且是该店店主"
  def owner_shop(conn) do
    room_id = conn.character.room_id

    case Shop.shop_definition(room_id) do
      nil ->
        {:error, :not_in_shop}

      _shop_def ->
        case Shop.get_shop(room_id) do
          {:ok, shop} ->
            if shop.owner_id == player_id(conn.character),
              do: {:ok, room_id, shop},
              else: {:error, :not_owner}

          {:error, _} ->
            {:error, :not_in_shop}
        end
    end
  end

  @doc "LPC `shop_type` 门：0 = 被巫师关闭"
  def closed?(shop), do: not Shop.open?(shop.shop_type)

  @doc "店铺展示名"
  def shop_name(shop_id) do
    case Shop.shop_definition(shop_id) do
      nil -> shop_id
      %{name: name} -> name
    end
  end

  @doc "伙计当前姓名（LPC `ob->name(1)`）；店主可通过 modify name 改"
  def waiter_name(shop), do: Map.get(shop.waiter || %{}, :name, "伙计")

  @doc "货品总件数（LPC `all_vendor_goods`）"
  def goods_count(shop) do
    Enum.reduce(shop.goods || %{}, 0, fn {_id, spec}, acc ->
      acc + (Map.get(spec, :num) || 0)
    end)
  end

  @doc "只把文字推给当前玩家"
  def render_text(conn, text), do: render(conn, CommandView, "text", %{text: text})

  @doc "文字 + 提示刷新"
  def reply(conn, text) do
    conn
    |> render_text(text)
    |> prompt(CommandView, "prompt", %{})
  end

  @doc "LPC `MONEY_D->price_str()` 的 EX 等价"
  def price_str(amount), do: Money.money_str(amount)

  @doc "LPC `message_vision()`：向店铺房间广播"
  def announce(conn, room_id, text), do: Helpers.broadcast(conn, room_id, text)

  @doc "当前角色（含 put_character 后的新值）"
  def current_character(conn), do: conn.private.update_character || conn.character

  @doc "把角色改动落盘并写回 conn"
  def put_and_save(conn, character) do
    Kantele.Character.Records.save(character)
    put_character(conn, character)
  end

  @doc "背包里按 id/别名匹配的第一件实例"
  def find_carried(character, name) do
    Enum.find(character.inventory || [], fn inst ->
      ItemDef.matches?(ItemDef.instance_item(inst), name) || inst.item_id == name
    end)
  end

  @doc "LPC `goods->query(\"no_sell\")` / `is_character()` / `money_id` 三道拒收门"
  def unsellable?(item, instance) do
    meta = item.meta || %{}

    flag = fn key -> !is_nil(Map.get(meta, key) || Map.get(meta, to_string(key))) end

    cond do
      flag.(:no_sell) -> :no_sell
      flag.(:is_character) or flag.(:character) -> :character
      flag.(:money_id) or String.contains?(item.id || "", "money") -> :money
      instance && Map.get(instance.meta || %{}, :is_character) -> :character
      true -> false
    end
  end

  @doc """
  LPC `CHINESE_D->check_control/check_space/check_return` + `replace_string` 色码展开。

  返回 `{:ok, text}` 或 `{:error, message}`（message 为 LPC 原文案）。
  """
  def check_and_expand(text, max_length) do
    cond do
      Regex.match?(~r/[\x00-\x1F\x7F]/u, text) ->
        {:error, "描述不可有控制符。\n"}

      Regex.match?(~r/\s/u, text) ->
        {:error, "描述必需不含空格。\n"}

      String.length(text) > max_length ->
        {:error, "你所设定的描述太长了。\n"}

      true ->
        {:ok, expand_colors(text)}
    end
  end

  @doc "中文姓名门（LPC `is_chinese()`）"
  def chinese?(text), do: Regex.match?(~r/^\p{Han}+$/u, text)

  @color_codes %{
    "$BLK$" => "\e[30m",
    "$RED$" => "\e[31m",
    "$GRN$" => "\e[32m",
    "$YEL$" => "\e[33m",
    "$BLU$" => "\e[34m",
    "$MAG$" => "\e[35m",
    "$CYN$" => "\e[36m",
    "$WHT$" => "\e[37m",
    "$HIR$" => "\e[1;31m",
    "$HIG$" => "\e[1;32m",
    "$HIY$" => "\e[1;33m",
    "$HIB$" => "\e[1;34m",
    "$HIM$" => "\e[1;35m",
    "$HIC$" => "\e[1;36m",
    "$HIW$" => "\e[1;37m",
    "$NOR$" => "\e[0m",
    "$S$" => "\e[5m"
  }

  defp expand_colors(text) do
    Enum.reduce(@color_codes, text, fn {code, ansi}, acc ->
      String.replace(acc, code, ansi)
    end)
  end
end

defmodule Kantele.Character.StockCommand do
  @moduledoc """
  标价上架：`stock <货物> value <价格>`（LPC `shopd.c::do_stock`）

  从背包取一件实物，按 base_name（EX 物品 id）记入店铺货目并广播；单次只
  上架一件，价格上限 50000000 铜（五千两黄金），货架上限 80 件。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.ShopOwnerCommand, as: Owner
  alias Kantele.Economy.Shop
  alias Kantele.World.Item, as: ItemDef

  @usage "指令格式：stock <货物> value * (其中 * 是以铜板作单位的价格)\n"

  def run(conn, %{"rest" => rest}) do
    case parse_args(rest) do
      {:ok, item_name, price} -> handle_stock(conn, item_name, price)
      :error -> Owner.reply(conn, @usage)
    end
  end

  def run(conn, _params), do: Owner.reply(conn, @usage)

  defp parse_args(rest) do
    case Regex.run(~r/^\s*(.+?)\s+value\s+(\d+)\s*$/i, to_string(rest || "")) do
      [_, name, price] -> {:ok, String.trim(name), String.to_integer(price)}
      _ -> :error
    end
  end

  defp handle_stock(conn, item_name, price) do
    with {:ok, shop_id, shop} <- Owner.owner_shop(conn),
         false <- Owner.closed?(shop),
         {:ok, price} <- validate_price(price) do
      character = conn.character

      case Owner.find_carried(character, item_name) do
        nil ->
          Owner.reply(conn, "你身上并没有这个货物啊！\n")

        instance ->
          item = ItemDef.instance_item(instance)

          case Owner.unsellable?(item, instance) do
            :no_sell ->
              Owner.reply(conn, "这个东西太招摇了，还是别拿出来贩卖。\n")

            :character ->
              Owner.reply(conn, "你不能贩卖活物。\n")

            :money ->
              Owner.reply(conn, "你把钱也拿来出售？\n")

            false ->
              if Owner.goods_count(shop) >= 80 do
                Owner.reply(conn, "你店铺上的东西太多了，先收几种货物再摆吧。\n")
              else
                do_stock(conn, shop_id, shop, item, instance, price, item_name)
              end
          end
      end
    else
      {:error, :not_in_shop} -> Owner.reply(conn, "你不在店铺房间中，无法进货。\n")
      {:error, :not_owner} -> Owner.reply(conn, "你不是本店店主，无法进货。\n")
      true -> Owner.reply(conn, "对不起，该店铺目前已经被巫师关闭。\n")
      {:error, :bad_price} -> Owner.reply(conn, @usage)
      {:error, :too_expensive} -> Owner.reply(conn, "店铺最多标价五千两黄金，你就别那么心黑了吧。\n")
    end
  end

  defp validate_price(0), do: {:error, :bad_price}
  defp validate_price(price) when price > 50_000_000, do: {:error, :too_expensive}
  defp validate_price(price), do: {:ok, price}

  defp do_stock(conn, shop_id, shop, item, instance, price, item_name) do
    key = item.id
    old = Map.get(shop.goods, key, %{})
    spec = %{price: price, num: (Map.get(old, :num) || 0) + 1}
    goods = Map.put(shop.goods, key, spec)

    case Shop.update_shop(shop_id, %{goods: goods}) do
      {:ok, _} ->
        text = "#{conn.character.name}将『#{item.name}』标上#{Owner.price_str(price)}的价格开始出售。\n"

        conn = Owner.announce(conn, shop_id, text)

        # 按实例 id 精确移除：`take_item/2` 只按物品名匹配，世界数据里缺定义的
        # 物品（占位实例）用 item_id 作参数时匹配不到，会漏扣背包。
        character = Owner.current_character(conn)
        inventory = Enum.reject(character.inventory || [], fn inst -> inst.id == instance.id end)
        conn = Owner.put_and_save(conn, %{character | inventory: inventory})

        Owner.reply(conn, "你摆置好了货物。\n")

      {:error, :not_found} ->
        Owner.reply(conn, "店铺状态异常，进货失败。\n")
    end
  end
end

defmodule Kantele.Character.UnstockCommand do
  @moduledoc """
  取下货物：`unstock <货物>`（LPC `shopd.c::do_unstock`）
  """

  use Kalevala.Character.Command

  alias Kantele.Character.ShopOwnerCommand, as: Owner
  alias Kantele.Economy.Shop
  alias Kantele.World.Item, as: ItemDef

  @usage "指令格式：unstock <货物>\n"

  def run(conn, %{"rest" => rest}) do
    case String.trim(to_string(rest || "")) do
      "" -> Owner.reply(conn, @usage)
      arg -> handle_unstock(conn, arg)
    end
  end

  def run(conn, _params), do: Owner.reply(conn, @usage)

  defp handle_unstock(conn, arg) do
    with {:ok, shop_id, shop} <- Owner.owner_shop(conn),
         false <- Owner.closed?(shop) do
      cond do
        Owner.goods_count(shop) == 0 ->
          Owner.reply(conn, "你现在还没有摆上任何货物。\n")

        length(conn.character.inventory || []) >= 80 ->
          Owner.reply(conn, "你身上的东西太多了，没法从货架上取东西。\n")

        true ->
          case find_good(shop, arg) do
            nil ->
              Owner.reply(conn, "现在#{Owner.shop_name(shop_id)}的货架上并没有这样货物。\n")

            {key, item, spec} ->
              do_unstock(conn, shop_id, shop, key, item, spec)
          end
      end
    else
      {:error, :not_in_shop} -> Owner.reply(conn, "你不在店铺房间中，无法出货。\n")
      {:error, :not_owner} -> Owner.reply(conn, "你不是本店店主，无法出货。\n")
      true -> Owner.reply(conn, "对不起，该店铺目前已经被巫师关闭。\n")
    end
  end

  defp find_good(shop, arg) do
    Enum.find_value(shop.goods || %{}, fn {key, spec} ->
      item = ItemDef.fetch(key)

      if key == arg or ItemDef.matches?(item, arg), do: {key, item, spec}, else: nil
    end)
  end

  defp do_unstock(conn, shop_id, shop, key, item, spec) do
    goods =
      if (Map.get(spec, :num) || 0) <= 1 do
        Map.delete(shop.goods, key)
      else
        Map.put(shop.goods, key, %{spec | num: spec.num - 1})
      end

    case Shop.update_shop(shop_id, %{goods: goods}) do
      {:ok, _} ->
        text = "#{conn.character.name}将『#{item.name}』从货架上取下来不卖了。\n"
        conn = Owner.announce(conn, shop_id, text)

        # LPC `new(ob_file)->move(me)`：直接生成实例放回背包。这里不走
        # RoomHelpers.give_item/2 —— 后者依赖世界缓存里必须有该物品定义，
        # 而店铺货目本身可能来自运行态/占位定义。
        instance = %Kalevala.World.Item.Instance{
          id: Kalevala.World.Item.Instance.generate_id(),
          item_id: key,
          meta: %{}
        }

        character = Owner.current_character(conn)

        conn =
          Owner.put_and_save(conn, %{
            character
            | inventory: [instance | character.inventory || []]
          })

        Owner.reply(conn, "你取好了货物。\n")

      {:error, :not_found} ->
        Owner.reply(conn, "店铺状态异常，出货失败。\n")
    end
  end
end

defmodule Kantele.Character.ModifyCommand do
  @moduledoc """
  修改伙计属性：`modify <项目> <内容>`（LPC `shopd.c::do_modify`）

  可改项目严格限定为 LPC 的 desc / nickname / title / name；写进店铺状态的
  `waiter` map（EX 对应 LPC 同时写入的 `waiter/*` 存档字段）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.ShopOwnerCommand, as: Owner
  alias Kantele.Economy.Shop

  @usage "设定格式为：modify <项目> <内容>\n"

  def run(conn, %{"rest" => rest}) do
    case parse_args(rest) do
      {:ok, item, value} -> handle_modify(conn, item, value)
      :error -> Owner.reply(conn, @usage)
    end
  end

  def run(conn, _params), do: Owner.reply(conn, @usage)

  defp parse_args(rest) do
    case String.split(String.trim(to_string(rest || "")), ~r/\s+/, parts: 2) do
      [item, value] when value != "" -> {:ok, item, value}
      _ -> :error
    end
  end

  defp handle_modify(conn, item, value) do
    with {:ok, shop_id, shop} <- Owner.owner_shop(conn),
         false <- Owner.closed?(shop) do
      case change(item, value) do
        {:error, msg} ->
          Owner.reply(conn, msg)

        {:ok, key, text, answer} ->
          waiter = Map.put(shop.waiter || %{}, key, text)

          case Shop.update_shop(shop_id, %{waiter: waiter}) do
            {:ok, _} -> Owner.reply(conn, answer)
            {:error, :not_found} -> Owner.reply(conn, "店铺状态异常，设定失败。\n")
          end
      end
    else
      {:error, :not_in_shop} -> Owner.reply(conn, "你不在店铺房间中，无法设定。\n")
      {:error, :not_owner} -> Owner.reply(conn, "你不是本店店主，无法设定。\n")
      true -> Owner.reply(conn, "对不起，该店铺目前已经被巫师关闭。\n")
    end
  end

  defp change("desc", value) do
    with {:ok, text} <- Owner.check_and_expand(value, 100) do
      {:ok, :long, text <> "\e[0m\n", "你为店铺伙计设定好了描述。\n"}
    end
  end

  defp change("nickname", value), do: short_change(:nickname, 20, value, "你为店铺伙计设定好了绰号。\n")
  defp change("title", value), do: short_change(:title, 20, value, "你为店铺伙计设定好了头衔。\n")

  defp change("name", value) do
    with {:ok, text} <- Owner.check_and_expand(value, 10) do
      if Owner.chinese?(String.replace(text, ~r/\e\[[0-9;]*m/, "")) do
        {:ok, :name, text <> "\e[0m", "你为店铺伙计设定好了名字。\n"}
      else
        {:error, "店铺伙计的姓名只能用中文。\n"}
      end
    end
  end

  defp change(_item, _value), do: {:error, "你要修改什么？\n"}

  defp short_change(key, max, value, answer) do
    with {:ok, text} <- Owner.check_and_expand(value, max) do
      {:ok, key, text <> "\e[0m", answer}
    end
  end
end

defmodule Kantele.Character.JiezhangCommand do
  @moduledoc """
  结账：`jiezhang` / `reckoning`（LPC `shopd.c::do_jiezhang`）

  把店铺离线收入转入玩家银号（EX `meta.bank_coins`），并按 LPC 追加
  `vendor_score += amount / 10000`。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.ShopOwnerCommand, as: Owner
  alias Kantele.Economy.Shop

  def run(conn, _params) do
    with {:ok, shop_id, shop} <- Owner.owner_shop(conn),
         false <- Owner.closed?(shop) do
      amount = shop.balance || 0

      if amount < 1 do
        Owner.reply(conn, "您不在的时候还没有任何的收入。\n")
      else
        character = Owner.current_character(conn)

        meta =
          PlayerMeta.put_bank_coins(
            character.meta,
            PlayerMeta.bank_coins(character.meta) + amount
          )

        meta = %{
          meta
          | env:
              Map.put(
                meta.env || %{},
                :vendor_score,
                (meta.env[:vendor_score] || 0) + div(amount, 10_000)
              )
        }

        conn = Owner.put_and_save(conn, %{character | meta: meta})

        case Shop.update_shop(shop_id, %{balance: 0}) do
          {:ok, _} ->
            text =
              "您不在线时共有#{Owner.price_str(amount)}的收入，现已全部转入您的银号。\n" <>
                "结帐完毕，请即时核对数目。\n"

            Owner.reply(conn, text)

          {:error, :not_found} ->
            Owner.reply(conn, "店铺状态异常，结账失败。\n")
        end
      end
    else
      {:error, :not_in_shop} -> Owner.reply(conn, "你不在店铺房间中，无法结账。\n")
      {:error, :not_owner} -> Owner.reply(conn, "你不是本店店主，无法结账。\n")
      true -> Owner.reply(conn, "对不起，该店铺目前已经被巫师关闭。\n")
    end
  end
end

defmodule Kantele.Character.InviteCommand do
  @moduledoc """
  贵宾：`invite [id 折数]` / `vip`（LPC `shopd.c::do_invite` / `list_invite`）

  折扣 1–10；10 表示取消贵宾资格；最多 30 人；无参列出贵宾。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.ShopOwnerCommand, as: Owner
  alias Kantele.Economy.Shop

  @usage "指令格式：invite <id> <折数>\n"

  def run(conn, %{"rest" => rest}) do
    case String.trim(to_string(rest || "")) do
      "" -> handle_list(conn)
      arg -> handle_invite(conn, arg)
    end
  end

  def run(conn, _params), do: handle_list(conn)

  defp handle_list(conn) do
    with {:ok, _shop_id, shop} <- Owner.owner_shop(conn),
         false <- Owner.closed?(shop) do
      invite = shop.invite || %{}

      text =
        if map_size(invite) == 0 do
          "您并没有设定任何的贵宾。\n"
        else
          lines =
            invite
            |> Enum.sort_by(fn {id, _} -> id end)
            |> Enum.map(fn {id, n} -> "#{id}  #{n}折\n" end)

          [
            "您所定义的贵宾有以下几位：\n",
            "≡------------------------≡\n",
            lines,
            "≡------------------------≡\n",
            "总共有 #{map_size(invite)} 个贵宾。\n"
          ]
          |> List.flatten()
          |> Enum.join()
        end

      Owner.reply(conn, text)
    else
      {:error, :not_in_shop} -> Owner.reply(conn, "你不在店铺房间中，无法查询贵宾。\n")
      {:error, :not_owner} -> Owner.reply(conn, "你不是本店店主，无法查询贵宾。\n")
      true -> Owner.reply(conn, "对不起，该店铺目前已经被巫师关闭。\n")
    end
  end

  defp handle_invite(conn, arg) do
    with {:ok, shop_id, shop} <- Owner.owner_shop(conn),
         false <- Owner.closed?(shop) do
      case parse_args(arg) do
        :error ->
          Owner.reply(conn, @usage)

        {:ok, target, num} ->
          do_invite(conn, shop_id, shop, target, num)
      end
    else
      {:error, :not_in_shop} -> Owner.reply(conn, "你不在店铺房间中，无法邀请贵宾。\n")
      {:error, :not_owner} -> Owner.reply(conn, "你不是本店店主，无法邀请贵宾。\n")
      true -> Owner.reply(conn, "对不起，该店铺目前已经被巫师关闭。\n")
    end
  end

  defp parse_args(arg) do
    case String.split(arg, ~r/\s+/, parts: 2) do
      [target, num_str] ->
        case Integer.parse(num_str) do
          {num, ""} when num >= 1 and num <= 10 -> {:ok, target, num}
          _ -> :error
        end

      _ ->
        :error
    end
  end

  defp do_invite(conn, shop_id, shop, target, 10) do
    invite = shop.invite || %{}

    if not Map.has_key?(invite, target) do
      Owner.reply(
        conn,
        "#{Owner.waiter_name(shop)}对你说道：老板，那 #{target} 本来就不是我们店的贵宾啊。\n"
      )
    else
      case Shop.update_shop(shop_id, %{invite: Map.delete(invite, target)}) do
        {:ok, _} ->
          Owner.reply(
            conn,
            "#{Owner.waiter_name(shop)}翻开帐簿划了划，奸笑道：老板，已经按照你的吩咐取消掉 #{target} 的贵宾资格了。\n"
          )

        {:error, :not_found} ->
          Owner.reply(conn, "店铺状态异常，邀请失败。\n")
      end
    end
  end

  defp do_invite(conn, shop_id, shop, target, num) do
    invite = shop.invite || %{}

    if map_size(invite) >= 30 do
      Owner.reply(conn, "您已经设定了三十个贵宾，把不常来的先划掉吧。\n")
    else
      case Shop.update_shop(shop_id, %{invite: Map.put(invite, target, num)}) do
        {:ok, _} ->
          Owner.reply(
            conn,
            "#{Owner.waiter_name(shop)}翻开帐簿边写边说道：老板，已经按照你的吩咐对 #{target} 实行#{num}折优惠。\n"
          )

        {:error, :not_found} ->
          Owner.reply(conn, "店铺状态异常，邀请失败。\n")
      end
    end
  end
end

defmodule Kantele.Character.ShopOwnerBanCommand do
  @moduledoc """
  店铺黑户：`ban [id]` / `ban - <id>` / `unwelcome`（LPC `shopd.c::do_ban` / `list_ban`）

  无参列出黑户；`- <id>` 取消；最多 30 人。

  注意：此模块仅供店主使用。架构师的 `ban`（LPC cmds/arch/ban.c）由
  `Kantele.Character.BanCommand`（ban_command.ex）独立实现，两者模块名不同，
  避免编译时覆盖。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.ShopOwnerCommand, as: Owner
  alias Kantele.Character.SecurityCommand
  alias Kantele.Economy.Shop

  # LPC 中 `cmds/arch/ban.c` 与伙计别名 `ban` 同名；arch 以上先走安全命令，
  # 普通店主仍走店铺黑户，避免同前缀路由互相吞掉。
  def run(conn, params) do
    if Access.archwizp(conn.character) do
      SecurityCommand.ban(conn, params)
    else
      handle_shop_ban(conn, params)
    end
  end

  defp handle_shop_ban(conn, %{"rest" => rest}) do
    case String.trim(to_string(rest || "")) do
      "" -> handle_list(conn)
      arg -> handle_ban(conn, arg)
    end
  end

  defp handle_shop_ban(conn, _params), do: handle_list(conn)

  defp handle_list(conn) do
    with {:ok, _shop_id, shop} <- Owner.owner_shop(conn),
         false <- Owner.closed?(shop) do
      ban = shop.ban || []

      text =
        if ban == [] do
          "您并没有设定任何的黑户。\n"
        else
          [
            "您所定义的黑户有如下玩家：\n",
            "≡------------------------≡\n",
            Enum.map(ban, fn id -> "  #{id}\n" end),
            "≡------------------------≡\n",
            "总共有 #{length(ban)} 个黑户。\n"
          ]
          |> List.flatten()
          |> Enum.join()
        end

      Owner.reply(conn, text)
    else
      {:error, :not_in_shop} -> Owner.reply(conn, "你不在店铺房间中，无法查询黑户。\n")
      {:error, :not_owner} -> Owner.reply(conn, "你不是本店店主，无法查询黑户。\n")
      true -> Owner.reply(conn, "对不起，该店铺目前已经被巫师关闭。\n")
    end
  end

  defp handle_ban(conn, arg) do
    with {:ok, shop_id, shop} <- Owner.owner_shop(conn),
         false <- Owner.closed?(shop) do
      ban = shop.ban || []

      case String.split(arg, ~r/\s+/, parts: 2) do
        ["-", target] when target != "" ->
          if target not in ban do
            Owner.reply(
              conn,
              "#{Owner.waiter_name(shop)}对你说道：老板，那 #{arg} 本来就不是我们店的黑户啊。\n"
            )
          else
            case Shop.update_shop(shop_id, %{ban: List.delete(ban, target)}) do
              {:ok, _} ->
                Owner.reply(
                  conn,
                  "#{Owner.waiter_name(shop)}翻开帐簿划了划，对你赔笑道：老板，已经取消了 #{target} 黑户身份。\n"
                )

              {:error, :not_found} ->
                Owner.reply(conn, "店铺状态异常，禁止失败。\n")
            end
          end

        [_ | _] ->
          cond do
            arg in ban ->
              Owner.reply(
                conn,
                "#{Owner.waiter_name(shop)}奸笑着道：老板，您忘记了？那#{arg}早已被列为黑户啦。\n"
              )

            length(ban) >= 30 ->
              Owner.reply(conn, "您已经设定了三十个黑户，还是先划掉一些吧。\n")

            true ->
              case Shop.update_shop(shop_id, %{ban: ban ++ [arg]}) do
                {:ok, _} ->
                  Owner.reply(
                    conn,
                    "#{Owner.waiter_name(shop)}翻开帐簿边写边说道：老板，已经按照你的吩咐将 #{arg} 列为了黑户。\n"
                  )

                {:error, :not_found} ->
                  Owner.reply(conn, "店铺状态异常，禁止失败。\n")
              end
          end

        _ ->
          Owner.reply(conn, "指令格式：ban <玩家ID>\n")
      end
    else
      {:error, :not_in_shop} -> Owner.reply(conn, "你不在店铺房间中，无法设置禁足。\n")
      {:error, :not_owner} -> Owner.reply(conn, "你不是本店店主，无法设置禁足。\n")
      true -> Owner.reply(conn, "对不起，该店铺目前已经被巫师关闭。\n")
    end
  end
end
