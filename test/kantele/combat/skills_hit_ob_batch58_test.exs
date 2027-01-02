defmodule Kantele.Combat.SkillsHitObBatch58Test do
  @moduledoc """
  `hit_ob/5` 迁移批 58：kunlun-jian / yuxiao-jian / wudu-shenzhang / shenlong-baiwei。
  
  本批同时补了三处引擎能力：
  
  - `Fighter.gender`（LPC `query("gender")`）与 `Fighter.is_npc`（`userp(me)` 取反）；
  - `Round.victim_jing_wound` + `extra[:victim_jing_wound]`，对应
    `victim->receive_wound("jing", n)`（削 max_jing，区别于蛇毒的当前 jing 削减）；
  - `CombatEvent.apply_hit/4` 把 `jing_wound` 落到 `Vitals.wound(:jing, n)`。
  """

  use ExUnit.Case, async: true

  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Skills.KunlunJian
  alias Kantele.Combat.Skills.ShenlongBaiwei
  alias Kantele.Combat.Skills.WuduShenzhang
  alias Kantele.Combat.Skills.YuxiaoJian

  defp min_rng, do: fn _n -> 1 end
  defp max_rng, do: fn n -> n end
  # random(2) 取 0（继续），其余取最大值
  defp pass_two_rng, do: fn n -> if n == 2, do: 1, else: n end
  # random(2) 取 1（早退）
  defp fail_two_rng, do: fn n -> if n == 2, do: 2, else: n end

  defp atk(skills, attrs) do
    %{skills: skills, str: 20, dex: 20, con: 20, int: 20, neili: 0, mapped: %{}, gender: "男性"}
    |> Map.merge(Map.new(attrs))
  end

  defp vic(skills \\ %{}, attrs \\ []) do
    %{skills: skills, str: 20, dex: 20, con: 20, int: 20, gender: "男性"}
    |> Map.merge(Map.new(attrs))
  end

  describe "kunlun-jian" do
    defp kl_atk(overrides \\ %{}) do
      atk(Map.merge(%{"kunlun-jian" => 160}, overrides),
        neili: 500,
        weapon_name: "长剑",
        mapped: %{"sword" => "kunlun-jian"}
      )
    end

    test "五道门任一成立 → 不触发" do
      v = vic(%{"parry" => 0})

      assert KunlunJian.hit_ob(kl_atk(), v, 119, 0, pass_two_rng()) == {0, nil}

      assert KunlunJian.hit_ob(kl_atk(%{"kunlun-jian" => 159}), v, 120, 0, pass_two_rng()) ==
               {0, nil}

      assert KunlunJian.hit_ob(kl_atk(), v, 120, 0, fail_two_rng()) == {0, nil}
      assert KunlunJian.hit_ob(%{kl_atk() | neili: 499}, v, 120, 0, pass_two_rng()) == {0, nil}

      assert KunlunJian.hit_ob(
               put_in(kl_atk().mapped["sword"], "other"),
               v,
               120,
               0,
               pass_two_rng()
             ) == {0, nil}
    end

    test "lvl/2 + random(lvl) 未超过对手 parry → 不触发" do
      assert KunlunJian.hit_ob(kl_atk(), vic(%{"parry" => 999}), 200, 0, pass_two_rng()) ==
               {0, nil}
    end

    test "弹琴技法 < 200：自耗 80 + damage/2 气血创伤" do
      assert {100, msg, [], %{attacker_neili: 80}} =
               KunlunJian.hit_ob(kl_atk(), vic(%{"parry" => 0}), 200, 0, pass_two_rng())

      assert msg =~ "威不可挡"
      assert msg =~ "长剑"
    end

    test "弹琴技法 >= 200：自耗 60 + damage/2 + random(弹琴/2) 精神创伤" do
      a = kl_atk(%{"tanqin-jifa" => 200})

      # 100 + random(100)=99 → 199
      assert {0, msg, [], %{attacker_neili: 60, victim_jing_wound: 199}} =
               KunlunJian.hit_ob(a, vic(%{"parry" => 0}), 200, 0, pass_two_rng())

      assert msg =~ "渺渺琴音"
    end
  end

  describe "yuxiao-jian" do
    defp yx_atk(overrides \\ %{}) do
      atk(Map.merge(%{"yuxiao-jian" => 160}, overrides),
        neili: 500,
        weapon_name: "玉箫",
        mapped: %{"sword" => "yuxiao-jian"}
      )
    end

    test "五道门任一成立 → 不触发" do
      v = vic(%{}, con: 20)

      assert YuxiaoJian.hit_ob(yx_atk(), v, 119, 0, pass_two_rng()) == {0, nil}

      assert YuxiaoJian.hit_ob(yx_atk(%{"yuxiao-jian" => 159}), v, 120, 0, pass_two_rng()) ==
               {0, nil}

      assert YuxiaoJian.hit_ob(yx_atk(), v, 120, 0, fail_two_rng()) == {0, nil}
      assert YuxiaoJian.hit_ob(%{yx_atk() | neili: 499}, v, 120, 0, pass_two_rng()) == {0, nil}

      assert YuxiaoJian.hit_ob(
               put_in(yx_atk().mapped["sword"], "other"),
               v,
               120,
               0,
               pass_two_rng()
             ) == {0, nil}
    end

    test "damage/6 <= 对手 con → 不触发" do
      assert YuxiaoJian.hit_ob(yx_atk(), vic(%{}, con: 34), 200, 0, pass_two_rng()) == {0, nil}
    end

    test "过门：自耗 60 + damage*2/3 + random(吹箫/2) 精神创伤" do
      a = yx_atk(%{"chuixiao-jifa" => 100})

      # div(400,3)=133 + random(50)=49 → 182
      assert {0, msg, [], %{attacker_neili: 60, victim_jing_wound: 182}} =
               YuxiaoJian.hit_ob(a, vic(%{}, con: 20), 200, 0, pass_two_rng())

      assert msg =~ "箫音"
      assert msg =~ "玉箫"
    end
  end

  describe "wudu-shenzhang" do
    test "neili<200 或本技能<120 → 不触发" do
      assert WuduShenzhang.hit_ob(
               atk(%{"wudu-shenzhang" => 120}, neili: 199),
               vic(),
               200,
               0,
               max_rng()
             ) ==
               {0, nil}

      assert WuduShenzhang.hit_ob(
               atk(%{"wudu-shenzhang" => 119}, neili: 200),
               vic(),
               200,
               0,
               max_rng()
             ) ==
               {0, nil}
    end

    test "对手为女性 → LPC return 1（plain_damage: 1），不消耗 random(2)" do
      a = atk(%{"wudu-shenzhang" => 120}, neili: 200)

      assert WuduShenzhang.hit_ob(a, vic(%{}, gender: "女性"), 200, 0, max_rng()) ==
               {0, nil, [], %{plain_damage: 1}}
    end

    test "对手非女性且 random(2) 命中 → 整份 damage + 自耗 30" do
      a = atk(%{"wudu-shenzhang" => 120}, neili: 200)

      assert {200, msg, [], %{attacker_neili: 30}} =
               WuduShenzhang.hit_ob(a, vic(%{}, gender: "男性"), 200, 0, max_rng())

      assert msg =~ "负心汉"
    end

    test "性别未设定（nil）按非女性处理" do
      a = atk(%{"wudu-shenzhang" => 120}, neili: 200)

      assert {200, _msg, [], %{attacker_neili: 30}} =
               WuduShenzhang.hit_ob(a, vic(%{}, gender: nil), 200, 0, max_rng())
    end

    test "random(2) 未命中 → plain_damage: 1" do
      a = atk(%{"wudu-shenzhang" => 120}, neili: 200)

      assert WuduShenzhang.hit_ob(a, vic(%{}, gender: "男性"), 200, 0, min_rng()) ==
               {0, nil, [], %{plain_damage: 1}}
    end
  end

  describe "shenlong-baiwei" do
    test "玩家（is_npc=false）不触发，即使 damage 足够" do
      assert ShenlongBaiwei.hit_ob(
               atk(%{"shenlong-baiwei" => 200}, is_npc: false),
               vic(),
               300,
               0,
               max_rng()
             ) ==
               {0, nil}
    end

    test "NPC 且 damage<150 → 不触发" do
      assert ShenlongBaiwei.hit_ob(
               atk(%{"shenlong-baiwei" => 200}, is_npc: true),
               vic(),
               149,
               0,
               max_rng()
             ) ==
               {0, nil}
    end

    test "NPC 且 damage>=150 → (damage-80)/2 创伤 + 二分文案" do
      a = atk(%{"shenlong-baiwei" => 200}, is_npc: true)

      assert {60, msg} = ShenlongBaiwei.hit_ob(a, vic(), 200, 0, min_rng())
      assert msg =~ "肋骨断折"

      assert {60, msg2} = ShenlongBaiwei.hit_ob(a, vic(), 200, 0, max_rng())
      assert msg2 =~ "鲜血狂喷"
    end
  end

  describe "引擎接线：victim_jing_wound" do
    test "kunlun-jian 的 jing 创伤进入 Round.victim_jing_wound" do
      a = %Fighter{
        id: "a",
        name: "攻",
        pid: self(),
        str: 300,
        dex: 20,
        con: 20,
        int: 20,
        combat_exp: 0,
        skills: %{"sword" => 200, "kunlun-jian" => 200, "tanqin-jifa" => 200},
        mapped: %{"sword" => "kunlun-jian"},
        applies: %{damage: 200, armor: 0},
        neili: 500,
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
        applies: %{armor: 0}
      }

      round = Engine.attack_round(a, v, rng: pass_two_rng())

      assert round.outcome == :hit
      assert round.victim_jing_wound > 0
      assert Enum.any?(round.segments, &String.contains?(&1, "渺渺琴音"))
    end
  end
end
