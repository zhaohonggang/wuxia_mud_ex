defmodule Kantele.Item.Effect.GiftTest do
  @moduledoc """
  天赋仙丹（LPC `clone/fam/gift/gift.c::do_effect` + perwan/kardan/youthdan）测试。
  
  盯四件事：
  1. `gift.c` 逐行：`no_gift` 拒绝、四档特技加成、计数（all/gift_all/fail/succeed）、
     `all > 10` 无效、`random(100) >= point` 判失败、成功属性 +1 与文案；
  2. 三件特殊仙丹：perwan（per>=40 呕吐）、kardan（kar>=30 呕吐）、youthdan（已有 youth 呕吐）；
  3. `EatCommand` 端到端：only_do_effect 物品不受 verbs 判定、实例消耗、拒绝不消耗；
  4. 真实世界数据：`clone_lib:str2` 等 12 颗仙丹带 `effect.kind = "gift"`。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Verb
  alias Kalevala.World.Item
  alias Kantele.Character.EatCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Item.Effect.Gift
  alias Kantele.World.Items

  @gift_id "test:str2"
  @perwan_id "test:perwan"
  @kardan_id "test:kardan"
  @youthdan_id "test:youthdan"

  setup_all do
    Items.put(@gift_id, %Item{
      id: @gift_id,
      name: "白虎赐元丹",
      # 故意不给 eat 动词：验证 LPC eat.c 的 only_do_effect 放宽
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{
        value: 50_000,
        weight: 50,
        unit: "颗",
        effect: %{
          kind: "gift",
          type: "str",
          point: 70,
          name: "先天膂力",
          msg: "突然间你只觉双臂几乎爆裂，充满了力量。"
        }
      }
    })

    Items.put(@perwan_id, %Item{
      id: @perwan_id,
      name: "萦香丸",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{unit: "粒", effect: %{kind: "perwan"}}
    })

    Items.put(@kardan_id, %Item{
      id: @kardan_id,
      name: "福缘丹",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{unit: "粒", effect: %{kind: "kardan"}}
    })

    Items.put(@youthdan_id, %Item{
      id: @youthdan_id,
      name: "驻颜丹",
      verbs: [],
      callback_module: Kantele.World.Item,
      meta: %{unit: "粒", effect: %{kind: "youthdan"}}
    })

    :ok
  end

  defp player(opts \\ []) do
    stats = %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: 20,
      con: 20,
      int: 20,
      per: Keyword.get(opts, :per, 20),
      kar: Keyword.get(opts, :kar, 20),
      skills: %{},
      mapped: %{},
      performs: MapSet.new()
    }

    vitals = %Vitals{
      qi: 1000,
      max_qi: 1000,
      jing: 1000,
      max_jing: 1000,
      neili: 1000,
      max_neili: 1000,
      food: 200,
      water: 200
    }

    meta = %PlayerMeta{
      stats: stats,
      vitals: vitals,
      marks: Keyword.get(opts, :marks, %{}),
      env: Keyword.get(opts, :env, %{}),
      combat: Kantele.Character.Combat.new()
    }

    instance = %Kalevala.World.Item.Instance{
      id: "仙丹",
      item_id: Keyword.get(opts, :item_id, @gift_id),
      created_at: DateTime.utc_now()
    }

    %Kalevala.Character{
      id: "gift-test",
      name: "测试者",
      pid: self(),
      room_id: "test:room",
      attributes: Keyword.get(opts, :attributes, %{}),
      inventory: [instance],
      meta: meta
    }
  end

  defp item(id), do: Kantele.World.Item.fetch(id)

  describe "gift.c::do_effect" do
    test "成功：属性 +1、三类计数、vision 与两段私发文案" do
      character = player()

      assert {:ok, updated, %{vision: vision, self_text: text}} =
               Gift.apply(character, item(@gift_id), random: 0)

      assert updated.meta.stats.str == 21
      assert updated.meta.marks["gift/str/all"] == 1
      assert updated.meta.marks["gift/gift_all"] == 1
      assert updated.meta.marks["gift/str/succeed"] == 1
      refute Map.has_key?(updated.meta.marks, "gift/str/fail")

      assert vision == "$N一仰脖，吞下一颗白虎赐元丹。\n"
      assert text == "突然间你只觉双臂几乎爆裂，充满了力量。你的先天膂力永久增加一点。\n"
    end

    test "失败（random(100) >= point）：属性不变，记 fail" do
      character = player()

      assert {:ok, updated, %{self_text: text}} =
               Gift.apply(character, item(@gift_id), random: 70)

      assert updated.meta.stats.str == 20
      assert updated.meta.marks["gift/str/all"] == 1
      assert updated.meta.marks["gift/str/fail"] == 1
      refute Map.has_key?(updated.meta.marks, "gift/str/succeed")
      assert text == "不过你觉得这药好像没起到什么作用。\n"
    end

    test "边界：random 69 成功、70 失败（LPC random(100) >= point）" do
      assert {:ok, ok_char, _} = Gift.apply(player(), item(@gift_id), random: 69)
      assert ok_char.meta.stats.str == 21

      assert {:ok, bad_char, _} = Gift.apply(player(), item(@gift_id), random: 70)
      assert bad_char.meta.stats.str == 20
    end

    test "同类已服超过 10 颗：一律「好象没什么效果」，不再判成败" do
      character = player(marks: %{"gift/str/all" => 10, "gift/gift_all" => 10})
      assert {:ok, updated, %{self_text: text}} = Gift.apply(character, item(@gift_id), random: 0)

      assert text == "你觉得这药好象没什么效果。\n"
      assert updated.meta.stats.str == 20
      assert updated.meta.marks["gift/str/all"] == 11
      assert updated.meta.marks["gift/gift_all"] == 11
      refute Map.has_key?(updated.meta.marks, "gift/str/succeed")
      refute Map.has_key?(updated.meta.marks, "gift/str/fail")
    end

    test "env/no_gift 命中：拒绝并给出原文提示" do
      character = player(env: %{"no_gift" => "str,int"})

      assert {:reject, text} = Gift.apply(character, item(@gift_id), random: 0)

      assert text == "你设置了不服用先天膂力(str)类仙丹，如需服用请取消限制。\n"
    end

    test "env/no_gift 不含该 type：照常服用" do
      character = player(env: %{"no_gift" => "con,dex"})
      assert {:ok, updated, _} = Gift.apply(character, item(@gift_id), random: 0)
      assert updated.meta.stats.str == 21
    end

    test "四档特技加成：emperor+25 / queen+20 / lonely+15 / lucky+10" do
      for {skill, bonus} <- [{"emperor", 25}, {"queen", 20}, {"lonely", 15}, {"lucky", 10}] do
        attributes = %{"special_skills" => %{skill => true}}
        character = player(attributes: attributes)

        # point 70 + bonus - 1 → 成功
        assert {:ok, ok_char, _} = Gift.apply(character, item(@gift_id), random: 70 + bonus - 1)
        assert ok_char.meta.stats.str == 21, "#{skill} 加成未生效"

        # point 70 + bonus → 失败
        assert {:ok, bad_char, _} = Gift.apply(character, item(@gift_id), random: 70 + bonus)
        assert bad_char.meta.stats.str == 20, "#{skill} 加成过大"
      end
    end

    test "四档特技叠加：emperor+queen+lonely+lucky = +70" do
      attributes = %{
        "special_skills" => %{
          "emperor" => true,
          "queen" => true,
          "lonely" => true,
          "lucky" => true
        }
      }

      character = player(attributes: attributes)

      assert {:ok, ok_char, _} = Gift.apply(character, item(@gift_id), random: 139)
      assert ok_char.meta.stats.str == 21

      assert {:ok, bad_char, _} = Gift.apply(character, item(@gift_id), random: 140)
      assert bad_char.meta.stats.str == 20
    end
  end

  describe "萦香丸 / 福缘丹 / 驻颜丹" do
    test "萦香丸：per<40 → per+1 与文案；per>=40 → 呕吐" do
      assert {:ok, updated, %{vision: vision, self_text: text}} =
               Gift.apply(player(per: 20), item(@perwan_id))

      assert updated.meta.stats.per == 21
      assert vision == "$N一仰脖，吞下一粒萦香丸。\n"
      assert text == "你发觉你的容貌变得漂亮多了。\n"

      assert {:ok, same, %{vision: vision2, self_text: text2}} =
               Gift.apply(player(per: 40), item(@perwan_id))

      assert same.meta.stats.per == 40
      assert vision2 =~ "$N忽然“哇哇”，吐了一地。"
      assert text2 == "你觉得嘴里非常的苦。\n"
    end

    test "福缘丹：kar<30 → kar+1 与文案；kar>=30 → 呕吐" do
      assert {:ok, updated, %{self_text: text}} = Gift.apply(player(kar: 29), item(@kardan_id))
      assert updated.meta.stats.kar == 30
      assert text == "你觉得你的运气开始好起来了。\n"

      assert {:ok, same, %{vision: vision, self_text: text2}} =
               Gift.apply(player(kar: 30), item(@kardan_id))

      assert same.meta.stats.kar == 30
      assert vision =~ "吐了一地"
      assert text2 == "你觉得嘴里非常的苦。\n"
    end

    test "驻颜丹：未持 youth → 授予（attributes + env 镜像）；已持 → 呕吐" do
      assert {:ok, updated, %{self_text: text}} = Gift.apply(player(), item(@youthdan_id))

      assert updated.attributes["special_skills"]["youth"] == true
      assert "youth" in updated.meta.env[:special_skills]
      assert text == "你感觉自己的身体有了莫名其妙的变化。\n"

      already = player(attributes: %{"special_skills" => %{"youth" => true}})

      assert {:ok, same, %{vision: vision, self_text: text2}} =
               Gift.apply(already, item(@youthdan_id))

      assert same.attributes["special_skills"]["youth"] == true
      assert vision =~ "吐了一地"
      assert text2 == "你觉得嘴里非常的苦。\n"
    end
  end

  describe "EatCommand 端到端" do
    test "only_do_effect 物品无 eat 动词也能吃：实例消耗、属性与计数写回" do
      # point=70 的成功率是 70%；端到端链路无法注入 opts[:random]，用应用配置固定成功分支。
      Application.put_env(:ex_venture, :gift_random, 0)
      on_exit(fn -> Application.delete_env(:ex_venture, :gift_random) end)

      conn = EatCommand.run(build_conn(player()), %{"item_name" => "白虎赐元丹"})
      updated = conn.private.update_character || conn.character

      assert updated.inventory == []
      assert updated.meta.stats.str == 21
      assert updated.meta.marks["gift/str/all"] == 1
    end

    test "no_gift 拒绝时实例不消耗、属性不变" do
      conn =
        EatCommand.run(build_conn(player(env: %{"no_gift" => "str"})), %{
          "item_name" => "白虎赐元丹"
        })

      updated = conn.private.update_character || conn.character

      assert length(updated.inventory) == 1
      assert updated.meta.stats.str == 20
    end
  end

  describe "真实世界数据（clone_lib.ucl）" do
    test "12 颗天赋仙丹带 effect.kind = gift，point 按 50/70/85 分档；perwan/kardan/youthdan 已补入" do
      world = Kantele.World.TestWorld.load()

      for {key, point} <- [
            {"str1", 50},
            {"str2", 70},
            {"str3", 85},
            {"int1", 50},
            {"int2", 70},
            {"int3", 85},
            {"con1", 50},
            {"con2", 70},
            {"con3", 85},
            {"dex1", 50},
            {"dex2", 70},
            {"dex3", 85}
          ] do
        item = Enum.find(world.items, &(&1.id == "clone_lib:#{key}"))
        assert item, "缺少 clone_lib:#{key}"
        assert item.meta.effect.kind == "gift"
        assert item.meta.effect.point == point
        assert Enum.any?(item.verbs, &(&1.key == :eat)), "#{key} 缺少 eat 动词"
      end

      for {key, kind, name} <- [
            {"perwan", "perwan", "萦香丸"},
            {"kardan", "kardan", "福缘丹"},
            {"youthdan", "youthdan", "驻颜丹"}
          ] do
        item = Enum.find(world.items, &(&1.id == "clone_lib:#{key}"))
        assert item, "缺少 clone_lib:#{key}"
        assert item.name == name
        assert item.meta.effect.kind == kind
        assert Enum.any?(item.verbs, &(&1.key == :eat))
      end
    end
  end
end
