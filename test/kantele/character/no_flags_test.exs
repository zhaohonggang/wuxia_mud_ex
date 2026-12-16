defmodule Kantele.Character.NoFlagsTest do
  @moduledoc """
  P0-5 `no_drop`/`no_get`/`no_put`/`no_sell` 全链测试。

  覆盖 LPC 口径分歧点：
  - drop/give/dealer 的 `no_*` 门是 **query 真值**（0 放行）；
  - put 的 `no_put` 门是 **undefinedp**（定义含 0 也拒）——两口径不可混；
  - sell/value 两路拒绝文案不同（dealer.c:70 vs :156），自定义语两路透传；
  - SellCommand 适配层须从定义 meta 透传（此前写死 false）。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.GiveCommand
  alias Kantele.Character.ItemCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.SellCommand
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Npc.Dealer
  alias Kantele.World.Items
  alias Kalevala.World.Item
  alias Kantele.World.Item.Meta

  @room_id "test:no_flags_room"

  # 每条用例 id 独立，避免 Items.put 相互覆盖
  setup_all do
    defs = [
      {"p05:bound_int", "结义金牌", %{no_drop: 1}},
      {"p05:bound_str", "剑气", %{no_drop: "剑气是由你的内力化成，如何能够丢弃？\n"}},
      {"p05:bound_zero", "空令", %{no_drop: 0, no_put: 0, no_get: 0}},
      {"p05:nosell_int", "传家宝", %{no_sell: 1, value: 1000}},
      {"p05:nosell_str", "玩具", %{no_sell: "你家的孩子死了？玩具也拿来卖钱。", value: 1000}},
      {"p05:normal", "肉包子", %{value: 100}},
      {"p05:box", "锦盒", %{is_container: true}}
    ]

    for {id, name, meta} <- defs do
      Items.put(id, %Item{
        id: id,
        name: name,
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: meta
      })
    end

    :ok
  end

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: @room_id,
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: %Vitals{jing: 2000, qi: 5000, max_qi: 5000},
        stats: %Stats{str: 20, dex: 20, con: 20, int: 20, skills: %{}},
        combat: Kantele.Character.Combat.new(),
        coins: Keyword.get(opts, :coins, 0)
      }
    }
  end

  defp inst(id), do: %Kalevala.World.Item.Instance{id: id, item_id: id}

  defp out(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "drop 的 no_drop 门（LPC query 真值）" do
    test "int 1 → 拒绝，通用文案" do
      conn =
        player(inventory: [inst("p05:bound_int")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> ItemCommand.drop(%{"item_name" => "p05:bound_int"})

      assert out(conn) =~ "这样东西不能随意丢弃。"
    end

    test "自定义字符串 → 透传原拒语" do
      conn =
        player(inventory: [inst("p05:bound_str")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> ItemCommand.drop(%{"item_name" => "p05:bound_str"})

      assert out(conn) =~ "剑气是由你的内力化成，如何能够丢弃？"
    end

    test "0 → 放行（此前裸真值会错拒）" do
      conn =
        player(inventory: [inst("p05:bound_zero")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> ItemCommand.drop(%{"item_name" => "p05:bound_zero"})

      assert Enum.any?(conn.events, &(&1.topic == Kalevala.Event.ItemDrop.Request))
    end

    test "drop all 跳过 no_drop 件，0 件不跳过" do
      # drop_all 的 request_item_drop 返回 conn 不回写（既有实现），
      # 故不断言事件件数，只断言它进入「丢下了一堆东西」成功分支——
      # 若 0 件被错过滤，count 将为 0 而走「你什么都没有丢掉」。
      conn =
        player(inventory: [inst("p05:bound_int"), inst("p05:bound_zero")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> ItemCommand.drop(%{"item_name" => "all"})

      assert out(conn) =~ "你丢下了一堆东西。"
      refute out(conn) =~ "你什么都没有丢掉"
    end

    test "drop all 全被 no_drop 挡住 → 「你什么都没有丢掉」" do
      conn =
        player(inventory: [inst("p05:bound_int"), inst("p05:bound_str")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> ItemCommand.drop(%{"item_name" => "all"})

      assert out(conn) =~ "你什么都没有丢掉。"
    end
  end

  describe "put 的 no_put 门（LPC undefinedp：定义即拒）" do
    test "0 也拒（与 drop 的 query 口径不同）" do
      conn =
        player(inventory: [inst("p05:bound_zero"), inst("p05:box")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> ItemCommand.put(%{"item" => "p05:bound_zero", "target" => "锦盒"})

      assert out(conn) =~ "这个东西不要乱放。"
    end

    test "无 no_put 定义时可放入" do
      conn =
        player(inventory: [inst("p05:normal"), inst("p05:box")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> ItemCommand.put(%{"item" => "p05:normal", "target" => "锦盒"})

      refute out(conn) =~ "不要乱放"
    end
  end

  describe "get 的 no_get 门（query 真值，0 放行）" do
    test "服务端快照 no_get=0 放行发出 pickup 请求" do
      floor = inst("p05:bound_zero")

      conn =
        player(inventory: [])
        |> build_conn()
        |> Map.put(:room, %{items: [floor]})
        |> ItemCommand.get(%{"item_name" => "p05:bound_zero"})

      assert Enum.any?(conn.events, &(&1.topic == Kalevala.Event.ItemPickUp.Request))
    end
  end

  describe "give 的 no_drop 门（do_give 固定文案）" do
    test "int 1 → 「这样东西不能随便给人。」" do
      conn =
        player(inventory: [inst("p05:bound_int")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> GiveCommand.run(%{"rest" => "李四 p05:bound_int"})

      assert out(conn) =~ "这样东西不能随便给人。"
    end

    test "0 → 放行（走 room/give 事件）" do
      conn =
        player(inventory: [inst("p05:bound_zero")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> GiveCommand.run(%{"rest" => "李四 p05:bound_zero"})

      refute out(conn) =~ "不能随便给人"
    end
  end

  describe "sell/value 适配层（此前写死 false）与 Dealer 两路文案" do
    test "value：no_sell=1 → 「这东西有点古怪，我可不好估价。」" do
      conn =
        player(inventory: [inst("p05:nosell_int")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> SellCommand.value(%{"item_name" => "p05:nosell_int"})

      assert out(conn) =~ "这东西有点古怪，我可不好估价。"
    end

    test "sell：no_sell=1 → 「这种东西我不识货，不敢要。」" do
      conn =
        player(inventory: [inst("p05:nosell_int")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> SellCommand.sell(%{"item_name" => "p05:nosell_int"})

      assert out(conn) =~ "这种东西我不识货，不敢要。"
    end

    test "自定义字符串两路透传" do
      for fun <- [&SellCommand.value/2, &SellCommand.sell/2] do
        conn =
          player(inventory: [inst("p05:nosell_str")])
          |> build_conn()
          |> Map.put(:room, %{items: []})
          |> fun.(%{"item_name" => "p05:nosell_str"})

        assert out(conn) =~ "你家的孩子死了？玩具也拿来卖钱。"
      end
    end

    test "普通物品仍可估价（50% 回售：100 → 30）" do
      conn =
        player(inventory: [inst("p05:normal")])
        |> build_conn()
        |> Map.put(:room, %{items: []})
        |> SellCommand.value(%{"item_name" => "p05:normal"})

      assert out(conn) =~ "可以卖"
    end

    test "Dealer 纯逻辑：no_drop? 与 no_sell? 的文案分路" do
      item = %{name: "x", value: 100, no_drop?: true}
      assert {:reject, "这种东西我不识货，不敢要。"} = Dealer.do_sell(item, 1)
      assert {:reject, "这东西有点古怪，我可不好估价。"} = Dealer.do_value(item)
    end
  end

  describe "Item.Meta 新字段与 loader 解析回放" do
    test "Meta 结构含 :no_drop 默认 nil" do
      assert Map.get(%Meta{}, :no_drop) == nil
    end

    test "真实 UCL 里 city box_npc 块带回填的 no_drop（loader 输入契约）" do
      # 测试环境不预加载完整世界缓存，故以 UCL 文本断言 loader 的输入契约：
      # parse_item_meta 以 Map.get(meta, :no_drop) 原样装盒（loader.ex）。
      path = Path.join([File.cwd!(), "data", "world", "city.ucl"])
      text = File.read!(path)
      assert text =~ ~s(items "box_npc")
      assert text =~ "no_drop = 1"
    end
  end
end
