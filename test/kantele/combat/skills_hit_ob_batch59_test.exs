defmodule Kantele.Combat.SkillsHitObBatch59Test do
  @moduledoc """
  `hit_ob/5` 迁移批 59：卸兵刃三项（leiming-bian / shenfeng-bian / shenmen-jian）。

  本批同时补了两处能力：

  - `wield` 的武器槽快照新增 `item_id` 与完整 `instance` —— LPC 卸兵刃是
    `weap->move(environment(me))`，必须保留物品 id 与锻造自定义属性；
  - `Round.disarm` + `extra[:victim_disarm]` + `Combat.disarm/1` +
    `CombatEvent.apply_disarm/1`：清槽、扣武器 apply 加成、背包移除、房间投放。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Combat
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Skills.LeimingBian
  alias Kantele.Combat.Skills.ShenfengBian
  alias Kantele.Combat.Skills.ShenmenJian

  defp max_rng, do: fn n -> n end
  defp pass_two_rng, do: fn n -> if n == 2, do: 1, else: n end
  # 指定某些 n 的返回值，其余取最大
  defp rng_with(overrides), do: fn n -> Map.get(overrides, n, n) end

  defp atk(skills, attrs) do
    %{
      skills: skills,
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      neili: 0,
      max_neili: 0,
      mapped: %{},
      gender: "男性"
    }
    |> Map.merge(Map.new(attrs))
  end

  defp vic(skills \\ %{}, attrs \\ []) do
    %{skills: skills, str: 20, dex: 20, con: 20, int: 20, gender: "男性"}
    |> Map.merge(Map.new(attrs))
  end

  describe "leiming-bian" do
    test "技能<=60 / neili<=100 / 对手空手 → 只落 return 1" do
      assert LeimingBian.hit_ob(
               atk(%{"leiming-bian" => 60}, neili: 101),
               vic(%{}, weapon_name: "刀"),
               200,
               0,
               max_rng()
             ) ==
               {0, nil, [], %{plain_damage: 1}}

      assert LeimingBian.hit_ob(
               atk(%{"leiming-bian" => 61}, neili: 100),
               vic(%{}, weapon_name: "刀"),
               200,
               0,
               max_rng()
             ) ==
               {0, nil, [], %{plain_damage: 1}}

      assert LeimingBian.hit_ob(
               atk(%{"leiming-bian" => 61}, neili: 101),
               vic(),
               200,
               0,
               max_rng()
             ) ==
               {0, nil, [], %{plain_damage: 1}}
    end

    test "random(10)<=5 → 不缠兵器，仍 return 1" do
      a = atk(%{"leiming-bian" => 61}, neili: 101, weapon_name: "鞭")

      assert LeimingBian.hit_ob(a, vic(%{}, weapon_name: "刀"), 200, 0, rng_with(%{10 => 6})) ==
               {0, nil, [], %{plain_damage: 1}}
    end

    test "str 对抗成功 → 卸兵刃，自耗 50" do
      a = atk(%{"leiming-bian" => 61}, neili: 101, weapon_name: "鞭")

      assert {0, msg, [], %{attacker_neili: 50, victim_disarm: true, plain_damage: 1}} =
               LeimingBian.hit_ob(a, vic(%{}, weapon_name: "刀"), 200, 0, max_rng())

      assert msg =~ "缠住对方的刀"
      assert msg =~ "放弃了手中的兵刃"
    end

    test "str 对抗失败 → 对手自损 50 内力，自耗 50" do
      a = atk(%{"leiming-bian" => 61}, neili: 101, weapon_name: "鞭")

      assert {0, msg, [], %{attacker_neili: 50, victim_neili: 50, plain_damage: 1}} =
               LeimingBian.hit_ob(a, vic(%{}, str: 100, weapon_name: "刀"), 200, 0, max_rng())

      assert msg =~ "解开了"
    end
  end

  describe "shenfeng-bian" do
    test "进入即抽 body_name，外层门不过时也消耗随机数" do
      parent = self()

      rng = fn n ->
        send(parent, {:rng, n})
        n
      end

      assert ShenfengBian.hit_ob(atk(%{"shenfeng-bian" => 60}, neili: 101), vic(), 200, 0, rng) ==
               {0, nil}

      assert_received {:rng, 12}
    end

    test "neili<=100 → 不触发" do
      assert ShenfengBian.hit_ob(
               atk(%{"shenfeng-bian" => 62}, neili: 100),
               vic(),
               200,
               0,
               max_rng()
             ) ==
               {0, nil}
    end

    test "对手持械 + random(5)>2 + parry 对抗成功 → 封招 1 轮并卸兵刃" do
      a = atk(%{"shenfeng-bian" => 62, "parry" => 100}, neili: 101, weapon_name: "鞭")

      assert {0, msg, [{"busy", %{"rounds" => 1}}],
              %{attacker_neili: 30, victim_disarm: true, plain_damage: 1}} =
               ShenfengBian.hit_ob(a, vic(%{"parry" => 30}, weapon_name: "刀"), 200, 0, max_rng())

      assert msg =~ "缠住对方的刀"
      assert msg =~ "放弃了手中的兵刃"
    end

    test "parry 对抗失败 → 对手自损 50 内力" do
      a = atk(%{"shenfeng-bian" => 62, "parry" => 100}, neili: 101, weapon_name: "鞭")

      assert {0, _msg, [{"busy", %{"rounds" => 1}}],
              %{attacker_neili: 30, victim_neili: 50, plain_damage: 1}} =
               ShenfengBian.hit_ob(a, vic(%{"parry" => 999}, weapon_name: "刀"), 200, 0, max_rng())
    end

    test "random(5)<=2 → 只落 return 1，不封招" do
      a = atk(%{"shenfeng-bian" => 62, "parry" => 100}, neili: 101, weapon_name: "鞭")

      assert ShenfengBian.hit_ob(
               a,
               vic(%{"parry" => 30}, weapon_name: "刀"),
               200,
               0,
               rng_with(%{5 => 3})
             ) == {0, nil, [], %{plain_damage: 1}}
    end

    test "对手空手 + parry 对抗成功 + random(4)==0 → 封招并追加无创伤伤害" do
      a =
        atk(%{"shenfeng-bian" => 62, "parry" => 100, "whip" => 120, "kurong-changong" => 200},
          neili: 101,
          weapon_name: "鞭"
        )

      # times = 120/60+1 = 3；random(3)=3 → busy 3；plain = 100 + 100
      assert {0, msg, [{"busy", %{"rounds" => 3}}], %{attacker_neili: 80, plain_damage: 200}} =
               ShenfengBian.hit_ob(a, vic(%{"parry" => 0}), 200, 0, rng_with(%{4 => 1}))

      assert msg =~ "缠住了对方的"
      assert msg =~ "似乎受了点伤"
    end

    test "对手空手但 random(4)!=0 → 只落 return 1" do
      a =
        atk(%{"shenfeng-bian" => 62, "parry" => 100, "whip" => 120, "kurong-changong" => 200},
          neili: 101,
          weapon_name: "鞭"
        )

      assert ShenfengBian.hit_ob(a, vic(%{"parry" => 0}), 200, 0, rng_with(%{4 => 2})) ==
               {0, nil, [], %{plain_damage: 1}}
    end
  end

  describe "shenmen-jian" do
    test "八道门任一成立 → 不触发" do
      a = atk(%{"shenmen-jian" => 80}, neili: 500, max_neili: 1000)
      v = vic(%{}, weapon_name: "剑", max_neili: 100)

      assert ShenmenJian.hit_ob(a, vic(%{}, max_neili: 100), 200, 0, pass_two_rng()) == {0, nil}
      assert ShenmenJian.hit_ob(%{a | max_neili: 100}, v, 200, 0, pass_two_rng()) == {0, nil}
      assert ShenmenJian.hit_ob(a, v, 99, 0, pass_two_rng()) == {0, nil}
      assert ShenmenJian.hit_ob(%{a | neili: 499}, v, 200, 0, pass_two_rng()) == {0, nil}

      assert ShenmenJian.hit_ob(
               atk(%{"shenmen-jian" => 79}, neili: 500, max_neili: 1000),
               v,
               200,
               0,
               pass_two_rng()
             ) ==
               {0, nil}

      assert ShenmenJian.hit_ob(a, Map.put(v, :busy, 1), 200, 0, pass_two_rng()) == {0, nil}
      assert ShenmenJian.hit_ob(a, v, 200, 0, rng_with(%{2 => 2})) == {0, nil}
    end

    test "过门：封招 2 轮 + (damage-100)/4 创伤 + 卸兵刃" do
      a = atk(%{"shenmen-jian" => 80}, neili: 500, max_neili: 1000)
      v = vic(%{}, weapon_name: "长剑", max_neili: 100)

      assert {25, msg, [{"busy", %{"rounds" => 2}}], %{victim_disarm: true}} =
               ShenmenJian.hit_ob(a, v, 200, 0, pass_two_rng())

      assert msg =~ "神门要穴"
      assert msg =~ "长剑"
    end
  end

  describe "Combat.disarm/1" do
    test "清空武器槽并扣回武器 prop 加成" do
      combat =
        Combat.new()
        |> Combat.equip(:weapon, %{
          name: "长剑",
          skill_type: "sword",
          prop: %{sword: 10},
          instance: %{item_id: "liuxi:changjian"}
        })
        |> Combat.apply_temp(%{sword: 10})

      assert combat.temp.sword == 10

      {combat, snapshot} = Combat.disarm(combat)

      assert Combat.weapon(combat) == nil
      assert combat.temp.sword == 0
      assert snapshot.instance == %{item_id: "liuxi:changjian"}
    end

    test "空手时返回 {combat, nil}" do
      combat = Combat.new()
      assert Combat.disarm(combat) == {combat, nil}
    end
  end

  describe "引擎接线：Round.disarm" do
    test "shenmen-jian 的卸兵刃进入 Round.disarm" do
      a = %Fighter{
        id: "a",
        name: "攻",
        pid: self(),
        str: 300,
        dex: 20,
        con: 20,
        int: 20,
        combat_exp: 0,
        skills: %{"sword" => 200, "shenmen-jian" => 200},
        mapped: %{"sword" => "shenmen-jian"},
        applies: %{damage: 200, armor: 0},
        neili: 600,
        max_neili: 2000,
        weapon_name: "长剑",
        attack_skill: "sword"
      }

      v = %Fighter{
        id: "v",
        name: "守",
        pid: self(),
        str: 20,
        dex: 20,
        int: 20,
        combat_exp: 0,
        mapped: %{},
        skills: %{"dodge" => 1, "parry" => 1},
        con: 10,
        max_neili: 100,
        weapon_name: "铁剑",
        applies: %{armor: 0}
      }

      round = Engine.attack_round(a, v, rng: pass_two_rng())

      assert round.outcome == :hit
      assert round.disarm == true
      assert Enum.any?(round.segments, &String.contains?(&1, "神门要穴"))
    end
  end
end
