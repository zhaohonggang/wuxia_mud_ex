defmodule Kantele.Combat.SkillsHitObBatch60Test do
  @moduledoc """
  `hit_ob/5` 迁移批 60：`hit_ob` 内再次 `do_attack` 的七项技能。

  本批补的通道：

  - `Fighter`: `:is_attacking` / `:action_flag` / `:qi` / `:eff_qi` / `:max_qi` /
    `:raw_skills`；
  - `Round.extra_attacks` + `hit_ob` extra `:extra_attacks`（轮数 / 临时
    `apply/attack|damage` / 攻击方 busy / 内力自耗 / 每轮前令对手忙）；
  - `CombatEvent` 逐轮重放结算（重算防守方快照、递归深度保护），
    `combat/attacker-cost` 增加 `busy` 回写。

  `action_flag` 由 LPC `fight()` 的第二击设置，本引擎尚未建模 prepare 双持 /
  `double_attack`，故 liumai / six-finger / rulai-zhang 的追加分支在此以
  `action_flag: 1` 的快照验证逻辑本身（见计划文档 §2.7）。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.CombatEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter

  alias Kantele.Combat.Skills.{
    LiuyangZhang,
    LiumaiShenjian,
    RulaiZhang,
    SixFinger,
    XuedaoDafa,
    YuenvJian,
    ZhemeiShou
  }

  # LPC random(n) = 0..n-1；rng 返回 1..n
  defp max_rng, do: fn n -> n end
  defp min_rng, do: fn _n -> 1 end
  defp rng_with(overrides), do: fn n -> Map.get(overrides, n, n) end

  defp attacker(attrs) do
    %{
      skills: %{},
      raw_skills: %{},
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      neili: 1000,
      max_neili: 1000,
      qi: 1000,
      eff_qi: 1000,
      max_qi: 1000,
      mapped: %{},
      busy: 0,
      action_flag: 0,
      is_attacking: false,
      is_npc: false
    }
    |> Map.merge(Map.new(attrs))
  end

  defp victim(attrs \\ []) do
    %{
      skills: %{},
      raw_skills: %{},
      dex: 20,
      con: 20,
      int: 20,
      str: 20,
      busy: 0
    }
    |> Map.merge(Map.new(attrs))
  end

  defp liumai_skills do
    %{"liumai-shenjian" => 200, "martial-cognize" => 250, "jingluo-xue" => 220}
  end

  describe "liumai-shenjian" do
    test "action_flag=0 → 追加门与溅血门都不成立，仍 return 1" do
      a = attacker(skills: liumai_skills())

      assert LiumaiShenjian.hit_ob(a, victim(dex: 100), 300, 0, max_rng()) ==
               {0, nil, [], %{attacker_neili: 0, plain_damage: 1}}
    end

    test "玩家 random(3)!=1 → 直接 return 0（连溅血分支也跳过）" do
      a = attacker(skills: liumai_skills(), action_flag: 1)

      assert LiumaiShenjian.hit_ob(a, victim(), 300, 0, min_rng()) == {0, nil}
    end

    test "过追加门、溅血门不成立 → 文案 + return 1 + 4 段攻击" do
      # random(3)==1 → rng.(3)=2；attack_time = 200/50 = 4
      a = attacker(skills: liumai_skills(), action_flag: 1)

      assert {0, msg, [], extra} =
               LiumaiShenjian.hit_ob(a, victim(dex: 100), 300, 0, rng_with(%{3 => 2}))

      assert msg =~ "六路剑法交替展现"
      assert extra.plain_damage == 1
      assert extra.attacker_neili == 200
      assert extra.extra_attacks.count == 4
      # busy = 1 + random(4) = 1 + 3
      assert extra.extra_attacks.busy == 4
    end

    test "溅血门成立 → (damage-80)/2 创伤 + 二分文案，自耗叠加 50" do
      a = attacker(skills: liumai_skills(), action_flag: 1)

      assert {110, msg, [], extra} =
               LiumaiShenjian.hit_ob(a, victim(), 300, 0, rng_with(%{3 => 2}))

      assert msg =~ "六路剑法交替展现"
      assert msg =~ "血柱至$n身上溅出"
      assert extra.attacker_neili == 250
      refute Map.has_key?(extra, :plain_damage)
      assert extra.extra_attacks.count == 4
    end

    test "NPC：attack_time=lvl/25、busy 固定 1、不掷 random(3)、无文案" do
      a = attacker(skills: liumai_skills(), action_flag: 1, is_npc: true)

      assert {110, msg, [], extra} = LiumaiShenjian.hit_ob(a, victim(), 300, 0, max_rng())

      refute msg =~ "六路剑法"
      assert msg =~ "轻响"
      assert extra.extra_attacks == %{count: 8, busy: 1}
      assert extra.attacker_neili == 400 + 50
    end
  end

  describe "six-finger" do
    test "读 liumai-shenjian 等级（源码原样），busy 为 2 + random(attack_time)" do
      a = attacker(skills: liumai_skills(), action_flag: 1)

      assert {0, _msg, [], extra} =
               SixFinger.hit_ob(a, victim(dex: 100), 300, 0, rng_with(%{3 => 2}))

      assert extra.extra_attacks == %{count: 4, busy: 5}
      assert extra.attacker_neili == 200
    end
  end

  describe "rulai-zhang" do
    defp rulai_skills do
      %{"rulai-zhang" => 200, "buddhism" => 320}
    end

    test "攻击方 busy → 直接 0，且不消耗 random(2)" do
      a = attacker(skills: rulai_skills(), busy: 1, action_flag: 1)

      rng = fn _n -> raise "不应掷随机数" end
      assert RulaiZhang.hit_ob(a, victim(), 300, 0, rng) == {0, nil}
    end

    test "random(2)==0 / action_flag=0 / 对手 busy → 0" do
      a = attacker(skills: rulai_skills(), action_flag: 1)

      assert RulaiZhang.hit_ob(a, victim(), 300, 0, min_rng()) == {0, nil}

      assert RulaiZhang.hit_ob(attacker(skills: rulai_skills()), victim(), 300, 0, max_rng()) ==
               {0, nil}

      assert RulaiZhang.hit_ob(a, victim(busy: 1), 300, 0, max_rng()) == {0, nil}
    end

    test "过门 → 固定 4 段，con 门成立时追加 (damage-120)/2" do
      a = attacker(skills: rulai_skills(), action_flag: 1)

      assert {90, msg, [], extra} = RulaiZhang.hit_ob(a, victim(con: 20), 300, 0, max_rng())

      assert msg =~ "一掌变两掌"
      assert msg =~ "喀嚓喀嚓"
      assert extra.attacker_neili == 280
      assert extra.extra_attacks == %{count: 4, busy: 3}
    end

    test "con 门不成立 → return 1" do
      a = attacker(skills: rulai_skills(), action_flag: 1)

      assert {0, msg, [], extra} = RulaiZhang.hit_ob(a, victim(con: 100), 300, 0, max_rng())

      assert msg =~ "四势连环"
      assert extra.attacker_neili == 200
      assert extra.plain_damage == 1
    end
  end

  describe "liuyang-zhang / zhemei-shou" do
    defp xiayao_skills do
      %{
        "zhemei-shou" => 150,
        "liuyang-zhang" => 150,
        "beiming-shengong" => 300,
        "bahuang-gong" => 100,
        "lingbo-weibu" => 200
      }
    end

    defp xiayao_atk(module) do
      mapped = %{"force" => "beiming-shengong", "dodge" => "lingbo-weibu"}

      cond do
        module == LiuyangZhang ->
          attacker(skills: xiayao_skills(), family_name: "逍遥派", mapped: mapped)

        true ->
          attacker(skills: xiayao_skills(), family_name: "灵鹫宫", mapped: mapped)
      end
    end

    test "非逍遥/灵鹫弟子 → 0 且不消耗随机数" do
      a = attacker(skills: xiayao_skills(), family_name: "少林派")
      rng = fn _n -> raise "不应掷随机数" end

      assert LiuyangZhang.hit_ob(a, victim(), 300, 0, rng) == {0, nil}
      assert ZhemeiShou.hit_ob(a, victim(), 300, 0, rng) == {0, nil}
    end

    test "liuyang：random(zhemei)>100 → 2 段 + 临时 damage/attack 加成" do
      assert {0, msg, [], extra} =
               LiuyangZhang.hit_ob(xiayao_atk(LiuyangZhang), victim(), 300, 0, max_rng())

      assert msg =~ "炉火纯青"
      assert extra.attacker_neili == 60
      assert extra.extra_attacks == %{count: 2, damage: 40, attack: 40}
    end

    test "zhemei：random(liuyang)>100 → 2 段（判定源与 liuyang 不同）" do
      skills = Map.put(xiayao_skills(), "liuyang-zhang", 300)

      assert {0, msg, [], extra} =
               ZhemeiShou.hit_ob(
                 attacker(skills: skills, family_name: "逍遥派"),
                 victim(),
                 300,
                 0,
                 max_rng()
               )

      assert msg =~ "逍遥折梅手"
      assert extra.extra_attacks.count == 2
    end

    test "random(2)==0 → 不触发" do
      assert LiuyangZhang.hit_ob(xiayao_atk(LiuyangZhang), victim(), 300, 0, min_rng()) ==
               {0, nil}
    end

    test "is_attacking → 防递归，不触发" do
      a = xiayao_atk(LiuyangZhang) |> Map.put(:is_attacking, true)

      assert LiuyangZhang.hit_ob(a, victim(), 300, 0, max_rng()) == {0, nil}
    end

    test "内功/轻功未映射 → 临时加成均为 0" do
      a = xiayao_atk(LiuyangZhang) |> Map.put(:mapped, %{})

      assert {0, _msg, [], extra} = LiuyangZhang.hit_ob(a, victim(), 300, 0, max_rng())
      assert extra.extra_attacks == %{count: 2, damage: 0, attack: 0}
    end
  end

  describe "xuedao-dafa" do
    defp xuedao_atk(attrs \\ []) do
      attacker(
        [
          skills: %{"xuedao-dafa" => 500},
          qi: 100,
          eff_qi: 100,
          max_qi: 1000
        ] ++ attrs
      )
    end

    test "att/dam 两个 random 在 random(4) 门之前求值（门未过也消耗）" do
      parent = self()

      rng = fn n ->
        send(parent, {:roll, n})
        Map.get(%{4 => 1}, n, n)
      end

      assert {0, nil} = XuedaoDafa.hit_ob(xuedao_atk(), victim(), 300, 0, rng)
      assert_received {:roll, 450}
      assert_received {:roll, 450}
      assert_received {:roll, 4}
      refute_received {:roll, 2}
    end

    test "random(4)==1 且血损比例达标 → 一击 + 临时攻/伤加成" do
      # random(450) 取最大 = 449
      assert {0, msg, [], extra} =
               XuedaoDafa.hit_ob(xuedao_atk(), victim(), 300, 0, rng_with(%{4 => 2}))

      assert msg =~ "愈战愈勇"
      assert extra.extra_attacks == %{count: 1, attack: 449, damage: 449}
    end

    test "is_attacking → 防递归" do
      a = xuedao_atk(is_attacking: true)

      assert XuedaoDafa.hit_ob(a, victim(), 300, 0, rng_with(%{4 => 2})) == {0, nil}
    end

    test "血损比例不足 → 不触发" do
      a = xuedao_atk(qi: 1000, eff_qi: 1000)
      assert XuedaoDafa.hit_ob(a, victim(), 300, 0, rng_with(%{4 => 2})) == {0, nil}
    end
  end

  describe "yuenv-jian" do
    defp yuenv_skills do
      %{"yuenv-jian" => 200, "sword" => 150}
    end

    defp yuenv_atk(attrs \\ []) do
      attacker(
        [
          skills: yuenv_skills(),
          raw_skills: yuenv_skills(),
          mapped: %{"sword" => "yuenv-jian"},
          family_name: "峨嵋派",
          weapon_name: "青锋剑"
        ] ++ attrs
      )
    end

    test "基本剑法/身法门用原始等级（不叠 enable 加成）" do
      a = yuenv_atk(raw_skills: %{"yuenv-jian" => 200, "sword" => 10})
      v = victim(raw_skills: %{"dodge" => 200})

      assert YuenvJian.hit_ob(a, v, 300, 0, max_rng()) == {0, nil}
    end

    test "过门 → 峨嵋 count=lvl/10、busy、每轮令对手忙" do
      assert {0, msg, [], extra} =
               YuenvJian.hit_ob(
                 yuenv_atk(),
                 victim(raw_skills: %{"dodge" => 100}),
                 300,
                 0,
                 max_rng()
               )

      assert msg =~ "手中青锋剑轻盈灵动"
      assert extra.attacker_neili == 100
      # attack_time = 200/40 = 5；busy = 1 + random(5/2=2) = 2
      assert extra.extra_attacks == %{
               count: 5,
               attack: 20,
               damage: 20,
               busy: 2,
               victim_busy: true
             }
    end

    test "非峨嵋 → count=0（LPC 只在峨嵋派赋值）" do
      a = yuenv_atk(family_name: "武当派")

      assert {0, _msg, [], extra} =
               YuenvJian.hit_ob(a, victim(raw_skills: %{"dodge" => 100}), 300, 0, max_rng())

      assert extra.extra_attacks.attack == 0
      assert extra.extra_attacks.damage == 0
    end

    test "映射剑法不是 yuenv-jian / is_attacking → 0" do
      a = yuenv_atk(mapped: %{})
      assert YuenvJian.hit_ob(a, victim(), 300, 0, max_rng()) == {0, nil}

      a = yuenv_atk(is_attacking: true)
      assert YuenvJian.hit_ob(a, victim(), 300, 0, max_rng()) == {0, nil}
    end
  end

  describe "引擎通道" do
    test "attack_round 把 hit_ob 的 extra_attacks 归一到 Round" do
      fighter =
        Fighter.new()
        |> Map.merge(%{
          attack_skill: "unarmed",
          mapped: %{"unarmed" => "liumai-shenjian"},
          skills: liumai_skills(),
          applies: %{unarmed_damage: 2000},
          neili: 1000,
          action_flag: 1,
          is_npc: true,
          str: 20
        })

      victim = Fighter.new() |> Map.merge(%{dex: 20})

      round = Engine.attack_round(fighter, victim, rng: max_rng())

      assert [%{count: 8, busy: 1, neili: 0, attack: 0, damage: 0, victim_busy: false}] =
               round.extra_attacks
    end

    test "count<=0 的 extra_attacks 被丢弃" do
      fighter =
        Fighter.new()
        |> Map.merge(%{
          attack_skill: "unarmed",
          mapped: %{"unarmed" => "liumai-shenjian"},
          skills: liumai_skills(),
          neili: 1000,
          action_flag: 0,
          is_npc: true
        })

      round = Engine.attack_round(fighter, Fighter.new(), rng: max_rng())
      assert round.extra_attacks == []
    end

    test "combat/attacker-cost 的 busy 回写攻击方" do
      character = %{
        id: "test:attacker",
        name: "攻击者",
        room_id: "test:room",
        inventory: [],
        meta: %PlayerMeta{
          vitals: %{Vitals.new() | neili: 300},
          stats: %Stats{},
          combat: Combat.new()
        }
      }

      conn = build_conn(character)

      conn =
        CombatEvent.attacker_cost(conn, %{
          topic: "combat/attacker-cost",
          data: %{neili: 100, busy: 3}
        })

      updated = conn.private.update_character || conn.character
      assert updated.meta.vitals.neili == 200
      assert updated.meta.combat.busy == 3
    end
  end
end
