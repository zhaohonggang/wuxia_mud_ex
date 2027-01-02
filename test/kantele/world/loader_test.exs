defmodule Kantele.World.LoaderTest do
  @moduledoc """
  `Kantele.World.Loader` 纯逻辑测试：UCL 世界数据加载、NPC/物品/房间解析、技能映射、
  潜能容器、engage 规则等。
  
  合并自：
  - test/kantele/world/loader_combat_test.exs
  - test/kantele/world/loader_object_sets_test.exs
  - test/kantele/world/loader_inquiry_state_test.exs
  - test/kantele/world/loader_room_quarrys_test.exs
  - test/kantele/world/loader_dynamic_spawn_test.exs
  - test/kantele/world/loader_meta_test.exs
  - test/kantele/world/npc_skills_loader_test.exs
  """

  use ExUnit.Case, async: true

  alias Kantele.World.Loader
  alias Kantele.World.Zone
  alias Kantele.World.Item.Meta

  # =========================================================
  # loader_combat_test.exs：NPC 战斗属性与映射特技
  # =========================================================

  @moduletag :world_data

  test "liuxi 区域的 NPC 战斗属性被正确解析" do
    world = Loader.load()
    characters = world.characters

    heihu = Enum.find(characters, &String.contains?(&1.name, "黑虎"))
    assert heihu != nil

    assert heihu.meta.vitals.max_qi == 900
    assert heihu.meta.vitals.qi == 900
    assert heihu.meta.stats.str == 30
    assert heihu.meta.stats.combat_exp == 8000

    assert heihu.meta.stats.skills["unarmed"] == 80
    assert heihu.meta.stats.skills["dodge"] == 70

    assert heihu.meta.combat.temp.attack == 45
    assert heihu.meta.combat.temp.damage == 35
    assert heihu.meta.combat.temp.armor == 20

    assert heihu.meta.combat_config.attitude == "aggressive"
    assert heihu.meta.combat_config.spawn_room_id == "liuxi:shanlu"
    refute heihu.meta.combat_config.no_kill

    assert match?(
             %Kalevala.Brain{
               root: %Kalevala.Brain.Sequence{
                 nodes: [%Kalevala.Brain.ConditionalSelector{nodes: [_condition, _action]}]
               }
             },
             heihu.brain
           )

    action = heihu.brain.root.nodes |> hd() |> Map.get(:nodes) |> List.last()
    assert action.type == Kantele.Character.CombatEngageAction
  end

  test "王师父带映射特技且为点到即止型" do
    world = Loader.load()

    wang = Enum.find(world.characters, &String.contains?(&1.name, "王重九"))
    assert wang != nil

    assert wang.meta.combat_config.no_kill
    assert wang.meta.stats.mapped["sword"] == "liuxin-jian"
    assert wang.meta.stats.mapped["force"] == "liuxi-neigong"
    assert wang.meta.combat.temp.damage == 22
    assert Kantele.Combat.Skills.get("liuxin-jian") != nil
  end

  test "武器/护甲 meta 解析进 Item.Meta" do
    world = Loader.load()

    sword = Enum.find(world.items, &(&1.id == "liuxi:changjian"))
    assert sword != nil
    assert sword.meta.damage == 22
    assert sword.meta.skill_type == "sword"

    cloth = Enum.find(world.items, &(&1.id == "liuxi:bupao"))
    assert cloth != nil
    assert cloth.meta.armor == 2
  end

  test "sammatti 铁匠铺北门连通柳溪山路" do
    world = Loader.load()

    blacksmith = Enum.find(world.rooms, &(&1.id == "sammatti:blacksmith"))

    north = Enum.find(blacksmith.exits, &(&1.exit_name == "north"))

    assert north.end_room_id == "liuxi:shanlu"

    shanlu = Enum.find(world.rooms, &(&1.id == "liuxi:shanlu"))

    south = Enum.find(shanlu.exits, &(&1.exit_name == "south"))

    assert south.end_room_id == "sammatti:blacksmith"
  end

  # =========================================================
  # loader_object_sets_test.exs：房间物品集合随机分支
  # =========================================================

  @tag :world

  test "room_object_sets picks one branch at load time" do
    Loader.reset_unresolved_warnings()
    world = Loader.load()

    daojufang_zone = Enum.find(world.zones, &(&1.id == "taohua"))
    daojufang = Enum.find(daojufang_zone.rooms, fn r -> r.id == "taohua:daojufang" end)

    assert daojufang != nil
    chars_in_room = Enum.filter(world.characters, &(&1.room_id == "taohua:daojufang"))
    assert length(chars_in_room) == 2

    assert length(daojufang.item_instances) >= 1
    assert length(daojufang.item_instances) <= 3

    dongxue_zone = Enum.find(world.zones, &(&1.id == "wudu"))
    dongxue = Enum.find(dongxue_zone.rooms, fn r -> r.id == "wudu:dongxue" end)

    assert dongxue != nil
    item_ids = Enum.map(dongxue.item_instances, & &1.item_id)

    assert Enum.any?(item_ids, &String.contains?(&1, "duanchang")) ||
             Enum.any?(item_ids, &String.contains?(&1, "tongpai"))

    assert length(item_ids) == 1

    house1_zone = Enum.find(world.zones, &(&1.id == "heimuya"))
    house1 = Enum.find(house1_zone.rooms, fn r -> r.id == "heimuya:house1" end)

    assert house1 != nil
    chars_in_house1 = Enum.filter(world.characters, &(&1.room_id == "heimuya:house1"))
    assert length(chars_in_house1) == 1
    assert List.first(chars_in_house1).name in ["东方不败", "侍女"]
    assert (Map.get(house1, :item_instances) || []) == []

    jueqing_zone = Enum.find(world.zones, &(&1.id == "jueqing"))
    house = Enum.find(jueqing_zone.rooms, fn r -> r.id == "jueqing:house" end)

    assert house != nil
    house_items = Enum.map(house.item_instances, & &1.item_id)
    assert Enum.all?(house_items, &String.contains?(&1, "gumu_fengmi"))
    assert length(house_items) == 2
  end

  # =========================================================
  # loader_inquiry_state_test.exs：inquiry_state / max_skill_levels 归一
  # =========================================================

  test "parse_character 归一 inquiry_state 键并保留脚本 map" do
    data = %{
      name: "武修文",
      description: "",
      combat: %{},
      inquiry_state: %{huju_count: 20, beixin_count: 2},
      inquiries: %{
        铁护腕: %{kind: "give_item", item: "shaolin:huwan", count: "huju_count"}
      }
    }

    {_, npc} = Loader.parse_character(%{id: "xiangyang"}, "wuxiuwen", data, %{})

    assert npc.meta.inquiry_state == %{"huju_count" => 20, "beixin_count" => 2}
    assert npc.meta.inquiries["铁护腕"]["kind"] == "give_item"
  end

  test "缺省 inquiry_state 为 %{}" do
    data = %{name: "路人", description: "", combat: %{}}

    {_, npc} = Loader.parse_character(%{id: "test"}, "passerby", data, %{})

    assert npc.meta.inquiry_state == %{}
  end

  test "max_skill_levels 键归一（下划线→连字符，与 Stats.skills 一致）" do
    data = %{
      name: "齐云敖",
      description: "",
      combat: %{},
      inquiries: %{
        毒经中篇: %{
          kind: "give_item",
          item: "wudu:dujing2",
          max_skill_levels: %{poison: 119, wu_du_qishu: 200}
        }
      }
    }

    {_, npc} = Loader.parse_character(%{id: "wudu"}, "qiyunao", data, %{})

    assert npc.meta.inquiries["毒经中篇"]["max_skill_levels"] == %{
             "poison" => 119,
             "wu-du-qishu" => 200
           }
  end

  test "counter_perform 的 min_levels / level_deny 键归一（对齐 Stats.skills）" do
    data = %{
      name: "张三丰",
      description: "",
      combat: %{},
      inquiries: %{
        太极图: %{
          kind: "counter_perform",
          perform_id: "taiji-quan/tu",
          counter_key: "can_perform/taiji-quan/tu",
          max_count: 10,
          min_levels: %{taiji_quan: 250, taiji_shengong: 300, taoism: 300},
          level_deny: %{
            taiji_quan: "你的太极拳法还不到家，要多练练！",
            taiji_shengong: "你的太极神功还不到家，好好修行吧！",
            taoism: "你的道学心法研究的还不够明白，要下功夫苦学才是！"
          }
        }
      }
    }

    {_, npc} = Loader.parse_character(%{id: "wudang"}, "wudang_zhang", data, %{})

    inquiry = npc.meta.inquiries["太极图"]

    assert inquiry["min_levels"] == %{
             "taiji-quan" => 250,
             "taiji-shengong" => 300,
             "taoism" => 300
           }

    assert inquiry["level_deny"] == %{
             "taiji-quan" => "你的太极拳法还不到家，要多练练！",
             "taiji-shengong" => "你的太极神功还不到家，好好修行吧！",
             "taoism" => "你的道学心法研究的还不够明白，要下功夫苦学才是！"
           }

    assert inquiry["max_count"] == 10
  end

  test "#801 rent_helpers 列表与 hire_helper 配置原样落位" do
    helper = %{
      id: "xiakedao_helper_one",
      name: "侠客岛弟子甲",
      npc_level: 1,
      combat_exp: 50_000,
      family: "侠客岛"
    }

    data = %{
      name: "黄衣使者",
      description: "",
      combat: %{},
      inquiry_state: %{rent_helpers: [helper]},
      inquiries: %{
        rent: %{kind: "hire_helper", mode: "list"},
        xiakedao_helper: %{kind: "hire_helper", mode: "hire"}
      },
      accept: [%{kind: "xiakedao_rent", accept: true}]
    }

    {_, npc} = Loader.parse_character(%{id: "xiakedao"}, "renter", data, %{})

    assert [parsed] = npc.meta.inquiry_state["rent_helpers"]
    assert (parsed[:id] || parsed["id"]) == "xiakedao_helper_one"
    assert (parsed[:npc_level] || parsed["npc_level"]) == 1
    assert npc.meta.inquiries["rent"]["mode"] == "list"
    assert Enum.any?(npc.meta.accept, &(&1.kind == "xiakedao_rent"))
  end

  # =========================================================
  # loader_room_quarrys_test.exs：room state.quarrys 归一
  # =========================================================

  defp room(state) do
    data = %{name: "草丛", description: "乱草丛", x: 0, y: 0, z: 0, state: state}
    {_key, room} = Loader.parse_room(%Zone{id: "baituo", name: "白驼山"}, "cao1", data, %{})
    room
  end

  test "对象数组 → %{键 => 权重}（LPC mapp 形态）" do
    room =
      room(%{
        quarrys: [
          %{key: "caihuashe", weight: 100_000},
          %{key: "dushe", weight: 50_000}
        ]
      })

    assert room.state["quarrys"] == %{"caihuashe" => 100_000, "dushe" => 50_000}
  end

  test "含数字的键（lang2）也能还原" do
    room = room(%{quarrys: [%{key: "lang2", weight: 200_000}, %{key: "lang", weight: 100_000}]})

    assert room.state["quarrys"] == %{"lang2" => 200_000, "lang" => 100_000}
  end

  test "普通 map 形态的 state 值原样保留" do
    room = room(%{visitor: 365})

    assert room.state == %{"visitor" => 365}
  end

  test "非 {key, weight} 形状的 list 不误转" do
    room = room(%{some_list: [%{foo: 1}, %{bar: 2}]})

    assert room.state["some_list"] == [%{foo: 1}, %{bar: 2}]
  end

  test "无 state → %{}" do
    assert room(nil).state == %{}
  end

  # =========================================================
  # loader_dynamic_spawn_test.exs：灵蛇杖/蛇杖动态 spawn UCL 校验
  # =========================================================

  setup do
    %{world: Loader.load()}
  end

  test "lingshezhang UCL 配置 convert_lingshe 处理器", %{world: world} do
    item = Enum.find(world.items, &(&1.id == "baituo:lingshezhang"))
    refute item == nil, "baituo:lingshezhang 物品定义缺失"

    actions = item.meta.actions || []

    assert Enum.any?(actions, &(&1.verb == "bian" and &1.handler == "convert_lingshe")),
           "lingshezhang 缺少 convert_lingshe 动作：#{inspect(actions)}"
  end

  test "shezhang UCL 配置 convert_snake 处理器", %{world: world} do
    item = Enum.find(world.items, &(&1.id == "baituo:shezhang"))
    refute item == nil, "baituo:shezhang 物品定义缺失"

    actions = item.meta.actions || []

    assert Enum.any?(actions, &(&1.verb == "bian" and &1.handler == "convert_snake")),
           "shezhang 缺少 convert_snake 动作：#{inspect(actions)}"
  end

  test "lingshe 角色 UCL 配置 bian 动作", %{world: world} do
    baituo_zone = Enum.find(world.zones, &(&1.id == "baituo"))
    refute baituo_zone == nil, "baituo 区域缺失"

    char = Map.get(baituo_zone.characters, :lingshe)
    refute char == nil, "baituo:lingshe 角色定义缺失（zone.characters）"

    add_actions = char.meta.init.add_actions || []

    assert "bian" in add_actions,
           "lingshe 角色 init.add_actions 缺少 bian：#{inspect(add_actions)}"
  end

  test "snake 角色 UCL 配置 bian 动作", %{world: world} do
    baituo_zone = Enum.find(world.zones, &(&1.id == "baituo"))
    refute baituo_zone == nil, "baituo 区域缺失"

    char = Map.get(baituo_zone.characters, :snake)
    refute char == nil, "baituo:snake 角色定义缺失（zone.characters）"

    add_actions = char.meta.init.add_actions || []

    assert "bian" in add_actions,
           "snake 角色 init.add_actions 缺少 bian：#{inspect(add_actions)}"
  end
end
