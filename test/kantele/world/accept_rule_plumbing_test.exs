defmodule Kantele.World.AcceptRulePlumbingTest do
  @moduledoc """
  accept 规则的**端到端管线**回归（第 166 批）：
  
  修复前三个 accept handler 全链断裂：
  1. `loader.parse_accept_rules/1` 白名单缺 `"hongqigong"` / `"gaibang_jian"`
     → UCL 规则被静默过滤为 nil，handler 是死代码。
  2. `room.ex` GiveRequestEvent 只透传 4 个 from_* 字段，缺
     `from_family_beggarlvl`/`from_gongxian`/`from_temp_have_cloth`/
     `from_temp_newtitle`/`from_master_id`
     → 简长老恒在 Gate 4 拒收；血刀老祖恒走「不错，不错！」。
  3. `parse_item_meta` 丢弃 `food_supply`/`level`/`by`，且 handler 读不存在的
     `item.attrs` / `item.item_id`
     → 洪七公恒在 Gate 1 拒收。
  
  本测试按「数据 → 事件 → handler」真实链路断言，避免只测 handle/5 而漏掉管线缺口。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kalevala.World.Item
  alias Kalevala.World.Room.Context
  alias Kantele.Character.GiveCommand
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.GaibangJianAccept
  alias Kantele.World.HongqigongAccept
  alias Kantele.World.Items

  setup_all do
    world = Kantele.World.TestWorld.load()
    {:ok, world: world}
  end

  # ---- Loader：白名单 ----

  describe "Loader accept 白名单（hongqigong / gaibang_jian）" do
    test "洪七公 accept 规则被加载（kind == \"hongqigong\"，不再被过滤为 nil）", %{world: world} do
      npc = clone_lib_character(world, "clone_lib:gaibang_hong")
      assert npc, "缺少 clone_lib:gaibang_hong"
      assert Enum.map(npc.meta.accept, & &1.kind) == ["hongqigong"]
    end

    test "简长老 accept 规则被加载（kind == \"gaibang_jian\"）", %{world: world} do
      npc = clone_lib_character(world, "clone_lib:gaibang_jian")
      assert npc, "缺少 clone_lib:gaibang_jian"
      assert Enum.map(npc.meta.accept, & &1.kind) == ["gaibang_jian"]
    end
  end

  # ---- Loader：食物任务三字段 ----

  describe "Loader Item.Meta 食物任务字段（#992）" do
    test "turou 加载出 food_supply/level/by（原先被 parse_item_meta 丢弃）", %{world: world} do
      item = Enum.find(world.items, &(&1.id == "clone_lib:turou"))

      assert item, "缺少 clone_lib:turou 物品定义"
      assert item.meta.food_supply == true
      assert item.meta.level == 50
      assert item.meta.by == "unknown"
    end
  end

  # ---- GiveCommand：room/give 载荷字段 ----

  describe "GiveCommand room/give 载荷（from_* 字段）" do
    setup do
      Items.put("test:baozi", %Item{
        id: "test:baozi",
        name: "包子 Baozi",
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: %Kantele.World.Item.Meta{}
      })

      :ok
    end

    test "room/give 载荷带 from_master_id / from_family_beggarlvl / from_gongxian / from_temp_*" do
      char = %Kalevala.Character{
        id: "player-1",
        name: "张三",
        pid: self(),
        room_id: "test:room",
        inventory: [
          %Item.Instance{id: "i1", item_id: "test:baozi", created_at: DateTime.utc_now()}
        ],
        meta: %PlayerMeta{
          vitals: Kantele.Character.Vitals.new(),
          stats: Kantele.Character.Stats.new(),
          combat: Kantele.Character.Combat.new(),
          family: %{master_id: "gaibang_hong", family_name: "丐帮", beggarlvl: 3},
          temp: %{have_cloth: 1, newtitle: "丐帮三袋弟子"}
        }
      }

      conn = GiveCommand.run(build_conn(char), %{"rest" => "李四 包子"})

      assert [%Event{topic: "room/give", data: data}] = conn.events
      assert data.from_master_id == "gaibang_hong"
      assert data.from_family_beggarlvl == 3
      assert is_integer(data.from_gongxian)
      assert data.from_temp_have_cloth == 1
      assert data.from_temp_newtitle == "丐帮三袋弟子"
    end
  end

  # ---- GiveRequestEvent：字段透传 ----

  describe "GiveRequestEvent from_* 字段透传（room.ex）" do
    test "characters/give 事件带 from_family_beggarlvl/gongxian/temp_*/master_id" do
      requester = %Kalevala.Character{id: "player-1", name: "张三", pid: self()}
      target = %Kalevala.Character{id: "gaibang_jian", name: "简长老", pid: spawn_noop()}

      context = %Context{data: %{}, characters: [requester, target]}

      event = %{
        topic: "room/give",
        from_pid: self(),
        data: %{
          target: "简长老",
          item_instance: %Item.Instance{id: "i1", item_id: "gaibang:po_bu"},
          item_name: "破布",
          from_id: "player-1",
          from_name: "张三",
          from_master_id: "gaibang_hong",
          from_family_beggarlvl: 3,
          from_gongxian: 500,
          from_temp_have_cloth: 1,
          from_temp_newtitle: "丐帮三袋弟子"
        }
      }

      result = Kantele.World.Room.GiveRequestEvent.call(context, event)

      assert [{to_pid, %Event{topic: "characters/give", data: data}}] = result.events
      assert to_pid == target.pid
      assert data.from_master_id == "gaibang_hong"
      assert data.from_family_beggarlvl == 3
      assert data.from_gongxian == 500
      assert data.from_temp_have_cloth == 1
      assert data.from_temp_newtitle == "丐帮三袋弟子"
    end
  end

  # ---- GaibangJianAccept：门序 ----

  describe "GaibangJianAccept（简长老破布升袋，LPC jian.c:141-224）" do
    test "非破布 -> Gate 2 拒收（ok:false）" do
      conn = npc_conn("gaibang_jian", "简长老", "gaibang:po_bu")
      inst = instance("test:baozi", %{})

      _ = GaibangJianAccept.handle(conn, conn.character, inst, data(), "张三")

      assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}, 1000
    end

    test "破布但 owner 不符 -> Gate 3 拒收「你这块破布是从哪里偷来的？」" do
      conn = npc_conn("gaibang_jian", "简长老", "gaibang:po_bu")
      inst = instance("gaibang:po_bu", %{owner: "别人"})

      _ = GaibangJianAccept.handle(conn, conn.character, inst, data(), "张三")

      assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}, 1000
    end

    test "无 have_cloth 标记 -> Gate 4 拒收" do
      conn = npc_conn("gaibang_jian", "简长老", "gaibang:po_bu")
      inst = instance("gaibang:po_bu", %{owner: "张三"})

      _ =
        GaibangJianAccept.handle(
          conn,
          conn.character,
          inst,
          data(%{from_temp_have_cloth: 0}),
          "张三"
        )

      assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}, 1000
    end

    test "贡献不足 -> Gate 6 拒收" do
      conn = npc_conn("gaibang_jian", "简长老", "gaibang:po_bu")
      inst = instance("gaibang:po_bu", %{owner: "张三"})

      _ =
        GaibangJianAccept.handle(
          conn,
          conn.character,
          inst,
          data(%{from_family_beggarlvl: 0, from_gongxian: 50}),
          "张三"
        )

      assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}, 1000
    end

    test "全门通过 -> 升袋（ok:true + beggarlvl+1 + 奖励 + temp 清理 + destruct）" do
      conn = npc_conn("gaibang_jian", "简长老", "gaibang:po_bu")
      inst = instance("gaibang:po_bu", %{owner: "张三"})

      _ =
        GaibangJianAccept.handle(
          conn,
          conn.character,
          inst,
          data(%{
            from_family_beggarlvl: 2,
            from_gongxian: 1000,
            from_temp_have_cloth: 1,
            from_temp_newtitle: "丐帮三袋弟子"
          }),
          "张三"
        )

      assert_receive %Event{
                       topic: "give_character_object/result",
                       data: %{ok: true, instance_id: id} = payload
                     },
                     1000

      assert id == inst.id
      assert payload.family_patch == %{beggarlvl: 3, title: "丐帮三袋弟子"}
      assert payload.temp_delete == ["have_cloth", "newtitle"]
      assert payload.stats_delta[:combat_exp] > 0
      assert payload.stats_delta[:gongxian] == -400
      assert payload.improve_skill_batch["martial-cognize"] == 1_500_000
    end
  end

  # ---- HongqigongAccept：门序 ----

  describe "HongqigongAccept（洪七公食物链，LPC hong.c:940-1050）" do
    setup do
      Items.put("test:food", %Item{
        id: "test:food",
        name: "叫化鸡",
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: %Kantele.World.Item.Meta{food_supply: true, level: 150, by: "player-1"}
      })

      Items.put("test:notfood", %Item{
        id: "test:notfood",
        name: "石头",
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: %Kantele.World.Item.Meta{}
      })

      :ok
    end

    test "非食物 -> Gate 1 拒收「你给我这个干啥？」（ok:false）" do
      conn = npc_conn("gaibang_hong", "洪七公", "clone_lib:turou")
      inst = instance("test:notfood", %{})

      _ = HongqigongAccept.handle(conn, conn.character, inst, food_data(), "张三")

      assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}, 1000
    end

    test "食物但缺 level -> Gate 2 拒收" do
      Items.put("test:nolevel", %Item{
        id: "test:nolevel",
        name: "干粮",
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: %Kantele.World.Item.Meta{food_supply: true, by: "player-1"}
      })

      conn = npc_conn("gaibang_hong", "洪七公", "clone_lib:turou")
      inst = instance("test:nolevel", %{})

      _ = HongqigongAccept.handle(conn, conn.character, inst, food_data(), "张三")

      assert_receive %Event{topic: "give_character_object/result", data: %{ok: false}}, 1000
    end

    test "优质食物 + 本人制作 + 女性 + 他派 -> 授逍遥游拳法（can_learn_set）" do
      conn = npc_conn("gaibang_hong", "洪七公", "clone_lib:turou")
      inst = instance("test:food", %{})

      _ =
        HongqigongAccept.handle(
          conn,
          conn.character,
          inst,
          food_data(%{from_gender: "女性", from_family_name: "武当派", from_id: "player-1"}),
          "张三"
        )

      assert_receive %Event{
                       topic: "give_character_object/result",
                       data: %{ok: true, instance_id: id} = payload
                     },
                     1000

      assert id == inst.id
      assert payload.can_learn_set["can_learn/hong/xiaoyaoyou"] == 1
      assert payload.improve_skill_batch["martial-cognize"] == 1_500_000
    end

    test "优质食物但非本人制作（from_id != by）-> 收下不授（can_learn_set 空）" do
      conn = npc_conn("gaibang_hong", "洪七公", "clone_lib:turou")
      inst = instance("test:food", %{})

      _ =
        HongqigongAccept.handle(
          conn,
          conn.character,
          inst,
          food_data(%{from_id: "someone-else", from_gender: "女性"}),
          "张三"
        )

      assert_receive %Event{
                       topic: "give_character_object/result",
                       data: %{ok: true, can_learn_set: set}
                     },
                     1000

      assert set == %{}
    end
  end

  # ---- 夹具 ----

  defp clone_lib_character(world, id) do
    zone = Enum.find(world.zones, &(&1.id == "clone_lib"))

    zone.characters
    |> Map.values()
    |> Enum.find(&(&1.id == id))
  end

  defp npc_conn(id, name, _item_id) do
    %Kalevala.Character.Conn{
      character: %Kalevala.Character{
        id: id,
        name: name,
        room_id: "test:room",
        inventory: [],
        meta: %NonPlayerMeta{
          zone_id: "test",
          vitals: Kantele.Character.Vitals.new(),
          stats: Kantele.Character.Stats.new(),
          combat: Kantele.Character.Combat.new()
        }
      },
      private: %Kalevala.Character.Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp instance(item_id, meta) do
    %Item.Instance{
      id: "inst-#{:erlang.unique_integer([:monotonic])}",
      item_id: item_id,
      created_at: DateTime.utc_now(),
      meta: meta
    }
  end

  defp data(overrides \\ %{}) do
    Map.merge(
      %{
        reply_to: self(),
        from_id: "player-1",
        from_name: "张三",
        from_family_beggarlvl: 0,
        from_gongxian: 0,
        from_temp_have_cloth: 0,
        from_temp_newtitle: nil
      },
      overrides
    )
  end

  defp food_data(overrides \\ %{}) do
    Map.merge(
      %{
        reply_to: self(),
        from_id: "player-1",
        from_name: "张三",
        from_gender: "女性",
        from_family_name: "武当派",
        from_couple_id: nil,
        from_can_learn_hong_xiaoyaoyou: 0
      },
      overrides
    )
  end

  defp spawn_noop do
    spawn(fn -> Process.sleep(:infinity) end)
  end
end
