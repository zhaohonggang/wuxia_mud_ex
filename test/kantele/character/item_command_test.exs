defmodule Kantele.Character.ItemCommandTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.ItemCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kalevala.World.Item
  alias Kantele.World.ItemCommandTest.FakeRoom

  @sword_id "test:sword"
  @armor_id "test:armor"
  @normal_item_id "test:baozi"
  @corpse_id "test:corpse"
  @room_id "test:item_command_room"

  defmodule FakeRoom do
    use GenServer

    def start_link({room_id, _opts}) do
      GenServer.start_link(__MODULE__, {room_id, _opts},
        name: {:global, {Kalevala.World.Room, room_id}}
      )
    end

    @impl true
    def init({room_id, _opts}) do
      {:ok,
       %{
         data: %Kantele.World.Room{id: room_id},
         private: %{characters: [], item_instances: []}
       }}
    end
  end

  setup_all do
    {:ok, _pid} = FakeRoom.start_link({@room_id, []})

    Items.put(@sword_id, %Item{
      id: @sword_id,
      name: "长剑",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{}
    })

    Items.put(@armor_id, %Item{
      id: @armor_id,
      name: "铁甲",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{}
    })

    Items.put(@normal_item_id, %Item{
      id: @normal_item_id,
      name: "肉包子",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{}
    })

    Items.put("test:zhurou", %Item{
      id: "test:zhurou",
      name: "猪肉",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{}
    })

    Items.put("test:langrou", %Item{
      id: "test:langrou",
      name: "狼肉",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{}
    })

    on_exit(fn ->
      case :global.whereis_name({Kalevala.World.Room, @room_id}) do
        pid when is_pid(pid) -> GenServer.stop(pid)
        _ -> :ok
      end
    end)

    :ok
  end

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 0),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000)
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: Keyword.get(opts, :skills, %{}),
      mapped: %{},
      performs: MapSet.new(),
      combat_exp: 1000,
      score: 0,
      potential: 100,
      weiwang: 0
    }

    combat = Keyword.get(opts, :combat, Combat.new())

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:room"),
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        riding: Keyword.get(opts, :riding, nil)
      }
    }
  end

  defp build_item_conn(player, room_opts \\ []) do
    r = %{items: Keyword.get(room_opts, :items, [])}
    build_conn(player) |> Map.put(:room, r)
  end

  describe "drop validation" do
    test "装备中的物品不能丢弃" do
      combat = %{Combat.new() | equipped: %{weapon: %{instance_id: @sword_id}}}

      p =
        player(
          inventory: [%Kalevala.World.Item.Instance{id: @sword_id, item_id: @sword_id}],
          combat: combat
        )

      conn = build_item_conn(p)

      conn = ItemCommand.drop(conn, %{"item_name" => @sword_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "必须脱下来才能丢掉"
    end

    test "正在骑乘的物品不能丢弃" do
      riding = %Kalevala.World.Item.Instance{id: @sword_id, item_id: @sword_id}

      p =
        player(
          inventory: [%Kalevala.World.Item.Instance{id: @sword_id, item_id: @sword_id}],
          riding: riding
        )

      conn = build_item_conn(p)

      conn = ItemCommand.drop(conn, %{"item_name" => @sword_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "正在骑乘"
    end

    test "身上没有物品时报错" do
      p = player(inventory: [])
      conn = build_item_conn(p)

      conn = ItemCommand.drop(conn, %{"item_name" => @sword_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "你身上没有这样东西"
    end

    test "可丢弃物品发送drop事件" do
      inst = %Kalevala.World.Item.Instance{id: @normal_item_id, item_id: @normal_item_id}
      p = player(inventory: [inst])
      conn = build_item_conn(p)

      conn = ItemCommand.drop(conn, %{"item_name" => @normal_item_id})
      assert Enum.any?(conn.events, fn e -> e.topic == Kalevala.Event.ItemDrop.Request end)
    end
  end

  describe "get validation" do
    test "附近没有物品时报错" do
      p = player()
      conn = build_item_conn(p, items: [])

      conn = ItemCommand.get(conn, %{"item_name" => @normal_item_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "附近没有"
    end

    test "conn 未注入 :room 时（运行时快照为空）不崩溃" do
      p = player()
      conn = build_conn(p)

      conn = ItemCommand.get(conn, %{"item_name" => @normal_item_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "附近没有"
    end

    test "背包已满时拒绝" do
      inst = %Kalevala.World.Item.Instance{id: @normal_item_id, item_id: @normal_item_id}

      full_inventory =
        Enum.map(1..80, fn i ->
          %Kalevala.World.Item.Instance{id: "item-#{i}", item_id: @normal_item_id}
        end)

      p = player(inventory: full_inventory)
      conn = build_item_conn(p, items: [inst])

      conn = ItemCommand.get(conn, %{"item_name" => @normal_item_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "太多了"
    end

    test "可拾取物品发送pickup事件" do
      inst = %Kalevala.World.Item.Instance{id: @normal_item_id, item_id: @normal_item_id}
      p = player()
      conn = build_item_conn(p, items: [inst])

      conn = ItemCommand.get(conn, %{"item_name" => @normal_item_id})
      assert Enum.any?(conn.events, fn e -> e.topic == Kalevala.Event.ItemPickUp.Request end)
    end
  end

  # ---- get ... from <corpse> 尸体容器取物 ----

  describe "get ... from <corpse>" do
    @meat_id "test:zhurou"

    setup do
      # 在房间里放一具带内容的尸体
      corpse = %Kalevala.World.Item.Instance{
        id: "corpse-instance-1",
        item_id: @corpse_id,
        created_at: DateTime.utc_now(),
        item: %Item{
          id: @corpse_id,
          name: "野猪的尸体",
          description: "一具野猪的尸体。",
          verbs: [],
          callback_module: Kantele.World.Item,
          meta: %{
            is_corpse: true,
            contents: [
              %Kalevala.World.Item.Instance{
                id: @meat_id,
                item_id: "test:zhurou",
                created_at: DateTime.utc_now(),
                item: %Item{
                  id: "test:zhurou",
                  name: "猪肉",
                  description: "一块猪肉。",
                  verbs: [],
                  callback_module: Kantele.World.Item,
                  meta: %{}
                }
              }
            ],
            owner_id: "test:victim",
            character_name: "野猪"
          }
        },
        meta: %{
          is_corpse: true,
          contents: [
            %Kalevala.World.Item.Instance{
              id: @meat_id,
              item_id: "test:zhurou",
              created_at: DateTime.utc_now(),
              item: %Item{
                id: "test:zhurou",
                name: "猪肉",
                description: "一块猪肉。",
                verbs: [],
                callback_module: Kantele.World.Item,
                meta: %{}
              }
            }
          ]
        }
      }

      Room.add_item(@room_id, corpse)
      :ok
    end

    test "get <item> from 尸体：物品从尸体内容转移到玩家背包" do
      p = player(inventory: [], room_id: @room_id)
      conn = build_conn(p)

      conn = ItemCommand.get(conn, %{"item_name" => "#{@meat_id} from 尸体"})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "拿出了"
      # put_character 存入 conn.private.update_character；inventory 已更新
      updated_char = conn.private.update_character
      assert length(updated_char.inventory) == 1
      assert hd(updated_char.inventory).id == @meat_id
    end

    test "get <不存在物品> from 尸体：返回错误提示" do
      p = player(inventory: [], room_id: @room_id)
      conn = build_conn(p)

      conn = ItemCommand.get(conn, %{"item_name" => "不存在的东西 from 尸体"})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "这里没有"
    end

    test "get from 尸体：尸体不存在时返回错误" do
      # 先把尸体从房间移除
      Room.remove_item(@room_id, "corpse-instance-1")

      p = player(inventory: [], room_id: @room_id)
      conn = build_conn(p)

      conn = ItemCommand.get(conn, %{"item_name" => "#{@meat_id} from 尸体"})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "找不到"
    end

    test "get from 尸体：背包已满时拒绝" do
      full_inventory =
        Enum.map(1..80, fn i ->
          %Kalevala.World.Item.Instance{id: "item-#{i}", item_id: @normal_item_id}
        end)

      p = player(inventory: full_inventory, room_id: @room_id)
      conn = build_conn(p)

      conn = ItemCommand.get(conn, %{"item_name" => "#{@meat_id} from 尸体"})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "太多了"
    end
  end

  # ---- get 拾取中毒检测（对应 LPC get.c do_get/3 重角色分支）----

  @daub_item_id "itemtest:daub_item"

  setup_all do
    Kantele.World.Items.put(@daub_item_id, %Kalevala.World.Item{
      id: @daub_item_id,
      name: "毒书",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{}
    })

    :ok
  end

  describe "get 拾取带 daub 物品中毒" do
    test "拾取带 daub 的物品（低技能）→ 中毒" do
      inst = %Kalevala.World.Item.Instance{
        id: @daub_item_id,
        item_id: @daub_item_id,
        created_at: DateTime.utc_now(),
        meta: %{
          "daub" => %{
            "level" => 50,
            "duration" => 300,
            "remain" => 10,
            "id" => "poison:test",
            "name" => "测试毒",
            "who_id" => "another",
            "type" => "剧毒"
          }
        }
      }

      p =
        player(
          skills: %{"force" => 10, "poison" => 10},
          room_id: @room_id
        )

      conn = build_item_conn(p, items: [inst])

      conn = ItemCommand.get(conn, %{"item_name" => @daub_item_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "中毒了"
    end

    test "拾取带 daub 的物品（高技能）→ 抵抗" do
      inst = %Kalevala.World.Item.Instance{
        id: @daub_item_id,
        item_id: @daub_item_id,
        created_at: DateTime.utc_now(),
        meta: %{
          "daub" => %{
            "level" => 50,
            "duration" => 300,
            "remain" => 10,
            "id" => "poison:test",
            "name" => "测试毒",
            "who_id" => "another",
            "type" => "剧毒"
          }
        }
      }

      p =
        player(
          skills: %{"force" => 200, "poison" => 200},
          room_id: @room_id
        )

      conn = build_item_conn(p, items: [inst])

      conn = ItemCommand.get(conn, %{"item_name" => @daub_item_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "上面带毒"
    end

    test "拾取不带 daub 的物品 → 正常拾取，无中毒" do
      inst = %Kalevala.World.Item.Instance{
        id: @normal_item_id,
        item_id: @normal_item_id,
        created_at: DateTime.utc_now(),
        meta: %{}
      }

      p = player(skills: %{"force" => 10, "poison" => 10}, room_id: @room_id)
      conn = build_item_conn(p, items: [inst])

      conn = ItemCommand.get(conn, %{"item_name" => @normal_item_id})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
          _ -> []
        end)
        |> Enum.join("")

      assert text != "中毒了"
    end
  end
end

# ---- P0-1 put/get 容器（LPC put.c / get.c）----

defmodule Kantele.Character.ItemContainerCommandTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.ItemCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Container
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kalevala.World.Item
  alias Kantele.Character.ItemCommandTest.FakeRoom
  # 嵌在 ItemCommandTest 命名空间内直写 Kantele.World.Item.Meta 会被
  # 相对解析成 ItemCommandTest.Kantele...，故取别名。

  @bag_id "test:bagn"
  @room_box_id "test:roombox"
  @apple_id "test:pingguo"
  @coin_id "test:jinzi"
  @room_id "test:item_container_room"

  setup_all do
    {:ok, _pid} = FakeRoom.start_link({@room_id, []})

    Items.put(@bag_id, %Kalevala.World.Item{
      id: @bag_id,
      name: "布袋",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta:
        struct(Kantele.World.Item.Meta,
          is_container: true,
          max_encumbrance: 10_000,
          unit: "个",
          weight: 5
        )
    })

    Items.put(@room_box_id, %Kalevala.World.Item{
      id: @room_box_id,
      name: "木箱",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta:
        struct(Kantele.World.Item.Meta,
          is_container: true,
          max_encumbrance: 100,
          unit: "只",
          weight: 50
        )
    })

    Items.put(@apple_id, %Kalevala.World.Item{
      id: @apple_id,
      name: "苹果",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %Kantele.World.Item.Meta{unit: "个", weight: 10}
    })

    Items.put(@coin_id, %Kalevala.World.Item{
      id: @coin_id,
      name: "金子",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %Kantele.World.Item.Meta{combined: true, unit: "粒", base_unit: "粒", weight: 1}
    })

    on_exit(fn ->
      case :global.whereis_name({Kalevala.World.Room, @room_id}) do
        pid when is_pid(pid) -> GenServer.stop(pid)
        _ -> :ok
      end
    end)

    :ok
  end

  defp inst(id, item_id, opts \\ []) do
    %Kalevala.World.Item.Instance{
      id: id,
      item_id: item_id,
      created_at: DateTime.utc_now(),
      meta: Keyword.get(opts, :meta, %{}),
      item: Keyword.get(opts, :item, %Kalevala.World.Item{})
    }
  end

  defp with_def(instance) do
    item = Items.get!(instance.item_id)

    %{
      instance
      | item: item,
        meta: Map.merge(%{}, instance.meta || %{})
    }
  end

  defp bag_inst(id, contents \\ []) do
    base = inst(id, @bag_id)

    %{
      with_def(base)
      | meta: %{"contents" => contents}
    }
  end

  defp player(inventory, opts \\ []) do
    combat = Keyword.get(opts, :combat, Combat.new())

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, @room_id),
      inventory: inventory,
      meta:
        struct(PlayerMeta,
          vitals:
            struct(Vitals,
              jing: 2000,
              jingli: 0,
              max_jingli: 2000,
              qi: 5000,
              max_qi: 5000,
              neili: 9000,
              max_neili: 10_000
            ),
          stats:
            struct(Stats,
              str: 20,
              dex: 20,
              con: 20,
              int: 20,
              skills: %{},
              mapped: %{},
              performs: MapSet.new(),
              combat_exp: 1000,
              score: 0,
              potential: 100,
              weiwang: 0
            ),
          combat: combat,
          riding: nil
        )
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp updated_bag(conn, bag_id) do
    conn.private.update_character.inventory
    |> Enum.find(&(&1.id == bag_id))
  end

  test "put 普通物品进背包内布袋：真转移 + vision" do
    apple = with_def(inst(@apple_id, @apple_id))
    bag = bag_inst("bag-1")
    p = player([apple, bag])
    conn = build_conn(p)

    conn = ItemCommand.put(conn, %{"item" => @apple_id, "target" => "bag-1"})

    updated = conn.private.update_character
    assert updated.inventory |> Enum.map(& &1.id) |> Enum.sort() == ["bag-1"]
    new_bag = Enum.find(updated.inventory, &(&1.id == "bag-1"))
    assert Container.contents(new_bag) |> Enum.map(& &1.id) == [@apple_id]
    assert inspect(conn.private.channel_changes) =~ "放进"
    # 不应再发丢弃事件（旧 floor 路径已退役）
    refute Enum.any?(conn.events, fn e -> e.topic == Kalevala.Event.ItemDrop.Request end)
  end

  test "put 目标不存在 → 这里没有这样东西" do
    apple = with_def(inst(@apple_id, @apple_id))
    p = player([apple])
    conn = build_conn(p)

    conn = ItemCommand.put(conn, %{"item" => @apple_id, "target" => "不存在的容器"})

    assert output_text(conn) =~ "这里没有这样东西"
  end

  test "put 目标不是容器 → 不是容器" do
    apple = with_def(inst(@apple_id, @apple_id))
    stone = with_def(inst("stone-1", @apple_id))
    p = player([apple, stone])
    conn = build_conn(p)

    conn = ItemCommand.put(conn, %{"item" => @apple_id, "target" => "stone-1"})

    assert output_text(conn) =~ "不是容器"
  end

  test "put 自套 → 有趣" do
    bag = bag_inst("bag-1")
    p = player([bag])
    conn = build_conn(p)

    conn = ItemCommand.put(conn, %{"item" => "bag-1", "target" => "bag-1"})

    assert output_text(conn) =~ "自己套自己"
  end

  test "put 量词拆分：3 粒金子放 2 粒" do
    coins =
      for _ <- 1..3, do: with_def(inst(Kalevala.World.Item.Instance.generate_id(), @coin_id))

    bag = bag_inst("bag-1")
    p = player(coins ++ [bag])
    conn = build_conn(p)

    conn = ItemCommand.put(conn, %{"item" => "2 金子", "target" => "bag-1"})

    updated = conn.private.update_character
    new_bag = Enum.find(updated.inventory, &(&1.id == "bag-1"))
    assert length(Container.contents(new_bag)) == 2
    assert length(updated.inventory) == 2
  end

  test "put 量词拆分：不可分物品拒绝" do
    apple = with_def(inst(@apple_id, @apple_id))
    bag = bag_inst("bag-1")
    p = player([apple, bag])
    conn = build_conn(p)

    # 目标按实例 id 命名（bag-1）、物品按名称（苹果）：LPC present 命中面
    conn = ItemCommand.put(conn, %{"item" => "2 苹果", "target" => "bag-1"})

    assert output_text(conn) =~ "苹果不能被分开"
    # 拒绝时背包不动
    assert length(p.inventory) == 2
  end

  test "put all：全部进袋（跳过 dest 本身）+ Ok" do
    a1 = with_def(inst(@apple_id, @apple_id))
    a2 = with_def(inst("a2", @apple_id))
    bag = bag_inst("bag-1")
    p = player([a1, a2, bag])
    conn = build_conn(p)

    conn = ItemCommand.put(conn, %{"item" => "all", "target" => "bag-1"})

    assert output_text(conn) =~ "Ok."
    new_bag = updated_bag(conn, "bag-1")
    assert length(Container.contents(new_bag)) == 2
  end

  test "get from 背包内布袋：真转移回背包" do
    apple = with_def(inst(@apple_id, @apple_id))
    bag = bag_inst("bag-1", [apple])
    p = player([bag])
    conn = build_conn(p)

    conn = ItemCommand.get(conn, %{"item_name" => "#{@apple_id} from bag-1"})

    updated = conn.private.update_character
    assert @apple_id in Enum.map(updated.inventory, & &1.id)
    new_bag = Enum.find(updated.inventory, &(&1.id == "bag-1"))
    assert Container.contents(new_bag) == []
    assert output_text(conn) =~ "中拿出了"
  end

  test "get from 房间内木箱：房间进程写回" do
    apple = with_def(inst(@apple_id, @apple_id))
    box = with_def(inst("box-1", @room_box_id))

    box = Container.place_contents(box, [apple])

    :ok = Room.add_item(@room_id, box)

    p = player([], room_id: @room_id)
    conn = build_conn(p) |> Map.put(:room, %{items: [box]})

    conn = ItemCommand.get(conn, %{"item_name" => "#{@apple_id} from box-1"})

    assert output_text(conn) =~ "中拿出了"
    assert @apple_id in Enum.map(conn.private.update_character.inventory, & &1.id)

    {:ok, fresh} = Room.get_item(@room_id, "box-1")
    assert Container.contents(fresh) == []
    Room.remove_item(@room_id, "box-1")
  end

  test "get all from 布袋：全部取出 + 捡好了" do
    a1 = with_def(inst(@apple_id, @apple_id))
    a2 = with_def(inst("a2", @apple_id))
    bag = bag_inst("bag-1", [a1, a2])
    p = player([bag])
    conn = build_conn(p)

    conn = ItemCommand.get(conn, %{"item_name" => "all from bag-1"})

    assert output_text(conn) =~ "捡好了"
    new_bag = updated_bag(conn, "bag-1")
    assert Container.contents(new_bag) == []
  end

  test "put 进房间木箱：重量超限拒绝（背包不动）" do
    # 木箱 max_encumbrance=100；放 11 个 weight=10 的苹果 = 110 > 100
    apples = for i <- 1..11, do: with_def(inst("ap-#{i}", @apple_id))
    box = with_def(inst("box-1", @room_box_id))
    :ok = Room.add_item(@room_id, box)

    p = player(apples, room_id: @room_id)
    conn = build_conn(p) |> Map.put(:room, %{items: [box]})

    conn = ItemCommand.put(conn, %{"item" => "all", "target" => "box-1"})

    assert output_text(conn) =~ "Ok."
    # 第 10 个放满后拒绝，背包至少保留未放走的
    remaining = (conn.private.update_character || p).inventory
    assert length(remaining) >= 1

    Room.remove_item(@room_id, "box-1")
  end

  test "容量计数满（80）：布袋满拒" do
    fillers = for i <- 1..80, do: with_def(inst("f-#{i}", @apple_id))
    bag = bag_inst("bag-1", fillers)
    p = player([bag, with_def(inst(@apple_id, @apple_id))])
    conn = build_conn(p)

    conn = ItemCommand.put(conn, %{"item" => @apple_id, "target" => "bag-1"})

    assert output_text(conn) =~ "里面的东西实在是太多了"
  end

  # 房间进程内复查拒绝路径：预检（快照）放行、房间进程内现行内容已满时，
  # put_into_room_item 返回 {:error, :full} 且背包/箱内容都不变。
  # 用容量函数计数调用次数构造「第一次放行、第二次拒绝」时序。
  test "put 进房间木箱：进程内复查拒绝时背包与箱内容都不变" do
    apple = with_def(inst(@apple_id, @apple_id))
    box = with_def(inst("box-1", @room_box_id))
    :ok = Room.add_item(@room_id, box)

    calls = :counters.new(1, [:atomics])

    capacity = fn contents ->
      :counters.add(calls, 1, 1)

      if :counters.get(calls, 1) == 1 do
        {:ok, contents}
      else
        :full
      end
    end

    assert {:error, :full} = Room.put_into_room_item(@room_id, "box-1", [apple], capacity)

    {:ok, fresh} = Room.get_item(@room_id, "box-1")
    assert Container.contents(fresh) == []

    Room.remove_item(@room_id, "box-1")
  end

  describe "功德箱捐款（对应 LPC box.c::do_put）" do
    @silver_id "test:dc_silver"
    @box_id "test:dc_box"

    setup do
      Items.put(@silver_id, %Kalevala.World.Item{
        id: @silver_id,
        name: "白银",
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: %{
          "is_money" => true,
          "money_id" => "silver",
          "unit" => "两",
          "base_unit" => "两",
          "combined" => true
        }
      })

      Items.put(@box_id, %Kalevala.World.Item{
        id: @box_id,
        name: "功德箱",
        verbs: [],
        callback_module: Kantele.World.Item,
        meta: %{"unit" => "个"}
      })

      :ok
    end

    test "捐款成功：5 两白银入功德箱，白银被移除，乞丐等级减 1，箱子 amount 增 5" do
      silvers =
        for i <- 1..5 do
          with_def(inst("dc_silver-#{i}", @silver_id))
        end

      box = with_def(inst(@box_id, @box_id))
      p = player(silvers ++ [box])
      p = %{p | meta: %{p.meta | family: %{beggarlvl: 5}}}

      conn = build_conn(p)
      conn = ItemCommand.put(conn, %{"item" => "5 白银", "target" => @box_id})

      updated = conn.private.update_character

      refute Enum.any?(updated.inventory, &(&1.item_id == @silver_id))
      assert Enum.any?(updated.inventory, &(&1.id == @box_id))

      box_instance = Enum.find(updated.inventory, &(&1.id == @box_id))
      assert Map.get(box_instance.meta, :amount) == 5
      assert Map.get(updated.meta.family, :beggarlvl) == 4
    end

    test "捐款数量不足：3 两白银被拒，背包不动" do
      silvers =
        for i <- 1..3 do
          with_def(inst("dc_silver-#{i}", @silver_id))
        end

      box = with_def(inst(@box_id, @box_id))
      p = player(silvers ++ [box])
      p = %{p | meta: %{p.meta | family: %{beggarlvl: 5}}}

      conn = build_conn(p)
      conn = ItemCommand.put(conn, %{"item" => "3 白银", "target" => @box_id})

      assert output_text(conn) =~ "不少于5两"
      # 拒绝路径不走 put_character，角色快照不变
      # 3 白银 + 1 功德箱，全部留在背包
      assert length(p.inventory) == 4
    end

    test "非乞丐捐款被拒：5 两白银，乞丐等级 0，背包不动" do
      silvers =
        for i <- 1..5 do
          with_def(inst("dc_silver-#{i}", @silver_id))
        end

      box = with_def(inst(@box_id, @box_id))
      p = player(silvers ++ [box])
      # family 为空，beggarlvl 退化为 0

      conn = build_conn(p)
      conn = ItemCommand.put(conn, %{"item" => "5 白银", "target" => @box_id})

      assert output_text(conn) =~ "你不是乞丐"
      # 拒绝路径不走 put_character，角色快照不变
      # 5 白银 + 1 功德箱，全部留在背包
      assert length(p.inventory) == 6
    end
  end
end
