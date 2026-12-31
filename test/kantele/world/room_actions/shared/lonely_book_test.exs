defmodule Kantele.World.RoomActions.LonelyBookTest.FakeRoom do
  use GenServer

  def start_link({room_id, opts}) do
    GenServer.start_link(__MODULE__, {room_id, opts},
      name: {:global, {Kalevala.World.Room, room_id}}
    )
  end

  @impl true
  def init({room_id, opts}) do
    {:ok,
     %{
       data: %Kantele.World.Room{id: room_id, state: Keyword.get(opts, :state, %{})},
       private: %{characters: [], item_instances: []}
     }}
  end
end


defmodule Kantele.World.RoomActions.LonelyBookTest do
  @moduledoc """
  Task #1415 第三批：`/clone/lonely/*` 秘籍的房间侧放置动作。

  - yanziwu:huanshi `move jia`
  - emei:ssyb `bai fenmu`
  - gumu:houting `tang coffin` / `niu lock`
  - xuedao:sroad8 `get zhongping from mash` / `enter mash`
  - shenfeng:yongdao3 `get huangjin fu from gate`
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.ItemDescHandlers
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.LonelyBook
  alias Kantele.World.RoomActions.LonelyBookTest.FakeRoom
  alias Kantele.World.SingletonItems

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 500, jing: 300, neili: 300, max_neili: 300, max_qi: 500, max_jing: 300},
        Map.get(overrides, :vitals, %{})
      )

    combat = %{
      Combat.new()
      | busy: Map.get(overrides, :busy, 0),
        enemies: Map.get(overrides, :enemies, [])
    }

    stats =
      overrides
      |> Map.get(:skills, %{})
      |> Enum.reduce(Stats.new(), fn {k, v}, acc -> %{acc | skills: Map.put(acc.skills, k, v)} end)

    %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: combat,
      family: Map.get(overrides, :family),
      temp: %{}
    }
  end

  defp conn_in(room_id, overrides \\ %{}) do
    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: room_id,
        meta: meta(overrides)
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "z", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp run(conn, verb, arg, roll \\ &:rand.uniform/1) do
    LonelyBook.run(conn, %{verb: verb, trailing: arg, room_id: conn.character.room_id}, roll)
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, _channel, event, _opts, _err} -> event.data.text end)
  end

  defp inventory_ids(conn) do
    char = conn.private.update_character || conn.character
    Enum.map(List.wrap(char.inventory), & &1.item_id)
  end

  defp paper_instance do
    %Kalevala.World.Item.Instance{id: "paper1", item_id: "room:paper"}
  end

  setup do
    item_ids = [
      "clone_lib:tianzhuzhi",
      "clone_lib:duoluoyezhi",
      "clone_lib:xiuluozhi",
      "clone_lib:emeijy_book",
      "clone_lib:zhenjing3",
      "clone_lib:zhongping",
      "clone_lib:huangjinfu"
    ]

    Enum.each(item_ids, fn id ->
      Items.put(id, %Kalevala.World.Item{id: id, name: id, meta: %{}})
    end)

    Items.put("room:paper", %Kalevala.World.Item{
      id: "room:paper",
      name: "纸张",
      meta: %{aliases: ["paper", "paper of drawing"], can_draw: true}
    })

    # 单件登记表随进程存活，测试间清掉本批用到的键，避免相互污染
    case :ets.whereis(:kantele_singleton_items) do
      :undefined -> :ok
      _ -> Enum.each(item_ids, &:ets.delete(:kantele_singleton_items, &1))
    end

    %{item_ids: item_ids}
  end

  describe "注册表与 UCL 接线" do
    test "room_action_handlers 覆盖六处房间动词" do
      for {room_id, verb} <- [
            {"yanziwu:huanshi", "do_move"},
            {"emei:ssyb", "do_bai"},
            {"gumu:houting", "do_tang"},
            {"gumu:houting", "do_niu"},
            {"xuedao:sroad8", "do_get"},
            {"xuedao:sroad8", "do_enter"},
            {"shenfeng:yongdao3", "do_get"}
          ] do
        assert {:ok, {Kantele.World.RoomActions.LonelyBook, :run}} =
                 RoomActionHandlers.lookup(room_id, verb)
      end
    end

    test "item_desc room_temp_tiers 注册到两处房间" do
      for room_id <- ["shenfeng:yongdao3", "xuedao:sroad8"] do
        assert {:ok, {Kantele.World.ItemDescHandlers.RoomTempTiers, :run}} =
                 ItemDescHandlers.lookup(room_id, "room_temp_tiers")
      end
    end
  end

  describe "yanziwu:huanshi move jia" do
    setup %{item_ids: _item_ids} do
      room_id = "yanziwu:huanshi:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "参数非 jia → 提示", %{room_id: room_id} do
      conn = run(conn_in(room_id), "move", "foo")
      assert texts(conn) == ["你要干什么？\n"]
    end

    test "命中随机书 → 单件领取入包 + 置 marks/move", %{room_id: room_id} do
      roll = fn
        3 -> 1
        5 -> 1
      end

      conn = run(conn_in(room_id), "move", "jia", roll)
      assert "clone_lib:tianzhuzhi" in inventory_ids(conn)
      assert Room.get_state_by_id(room_id, "marks/move") == 1
      assert Room.get_state_by_id(room_id, "book_id") == "clone_lib:tianzhuzhi"
      assert Room.get_state_by_id(room_id, "can_create") == true
      assert Enum.any?(publishes(conn), &String.contains?(&1, "将书架推了开"))
    end

    test "已取过 → 什么也没发现", %{room_id: room_id} do
      roll = fn
        3 -> 1
        5 -> 1
      end

      _ = run(conn_in(room_id), "move", "jia", roll)
      conn2 = run(conn_in(room_id), "move", "jia", roll)
      assert List.last(texts(conn2)) == "你轻轻地将书架推了开，但什么也没发现。\n"
    end

    test "can_create 未中 → 什么也没发现（且不再重新掷骰）", %{room_id: room_id} do
      roll = fn
        3 -> 2
        5 -> 2
      end

      conn = run(conn_in(room_id), "move", "jia", roll)
      assert texts(conn) == ["你轻轻地将书架推了开，但什么也没发现。\n"]
      assert Room.get_state_by_id(room_id, "can_create") == false

      conn2 = run(conn_in(room_id), "move", "jia", roll)
      assert List.last(texts(conn2)) == "你轻轻地将书架推了开，但什么也没发现。\n"
    end

    test "单件已被他人领走 → 结果你什么都没发现", %{room_id: room_id} do
      SingletonItems.register("clone_lib:tianzhuzhi", %{kind: :npc, id: "npc1", name: "别人"})

      roll = fn
        3 -> 1
        5 -> 1
      end

      conn = run(conn_in(room_id), "move", "jia", roll)
      assert Enum.any?(publishes(conn), &String.contains?(&1, "将书架推了开"))
      assert List.last(texts(conn)) == "结果你什么都没发现！\n"
      assert Room.get_state_by_id(room_id, "marks/move") == nil
    end
  end

  describe "emei:ssyb bai fenmu" do
    setup do
      room_id = "emei:ssyb:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "参数非 fenmu → :not_handled", %{room_id: room_id} do
      assert run(conn_in(room_id), "bai", "foo") == :not_handled
    end

    test "忙乱/战斗中 → 拒绝", %{room_id: room_id} do
      conn = run(conn_in(room_id, busy: 2), "bai", "fenmu")
      assert texts(conn) == ["你忙完了再说吧！\n"]
    end

    test "精力不足 → 拒绝", %{room_id: room_id} do
      conn = run(conn_in(room_id, vitals: %{jing: 100}), "bai", "fenmu")
      assert texts(conn) == ["你精力不足！\n"]
    end

    test "九阳功不足 → 寒冷无比（仍扣精力）", %{room_id: room_id} do
      conn = run(conn_in(room_id), "bai", "fenmu")
      assert List.last(texts(conn)) == "你忽然觉得深潭底寒冷无比，心想还是赶快离开为好。\n"
      char = conn.private.update_character || conn.character
      assert char.meta.vitals.jing == 180
    end

    test "random(250) 未中 → 磕头完毕", %{room_id: room_id} do
      skills = %{"shaolin-jiuyang" => 180, "wudang-jiuyang" => 180}

      roll = fn
        2 -> 1
        250 -> 2
      end

      conn = run(conn_in(room_id, skills: skills), "bai", "fenmu", roll)
      assert List.last(texts(conn)) == "磕头完毕，你缓缓站起身来。默默地注视着坟墓，不禁思绪万千。\n"
    end

    test "命中 → 取峨嵋九阳功单件（躲闪不足则昏厥但仍有下文）", %{room_id: room_id} do
      skills = %{
        "shaolin-jiuyang" => 180,
        "wudang-jiuyang" => 180,
        "dodge" => 1,
        "martial-cognize" => 1
      }

      roll = fn
        2 -> 1
        250 -> 1
      end

      conn = run(conn_in(room_id, skills: skills), "bai", "fenmu", roll)
      assert "clone_lib:emeijy_book" in inventory_ids(conn)
      char = conn.private.update_character || conn.character
      assert char.meta.damage.ghost == true
      assert List.last(texts(conn)) == "你赶忙将盒子里的东西拿了出来。\n"
    end

    test "单件已被领走 → 盒子是空的", %{room_id: room_id} do
      SingletonItems.register("clone_lib:emeijy_book", %{kind: :npc, id: "npc1", name: "别人"})

      skills = %{
        "shaolin-jiuyang" => 180,
        "wudang-jiuyang" => 180,
        "dodge" => 220,
        "martial-cognize" => 220
      }

      roll = fn
        2 -> 1
        250 -> 1
      end

      conn = run(conn_in(room_id, skills: skills), "bai", "fenmu", roll)
      assert List.last(texts(conn)) == "你回头一看，却发现盒子是空的！\n"
      assert inventory_ids(conn) == []
    end
  end

  describe "gumu:houting tang coffin / niu lock" do
    setup %{item_ids: _item_ids} do
      room_id = "gumu:houting:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "参数非 coffin → 提示", %{room_id: room_id} do
      conn = run(conn_in(room_id), "tang", "foo")
      assert texts(conn) == ["你要躺在哪儿？\n"]
    end

    test "已躺进棺材 → 提示", %{room_id: room_id} do
      roll = fn 10 -> 1 end
      conn0 = run(conn_in(room_id), "tang", "coffin", roll)
      conn = run(conn0, "tang", "coffin", roll)
      assert List.last(texts(conn)) == "你现在已经躺进棺材了。\n"
    end

    test "带可作画纸张 → 拓出九阴真经拓本并消耗纸张", %{room_id: room_id} do
      roll = fn 10 -> 9 end
      conn = conn_in(room_id) |> put_inventory([paper_instance()])
      conn2 = run(conn, "tang", "coffin", roll)

      assert Enum.any?(publishes(conn2), &String.contains?(&1, "全部拓了下来"))
      assert "clone_lib:zhenjing3" in inventory_ids(conn2)
      refute "room:paper" in inventory_ids(conn2)
      char = conn2.private.update_character || conn2.character
      assert PlayerMeta.get_temp(char.meta, "tmarks/棺") == 1
      assert Room.get_state_by_id(room_id, "getbook") == 2
    end

    test "纸张不可作画 → 走黑暗分支且纸张保留", %{room_id: room_id} do
      Items.put("huashan:paper", %Kalevala.World.Item{
        id: "huashan:paper",
        name: "信纸",
        meta: %{can_draw: false}
      })

      roll = fn 10 -> 9 end

      conn =
        conn_in(room_id)
        |> put_inventory([%Kalevala.World.Item.Instance{id: "p2", item_id: "huashan:paper"}])

      conn2 = run(conn, "tang", "coffin", roll)

      assert inventory_ids(conn2) == ["huashan:paper"]
      assert Room.get_state_by_id(room_id, "getbook") == 3
      assert Enum.any?(publishes(conn2), &String.contains?(&1, "根本无法看清"))
    end

    test "getbook 未中 → 字迹已被刮掉", %{room_id: room_id} do
      roll = fn 10 -> 1 end
      conn = run(conn_in(room_id), "tang", "coffin", roll)
      assert Enum.any?(publishes(conn), &String.contains?(&1, "字迹已被人故意刮掉"))
      assert Room.get_state_by_id(room_id, "getbook") == 0
    end

    test "躺棺后 niu lock → 落入古墓密室", %{room_id: room_id} do
      roll = fn 10 -> 1 end
      conn0 = run(conn_in(room_id), "tang", "coffin", roll)
      conn = run(conn0, "niu", "lock")
      char = conn.private.update_character || conn.character
      assert char.room_id == "gumu:mishi2"
      assert PlayerMeta.get_temp(char.meta, "tmarks/棺") == nil
    end

    test "未躺棺 niu lock → 提示", %{room_id: room_id} do
      conn = run(conn_in(room_id), "niu", "lock")
      assert texts(conn) == ["你要扭动什么？\n"]
    end
  end

  describe "xuedao:sroad8 get zhongping from mash / enter mash" do
    setup %{item_ids: _item_ids} do
      room_id = "xuedao:sroad8:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "命中目标串 → 取中平枪谱单件 + 置 marks/枪谱", %{room_id: room_id} do
      conn = run(conn_in(room_id), "get", "zhongping from mash")
      assert "clone_lib:zhongping" in inventory_ids(conn)
      assert Room.get_state_by_id(room_id, "marks/枪谱") == 1
    end

    test "其它 get 目标 → :not_handled", %{room_id: room_id} do
      assert run(conn_in(room_id), "get", "sword from bag") == :not_handled
    end

    test "单件已取 → :not_handled", %{room_id: room_id} do
      SingletonItems.register("clone_lib:zhongping", %{kind: :npc, id: "npc1", name: "别人"})
      assert run(conn_in(room_id), "get", "zhongping from mash") == :not_handled
    end

    test "enter mash 非血刀门 → 拒绝", %{room_id: room_id} do
      conn = run(conn_in(room_id), "enter", "mash")
      assert List.last(texts(conn)) == "\n你翻了一下这些零碎，只觉一股血腥气翻涌上来，直欲呕吐。\n"
    end

    test "enter mash 血刀门 → 位移到扬州密道", %{room_id: room_id} do
      conn = conn_in(room_id, family: %{name: "血刀门"})
      conn2 = run(conn, "enter", "mash")
      char = conn2.private.update_character || conn2.character
      assert char.room_id == "city:xdmidao1"
    end

    test "enter 非 mash → 提示", %{room_id: room_id} do
      conn = run(conn_in(room_id), "enter", "foo")
      assert texts(conn) == ["你要进入什么？\n"]
    end
  end

  describe "shenfeng:yongdao3 get huangjin fu from gate" do
    setup %{item_ids: _item_ids} do
      room_id = "shenfeng:yongdao3:test#{System.unique_integer([:positive])}"
      start_supervised!({FakeRoom, {room_id, []}})
      %{room_id: room_id}
    end

    test "内功不足 → 广播纹丝不动", %{room_id: room_id} do
      conn = run(conn_in(room_id), "get", "huangjin fu from gate")
      assert Enum.any?(publishes(conn), &String.contains?(&1, "依然纹丝不动"))
      assert Room.get_state_by_id(room_id, "marks/斧") == nil
    end

    test "内功 > 200 → 拔下黄金斧单件", %{room_id: room_id} do
      conn = run(conn_in(room_id, skills: %{"force" => 201}), "get", "huangjin fu from gate")
      assert "clone_lib:huangjinfu" in inventory_ids(conn)
      assert Room.get_state_by_id(room_id, "marks/斧") == 1
    end

    test "斧已被取走 → :not_handled", %{room_id: room_id} do
      SingletonItems.register("clone_lib:huangjinfu", %{kind: :npc, id: "npc1", name: "别人"})

      assert run(conn_in(room_id, skills: %{"force" => 201}), "get", "huangjin fu from gate") ==
               :not_handled
    end

    test "其它 get 目标 → :not_handled", %{room_id: room_id} do
      assert run(conn_in(room_id, skills: %{"force" => 201}), "get", "sword from bag") ==
               :not_handled
    end
  end

  defp put_inventory(conn, inventory) do
    char = conn.character
    %{conn | character: %{char | inventory: inventory}}
  end
end

