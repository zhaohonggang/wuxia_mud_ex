defmodule Kantele.NPC.LiwenxiuHuoTest do
  @moduledoc """
  A-5-f 定向测试：李文秀 `ask_supu`/`ask_parent`/`ask_gaochang` 与
  霍先生 `ask_for_gongzi`（对应 LPC `d/gaochang/npc/liwenxiu.c`、
  `d/dali/npc/huo.c`；UCL 15 条占位）。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Age
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Communication
  alias Kantele.NPC.Huo
  alias Kantele.NPC.Liwenxiu
  alias Kantele.World.Items
  alias Kantele.World.Loader

  @gaochang_room "gaochang:liwenxiu_room"
  @dali_room "dali:huo_room"

  setup_all do
    items = Kantele.World.TestWorld.load().items

    for id <- ["gaochang:map", "clone_lib:gold"] do
      case Enum.find(items, &(&1.id == id)) do
        nil -> :ok
        item -> Items.put(item.id, item)
      end
    end

    for room_id <- [@gaochang_room, @dali_room] do
      case Communication.register("rooms:#{room_id}", Kantele.RoomChannel, room_id: room_id) do
        :ok -> :ok
        {:error, :already_registered} -> :ok
      end
    end

    :ok
  end

  setup do
    for room_id <- [@gaochang_room, @dali_room] do
      opts = [character: %Kalevala.Character{id: "sub-#{room_id}", room_id: room_id}]
      :ok = Communication.subscribe("rooms:#{room_id}", opts)

      on_exit(fn -> Communication.unsubscribe("rooms:#{room_id}", opts) end)
    end

    :ok
  end

  defp asker(opts \\ []) do
    %Kalevala.Character{
      id: "player-a5f",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, @gaochang_room),
      attributes: %{},
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: %Vitals{qi: 5000, max_qi: 5000, jing: 2000, max_jing: 2000},
        stats: %Stats{
          combat_exp: Keyword.get(opts, :combat_exp, 100_000),
          potential: 100,
          score: 10
        },
        title: Keyword.get(opts, :title),
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp liwenxiu_npc, do: %{id: "gaochang:liwenxiu", name: "李文秀", room_id: @gaochang_room}
  defp huo_npc, do: %{id: "dali:huo", name: "霍先生", room_id: @dali_room}

  defp assert_room_text(fragment) do
    assert_receive {:room_message, msg}
    assert String.contains?(msg, fragment)
    msg
  end

  describe "UCL ask_handler 接线" do
    test "李文秀与霍先生都挂上了对应 ask_handler" do
      characters = Kantele.World.TestWorld.load().characters

      liwenxius = Enum.filter(characters, &(&1.name == "李文秀"))
      assert liwenxius != []
      for npc <- liwenxius, do: assert(Map.get(npc.meta, :ask_handler) == "Kantele.NPC.Liwenxiu")

      huos = Enum.filter(characters, &(&1.name == "霍先生"))
      assert huos != []
      for npc <- huos, do: assert(Map.get(npc.meta, :ask_handler) == "Kantele.NPC.Huo")
    end
  end

  describe "李文秀 ask_supu / ask_parent" do
    test "ask_specs 覆盖 5 个闭包占位 + 1 条静态 inquiry" do
      specs = Liwenxiu.ask_specs()

      for keyword <- ~w(苏普 父母 父母之仇 高昌地图 高昌迷宫 白马李三) do
        assert is_map(specs[keyword]), "缺少 #{keyword}"
      end
    end

    test "苏普：广播黯然语 + marks/李1" do
      assert {:ok, :silent, character} = Liwenxiu.execute(asker(), liwenxiu_npc(), "苏普")
      assert_room_text("我自幼父母双亡，苏普是我儿时的伙伴。")
      assert PlayerMeta.get_temp(character.meta, "marks/李1") == 1
    end

    test "父母（未问苏普）：不共戴天，不置 marks/李2" do
      assert {:ok, :silent, character} = Liwenxiu.execute(asker(), liwenxiu_npc(), "父母")
      assert_room_text("父母之仇，不共戴天。")
      assert PlayerMeta.get_temp(character.meta, "marks/李2") == nil
    end

    test "父母之仇（已问苏普）：哽咽语 + marks/李2" do
      asker = asker(temp: %{"marks/李1" => 1})
      assert {:ok, :silent, character} = Liwenxiu.execute(asker, liwenxiu_npc(), "父母之仇")
      assert_room_text("我父母是被觊觎我家高昌地图的奸人所害。")
      assert PlayerMeta.get_temp(character.meta, "marks/李2") == 1
    end

    test "白马李三：静态 inquiry 文本" do
      assert {:ok, :silent, _character} = Liwenxiu.execute(asker(), liwenxiu_npc(), "白马李三")
      assert_room_text("他是我父亲，可是在我懂事之前，父母便都已去世了。")
    end
  end

  describe "李文秀 ask_gaochang 四分支" do
    test "marks/李3：已给过地图" do
      asker = asker(temp: %{"marks/李3" => 1})
      assert {:ok, :silent, _character} = Liwenxiu.execute(asker, liwenxiu_npc(), "高昌地图")
      assert_room_text("我不是已经把地图给过你了吗？")
    end

    test "marks/李2 且 combat_exp < 10000：江湖经验太浅" do
      asker = asker(combat_exp: 9_999, temp: %{"marks/李2" => 1})
      assert {:ok, :silent, _character} = Liwenxiu.execute(asker, liwenxiu_npc(), "高昌迷宫")
      assert_room_text("你的江湖经验太浅，何必去惹事上身？")
    end

    test "未问父母：怒喝并 kill_ob" do
      npc = Map.put(liwenxiu_npc(), :pid, self())
      assert {:ok, :silent, _character} = Liwenxiu.execute(asker(), npc, "高昌迷宫")
      assert_room_text("你也窥视我父母的高昌地图，我跟你拼了！")
      assert_receive %Kalevala.Event{topic: "combat/start"}
    end

    test "marks/李2 且经验达标：发地图 + 经验/潜能/阅历 + marks/李3" do
      asker = asker(combat_exp: 100_000, temp: %{"marks/李2" => 1})
      assert {:ok, :silent, character} = Liwenxiu.execute(asker, liwenxiu_npc(), "高昌地图")

      assert_room_text("高昌迷宫里其实什么都没有，这地图你要就拿去好了。")
      assert_room_text("李文秀拿出")
      assert_room_text("你成功的得到了高昌迷宫地图！")

      assert [%Kalevala.World.Item.Instance{item_id: "gaochang:map"}] = character.inventory
      assert PlayerMeta.get_temp(character.meta, "marks/李3") == 1
      assert Map.get(character.meta.env, "skybook/baima/map") == 1
      assert character.meta.stats.combat_exp > 100_000
      assert character.meta.stats.potential > 100
      assert character.meta.stats.score > 10
    end

    test "已领过 skybook/baima/map：只补发地图，不重复给奖励" do
      asker =
        asker(
          combat_exp: 100_000,
          env: %{"skybook/baima/map" => 1},
          temp: %{"marks/李2" => 1}
        )

      assert {:ok, :silent, character} = Liwenxiu.execute(asker, liwenxiu_npc(), "高昌迷宫")
      assert character.meta.stats.combat_exp == 100_000
      assert character.meta.stats.potential == 100
      assert character.meta.stats.score == 10
      assert [%Kalevala.World.Item.Instance{item_id: "gaochang:map"}] = character.inventory
      assert PlayerMeta.get_temp(character.meta, "marks/李3") == 1
    end
  end

  describe "霍先生 ask_for_gongzi" do
    test "五个别名全部注册" do
      specs = Huo.ask_specs()
      for keyword <- ~w(gongzi payment salary 工资 薪水), do: assert(is_map(specs[keyword]))
    end

    test "非大理镇南王府武将：等升到武将" do
      assert {:ok, :silent, _character} = Huo.execute(asker(), huo_npc(), "工资")
      assert_room_text("等你升到武将再来领工资！")
    end

    test "武将但本月已领：重复领取拒绝" do
      asker =
        asker(
          title: "大理镇南王府武将",
          env: Map.put(%{mud_age: 2 * Age.seconds_per_month()}, "dlpaytimes", 2)
        )

      assert {:ok, :silent, _character} = Huo.execute(asker, huo_npc(), "salary")
      assert_room_text("你本月工资已经领取过了！")
    end

    test "武将且未领本月：发黄金 + dlpaytimes+1" do
      asker = asker(title: "大理镇南王府武将", env: %{mud_age: 2 * Age.seconds_per_month()})

      assert {:ok, :silent, character} = Huo.execute(asker, huo_npc(), "gongzi")
      assert_room_text("这是你本月的份额，收好吧。")

      assert [%Kalevala.World.Item.Instance{item_id: "clone_lib:gold"}] = character.inventory
      assert Map.get(character.meta.env, "dlpaytimes") == 1
    end

    test "同一月再问：gold 不再发" do
      asker =
        asker(
          title: "大理镇南王府武将",
          env: Map.put(%{mud_age: 2 * Age.seconds_per_month()}, "dlpaytimes", 2)
        )

      assert {:ok, :silent, character} = Huo.execute(asker, huo_npc(), "薪水")
      assert character.inventory == []
      assert_room_text("你本月工资已经领取过了！")
    end
  end
end
