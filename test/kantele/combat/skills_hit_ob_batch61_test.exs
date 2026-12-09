defmodule Kantele.Combat.SkillsHitObBatch61Test do
  @moduledoc """
  `hit_ob/5` 迁移批 61：最后 4 个**活跃** LPC `hit_ob`。

  同时修正统计口径：LPC `kungfu/skill/*.c` 里含 `hit_ob` 字样的有 79 个文件，
  但 `jiechen-dao` / `qufannao-zhi` 的 `hit_ob` 整段在 `/* … */` 注释块内，
  是死代码；活跃实现只有 77 个。本批后 EX 77/77 全覆盖。

  新增引擎通道：`attacker_busy` / `attacker_wound` / `attacker_heal` /
  `attacker_craze` / `attacker_msg`；`Fighter.prepared` / `:handing` /
  `:secondary_weapon_name` / `:temp` / `:alignment`。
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
    DaojianGuizhen,
    JinsheJian,
    JiashaFumogong,
    QishangQuan
  }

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
      mapped: %{},
      neili: 1000,
      max_neili: 1000,
      qi: 1000,
      eff_qi: 1000,
      max_qi: 1000,
      busy: 0,
      alignment: nil,
      prepared: %{},
      temp: %{},
      handing: nil
    }
    |> Map.merge(Map.new(attrs))
  end

  defp victim(attrs \\ []) do
    %{skills: %{}, raw_skills: %{}, int: 20, dex: 20, con: 20, str: 20, name: "对手"}
    |> Map.merge(Map.new(attrs))
  end

  describe "daojian-guizhen" do
    defp flag_atk(attrs \\ []) do
      attacker(
        [
          skills: %{"daojian-guizhen" => 250},
          temp: %{"daojian-guizhen/max_pfm" => 1}
        ] ++ attrs
      )
    end

    test "damage<150 → 0" do
      assert DaojianGuizhen.hit_ob(flag_atk(), victim(), 149, 0, max_rng()) == {0, nil}
    end

    test "damage/4 < 对手 int → 0" do
      assert DaojianGuizhen.hit_ob(flag_atk(), victim(int: 100), 300, 0, max_rng()) == {0, nil}
    end

    test "max_pfm 标记缺失 → 0（LPC 无 return）" do
      a = flag_atk(temp: %{})
      assert DaojianGuizhen.hit_ob(a, victim(), 300, 0, max_rng()) == {0, nil}
    end

    test "标记在且过门 → (damage-80)/2 创伤 + 二分文案" do
      assert {110, msg, [], %{}} =
               DaojianGuizhen.hit_ob(flag_atk(), victim(), 300, 0, rng_with(%{2 => 2}))

      assert msg =~ "一股鲜血至$n胸前射出"

      assert {110, msg, [], %{}} =
               DaojianGuizhen.hit_ob(flag_atk(), victim(), 300, 0, rng_with(%{2 => 1}))

      assert msg =~ "一柱鲜血至$n胸前射出"
    end
  end

  describe "jiasha-fumogong" do
    defp fumo_atk(attrs \\ []) do
      attacker(
        [
          skills: %{"jiasha-fumogong" => 200},
          neili: 500,
          mapped: %{"force" => "yijinjing"},
          prepared: %{"unarmed" => "jiasha-fumogong"}
        ] ++ attrs
      )
    end

    test "七道门各自拒绝" do
      assert JiashaFumogong.hit_ob(fumo_atk(), victim(), 149, 0, max_rng()) == {0, nil}

      assert JiashaFumogong.hit_ob(
               fumo_atk(skills: %{"jiasha-fumogong" => 179}),
               victim(),
               300,
               0,
               max_rng()
             ) == {0, nil}

      assert JiashaFumogong.hit_ob(fumo_atk(neili: 299), victim(), 300, 0, max_rng()) == {0, nil}

      assert JiashaFumogong.hit_ob(fumo_atk(weapon_name: "刀"), victim(), 300, 0, max_rng()) ==
               {0, nil}

      assert JiashaFumogong.hit_ob(
               fumo_atk(secondary_weapon_name: "匕首"),
               victim(),
               300,
               0,
               max_rng()
             ) == {0, nil}

      assert JiashaFumogong.hit_ob(fumo_atk(mapped: %{}), victim(), 300, 0, max_rng()) == {0, nil}

      assert JiashaFumogong.hit_ob(fumo_atk(prepared: %{}), victim(), 300, 0, max_rng()) ==
               {0, nil}
    end

    test "过门 → (damage-100)/4 创伤、自耗 30、浑厚内力文案" do
      assert {50, msg, [], %{attacker_neili: 30}} =
               JiashaFumogong.hit_ob(fumo_atk(), victim(), 300, 0, max_rng())

      assert msg =~ "浑厚无比的的内力"
      assert msg =~ "一声闷哼"
    end
  end

  describe "jinshe-jian" do
    defp jinshe_atk(attrs \\ []) do
      attacker(
        [
          skills: %{"jinshe-jian" => 200, "jinshe-zhui" => 150},
          neili: 500,
          mapped: %{"sword" => "jinshe-jian"},
          weapon_name: "金蛇剑",
          weapon_skill_type: "sword",
          handing: %{name: "金蛇锥", skill_type: "throwing"}
        ] ++ attrs
      )
    end

    test "活跃版本要求手持 throwing 且 jinshe-zhui>=100" do
      assert JinsheJian.hit_ob(jinshe_atk(handing: nil), victim(), 300, 0, max_rng()) == {0, nil}

      assert JinsheJian.hit_ob(
               jinshe_atk(handing: %{skill_type: "sword"}),
               victim(),
               300,
               0,
               max_rng()
             ) == {0, nil}

      assert JinsheJian.hit_ob(
               jinshe_atk(skills: %{"jinshe-zhui" => 99}),
               victim(),
               300,
               0,
               max_rng()
             ) == {0, nil}

      assert JinsheJian.hit_ob(jinshe_atk(neili: 299), victim(), 300, 0, max_rng()) == {0, nil}
      assert JinsheJian.hit_ob(jinshe_atk(mapped: %{}), victim(), 300, 0, max_rng()) == {0, nil}

      assert JinsheJian.hit_ob(
               jinshe_atk(weapon_skill_type: "blade"),
               victim(),
               300,
               0,
               max_rng()
             ) == {0, nil}
    end

    test "random(10)==1 → 自忙 1 + 对手忙 1+random(lvl2/50)" do
      assert {0, msg, affects, %{attacker_neili: 50, attacker_busy: 1}} =
               JinsheJian.hit_ob(jinshe_atk(), victim(), 300, 0, rng_with(%{10 => 2}))

      assert msg =~ "犹如灵蛇般地舞动着"
      assert affects == [{"busy", %{"rounds" => 3}}]
    end

    test "random(6)==1 → (lvl2-80)/2 创伤 + 含对手名字的文案" do
      assert {35, msg, [], %{attacker_neili: 50}} =
               JinsheJian.hit_ob(jinshe_atk(), victim(name: "张无忌"), 300, 0, rng_with(%{6 => 2}))

      assert msg == "只见张无忌脸色一变，皱了一下眉头！\n"
    end

    test "两掷皆不中 → 只自耗 50" do
      assert JinsheJian.hit_ob(jinshe_atk(), victim(), 300, 0, rng_with(%{6 => 1})) ==
               {0, nil, [], %{attacker_neili: 50}}
    end
  end

  describe "qishang-quan" do
    defp qishang_atk(attrs \\ []) do
      attacker(
        [
          skills: %{"qishang-quan" => 400},
          max_neili: 4000,
          alignment: "光明磊落"
        ] ++ attrs
      )
    end

    test "damage<150 → 0" do
      assert QishangQuan.hit_ob(qishang_atk(), victim(), 149, 0, max_rng()) == {0, nil}
    end

    test "random(3)!=1 → 0" do
      assert QishangQuan.hit_ob(qishang_atk(), victim(), 300, 0, min_rng()) == {0, nil}
    end

    test "反噬分支 → 自伤 lvl*8000/max_neili + 怒气 + 私有文案" do
      assert {0, nil, [], extra} =
               QishangQuan.hit_ob(qishang_atk(), victim(), 300, 0, rng_with(%{3 => 2}))

      assert extra.attacker_wound == 800
      assert extra.attacker_craze == 800
      assert extra.attacker_msg == "七伤拳的反噬愈来愈强！\n"
    end

    test "无怒气人格 → improve_craze 不发生" do
      assert {0, nil, [], extra} =
               QishangQuan.hit_ob(
                 qishang_atk(alignment: nil),
                 victim(),
                 300,
                 0,
                 rng_with(%{3 => 2})
               )

      assert extra.attacker_wound == 800
      assert extra.attacker_craze == 0
    end

    test "九阳/佛法/高内力门 → 自愈 random(lvl/3)" do
      assert {0, nil, [], %{attacker_heal: 132}} =
               QishangQuan.hit_ob(
                 qishang_atk(max_neili: 8000),
                 victim(),
                 300,
                 0,
                 rng_with(%{3 => 2})
               )

      assert {0, nil, [], %{attacker_heal: 132}} =
               QishangQuan.hit_ob(
                 qishang_atk(skills: %{"qishang-quan" => 400, "jiuyang-shengong" => 1}),
                 victim(),
                 300,
                 0,
                 rng_with(%{3 => 2})
               )
    end
  end

  describe "引擎通道" do
    test "attack_round 汇总 attacker_busy/wound/heal/craze/msg" do
      fighter =
        Fighter.new()
        |> Map.merge(%{
          attack_skill: "unarmed",
          mapped: %{"unarmed" => "qishang-quan"},
          skills: %{"qishang-quan" => 400},
          applies: %{unarmed_damage: 2000},
          max_neili: 4000,
          alignment: "光明磊落"
        })

      round = Engine.attack_round(fighter, Fighter.new(), rng: rng_with(%{3 => 2}))

      assert round.attacker_wound == 800
      assert round.attacker_craze == 800
      assert round.attacker_msg == "七伤拳的反噬愈来愈强！\n"
    end

    test "attacker-cost：自伤/自愈/怒气落地（怒气按人格上限钳制）" do
      character = %{
        id: "test:attacker",
        name: "攻击者",
        room_id: "test:room",
        inventory: [],
        meta: %PlayerMeta{
          vitals: %{Vitals.new() | qi: 500, max_qi: 600, neili: 300},
          stats: %Stats{},
          character: "光明磊落",
          damage: %{craze: 4900},
          combat: Combat.new()
        }
      }

      conn = build_conn(character)

      conn =
        CombatEvent.attacker_cost(conn, %{
          topic: "combat/attacker-cost",
          data: %{neili: 100, wound: 50, heal: 10, craze: 500}
        })

      updated = conn.private.update_character || conn.character
      assert updated.meta.vitals.qi == 510
      assert updated.meta.vitals.max_qi == 550
      assert updated.meta.vitals.neili == 200
      assert updated.meta.damage.craze == 5000
    end

    test "perform-feedback 的 temp_updates 写攻击方 meta.temp（daojian max_pfm）" do
      character = %{
        id: "test:attacker",
        name: "攻击者",
        room_id: "test:room",
        inventory: [],
        meta: %PlayerMeta{
          vitals: Vitals.new(),
          stats: %Stats{},
          combat: Combat.new()
        }
      }

      conn = build_conn(character)

      conn =
        CombatEvent.perform_feedback(conn, %{
          topic: "combat/perform-feedback",
          data: %{neili_cost: 300, busy: 2, temp_updates: %{"daojian-guizhen/max_pfm" => 1}}
        })

      updated = conn.private.update_character || conn.character
      assert updated.meta.temp["daojian-guizhen/max_pfm"] == 1
      assert updated.meta.combat.busy == 2
    end
  end
end
