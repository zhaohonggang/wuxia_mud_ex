defmodule Kantele.World.InquiryHandlers.TransitJob do
  @moduledoc """
  监工 `ask_transit()`（LPC `d/guanwai/npc/jiangong.c:231-324` 与
  `d/hangzhou/npc/jiangong.c:265-359`）。

  玩家侧按 `profile = "guanwai" | "hangzhou"` 分流，逐字对齐 LPC 门序、货量
  档位文案、生成运货车、写 `job/<goods>` 持久标记与 `job/*_cart` 会话标记。

  房间货量对应 LPC `environment()->query_product_amount/1`：EX 用
  `Room.get_state_by_id(room_id, "product/<goods_id>")` 承载，成功发货后扣减。
  LPC 的 PRODUCING_ROOM 心跳补货尚未建模（属独立缺口，本模块不伪造补货）。

  UCL 配置：

      { key = "transit" value = {
          kind = "transit_job"
          profile = "guanwai"
        }
      }
  """

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  alias Kalevala.World.Item.Instance
  alias Kantele.Util.ChineseNumber
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.Room

  @yellow "\e[1;33m"
  @nor "\e[0m"

  @profiles %{
    "guanwai" => %{
      startroom: "guanwai:shichang",
      score_min: 1000,
      exp_min: 30_000,
      exp_max: 300_000,
      mark: "job_transit1",
      mark_max: 1000,
      cart_temp: "job/gw_cart",
      debt_mark: "job/gw_stone",
      debt_divisor: 20,
      goods_id: "stone",
      goods_name: "石料",
      product_min: 800,
      product_cap: 3000,
      tier_low: 1200,
      tier_mid: 2000,
      amount_low: 10_000,
      amount_mid: 30_000,
      deny_room: "我...我有点头晕...",
      deny_score: "你这人阅历这么浅，也敢接这差使？",
      deny_exp: "一边儿去！你这人本事太差，我可不放心让你押货！",
      deny_veteran: "嘿，您不是跟我开玩笑吧，干这活太委屈你了。",
      deny_active: "上次让你送的你完事了么？快去！别罗嗦！",
      debt_text: "，上次你送的石料... 哼！你本事低微，这次我不多加追究了，可是那一车石料岂能就这样白白的丢了？你先赔了",
      debt_tail: "两白银再说！\n",
      tier1: "看了看$n，道：“也好，虽然现在还不多，不过也差不多了。”\n",
      tier2: "点点头，对$n道：“好吧，就快满一车了，就发了吧。”\n",
      tier3: "看到$n，招呼道：“正好，正打算发车呢，就你来吧！”\n",
      tier4: "连忙道：“快准备吧，这里已经有好几车了！”\n",
      tier5: "看到$n，大喜道：“正好！眼看这库里就要满了，你来的正好！”\n",
      assign: "吆喝两声，叫人推过一{unit}{name}来，回头对$n道：“来！你把这车货物送到长安工部石厂去，你别把石头不当钱，丢了一样要你的命！”\n",
      private: "交给你一{unit}{name}。\n",
      job_info: "gw_stone"
    },
    "hangzhou" => %{
      startroom: "hangzhou:kuangshan",
      score_min: 1000,
      exp_min: 50_000,
      exp_max: 500_000,
      mark: "job_transit2",
      mark_max: 1000,
      cart_temp: "job/hz_cart",
      debt_mark: "job/hz_cuprum_ore",
      debt_divisor: 100,
      goods_id: "cuprum_ore",
      goods_name: "铜矿石",
      product_min: 300,
      product_cap: 1000,
      tier_low: 800,
      tier_mid: 1000,
      amount_low: 3000,
      amount_mid: 8000,
      deny_room: "我…我有点头晕…等…等会儿……",
      deny_score: "我看你这人阅历太浅啊，可不敢让你运货。",
      deny_exp: "不行不行，你这人本事太差，路上别把货都丢了！",
      deny_veteran: "嘿，您不是跟我开玩笑吧，干这活太委屈你了。",
      deny_active: "上次让你送的你完事了么？快去！少和我罗嗦！",
      debt_text: "，上次你送的货...哼！看在你本事低微的份上，我不多加追究了，可是那车铜矿石岂能就这样白白的丢了？你先赔了",
      debt_tail: "两黄金，冲抵铜价再说！\n",
      tier1: "看了看$n，道：“也好，虽然现在还不多，不过也差不多了。”\n",
      tier2: "点点头，对$n道：“好吧，就快满一车了，就发了吧。”\n",
      tier3: "看到$n，招呼道：“正好，正打算发车呢，就你来吧！”\n",
      tier4: "连忙道：“快准备吧，这里已经有好几车了！”\n",
      tier5: "看到$n，大喜道：“正好！眼看这库里就要满了，你来的正好！”\n",
      assign:
        "一声呼喊，叫人推过一{unit}{name}来，这才对$n道：“你把这车货物送到长安工部铜厂去，你给我听好了：这可是朝廷的东西！丢了我要你的脑袋！去吧！运到了自有赏格！”\n",
      private: "交给你一{unit}{name}。\n",
      job_info: "hz_cuprum_ore"
    }
  }

  def run(conn, config, data) when is_map(config) and is_map(data) do
    profile = Map.get(config, "profile") || Map.get(config, :profile)
    npc_room_id = Map.get(data, :npc_room_id)

    case Map.get(@profiles, profile) do
      nil ->
        conn

      base_spec ->
        spec = apply_config_overrides(base_spec, config)
        character = current(conn)

        if Map.get(data, :asker_id) != character.id do
          conn
        else
          assign(conn, character, spec, npc_room_id, data)
        end
    end
  end

  def run(conn, _config, _data), do: conn

  # UCL 可覆盖数值/房间键（测试与后续分区数据用；缺省仍走 LPC 原值）。
  @override_keys %{
    startroom: "startroom",
    score_min: "score_min",
    exp_min: "exp_min",
    exp_max: "exp_max",
    mark: "mark",
    mark_max: "mark_max",
    cart_temp: "cart_temp",
    debt_mark: "debt_mark",
    debt_divisor: "debt_divisor",
    goods_id: "goods_id",
    goods_name: "goods_name",
    product_min: "product_min",
    product_cap: "product_cap",
    tier_low: "tier_low",
    tier_mid: "tier_mid",
    amount_low: "amount_low",
    amount_mid: "amount_mid",
    job_info: "job_info"
  }

  defp apply_config_overrides(spec, config) do
    Enum.reduce(@override_keys, spec, fn {atom_key, string_key}, acc ->
      case Map.get(config, string_key) do
        nil -> acc
        value -> Map.put(acc, atom_key, value)
      end
    end)
  end

  defp assign(conn, character, spec, npc_room_id, data) do
    stats = stats(character)
    temp = temp(character)
    marks = marks(character)

    cond do
      npc_room_id != spec.startroom ->
        reply(conn, spec.deny_room)

      stat(stats, :score) < spec.score_min ->
        reply(conn, spec.deny_score)

      stat(stats, :combat_exp) < spec.exp_min ->
        reply(conn, spec.deny_exp)

      stat(stats, :combat_exp) > spec.exp_max and mark(marks, spec.mark) > spec.mark_max ->
        reply(conn, spec.deny_veteran)

      truthy?(Map.get(temp, spec.cart_temp)) ->
        reply(conn, spec.deny_active)

      mark(marks, spec.debt_mark) > 0 ->
        broadcast(conn, spec, npc_room_id, data, debt_text(spec, marks, data))

      true ->
        stock = product_amount(npc_room_id, spec.goods_id)

        if stock < spec.product_min do
          reply(conn, "现在还没有多少" <> goods_short(spec) <> "呢，不忙运走，你等等吧。")
        else
          grant_cart(conn, character, spec, npc_room_id, data, marks, stock)
        end
    end
  end

  defp grant_cart(conn, character, spec, room_id, data, marks, stock) do
    conn = broadcast_stock_tiers(conn, spec, room_id, data, stock)
    amount = min(stock, spec.product_cap)

    :ok = Room.put_state_by_id(room_id, "product/" <> spec.goods_id, stock - amount)

    instance = %Instance{
      id: Instance.generate_id(),
      item_id: "clone_lib:cart",
      created_at: DateTime.utc_now(),
      meta: %{
        "goods/name" => spec.goods_name,
        "goods/id" => spec.goods_id,
        "goods/unit" => "斤",
        "goods/amount" => amount,
        "job/info" => spec.job_info,
        "job/owner" => character.id,
        "owner_id" => character.id
      }
    }

    Room.add_item(room_id, instance)

    conn =
      conn
      |> broadcast(
        spec,
        room_id,
        data,
        fill(spec.assign, spec, amount) |> String.replace("{n}", name(data))
      )
      |> reply(@yellow <> npc_name(data) <> fill(spec.private, spec, amount) <> @nor)

    new_marks = Map.put(marks, spec.debt_mark, amount)
    new_temp = Map.put(temp(character), spec.cart_temp, 1)

    character = %{
      character
      | meta: %{
          character.meta
          | marks: new_marks,
            temp: new_temp
        }
    }

    conn = put_character(conn, character)
    Records.save(character)
    conn
  end

  defp broadcast_stock_tiers(conn, spec, room_id, data, stock) do
    lines =
      cond do
        stock < spec.tier_low -> []
        stock < spec.tier_mid -> [spec.tier1]
        true -> [spec.tier2]
      end

    lines =
      lines ++
        cond do
          stock < spec.amount_low -> [spec.tier3]
          stock < spec.amount_mid -> [spec.tier4]
          true -> [spec.tier5]
        end

    Enum.reduce(lines, conn, fn line, acc ->
      broadcast(acc, spec, room_id, data, String.replace(line, "$n", name(data)))
    end)
  end

  defp debt_text(spec, marks, data) do
    amount = div(mark(marks, spec.debt_mark) + spec.debt_divisor - 1, spec.debt_divisor)
    name(data) <> spec.debt_text <> ChineseNumber.to_chinese(amount) <> spec.debt_tail
  end

  defp broadcast(conn, spec, room_id, data, text) do
    text = String.replace(text, "$n", name(data))

    case room_id do
      room_id when is_binary(room_id) -> Room.tell_room(%{id: room_id}, text)
      _ -> :ok
    end

    conn
  end

  defp product_amount(room_id, goods_id) when is_binary(room_id) do
    case Room.get_state_by_id(room_id, "product/" <> goods_id) do
      value when is_integer(value) and value > 0 -> value
      _ -> 0
    end
  end

  defp product_amount(_room_id, _goods_id), do: 0

  defp goods_short(spec), do: String.slice(spec.goods_name, 0, 2)

  defp fill(text, spec, amount) do
    text
    |> String.replace("{unit}", "斤")
    |> String.replace("{name}", spec.goods_name)
    |> String.replace("{amount}", Integer.to_string(amount))
  end

  defp name(data), do: Map.get(data, :asker_name) || "你"

  defp npc_name(data), do: Map.get(data, :npc_name) || "监工"

  defp stats(character) do
    case Map.get(character.meta, :stats) do
      %Stats{} = stats -> stats
      stats when is_map(stats) -> stats
      _ -> %Stats{}
    end
  end

  defp stat(stats, key), do: Map.get(stats, key, 0) || 0

  defp temp(character) do
    case Map.get(character.meta, :temp) do
      temp when is_map(temp) -> temp
      _ -> %{}
    end
  end

  defp marks(character) do
    case Map.get(character.meta, :marks) do
      marks when is_map(marks) -> marks
      _ -> %{}
    end
  end

  defp mark(marks, key), do: Map.get(marks, key, 0) || 0

  defp truthy?(value), do: not is_nil(value) and value != false and value != 0

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp reply(conn, text) when is_binary(text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
