defmodule Kantele.Combat.SkillsHitObBatch57Test do
  @moduledoc """
  `hit_ob/5` 迁移批 57：huoyan-dao / huashan-jian / sun-finger / sanwu-shou。

  四个实现都只用现有引擎契约（`{创伤, 文案, affects, extra}`），不需要新增
  快照字段或结算通道：

  - `huoyan-dao`：con 对抗 + `shen < -lvl^3` 追加 random(lvl)；
  - `huashan-jian`：九道门 + 三处 mapped + 整数返回 → `plain_damage`；
  - `sun-finger`：先抽穴位名（消耗随机数）→ busy 门 → 封招/削内力；
  - `sanwu-shou`：`shen > 0` + random(2)，落空时 LPC `return 1` → `plain_damage: 1`。
  """

  use ExUnit.Case, async: true

  alias Kantele.Combat.Skills.HuashanJian
  alias Kantele.Combat.Skills.HuoyanDao
  alias Kantele.Combat.Skills.SanwuShou
  alias Kantele.Combat.Skills.SunFinger

  defp min_rng, do: fn _n -> 1 end
  defp max_rng, do: fn n -> n end

  defp atk(skills, attrs \\ []) do
    %{skills: skills, str: 20, dex: 20, con: 20, int: 20}
    |> Map.merge(Map.new(attrs))
  end

  defp vic(skills \\ %{}, attrs \\ []) do
    %{skills: skills, str: 20, dex: 20, con: 20, int: 20}
    |> Map.merge(Map.new(attrs))
  end

  describe "huoyan-dao" do
    test "damage<150 或本技能<150 → 不触发" do
      a = atk(%{"huoyan-dao" => 150})

      assert HuoyanDao.hit_ob(a, vic(), 149, 0, max_rng()) == {0, nil}
      assert HuoyanDao.hit_ob(atk(%{"huoyan-dao" => 149}), vic(), 150, 0, max_rng()) == {0, nil}
    end

    test "lvl + damage/10 未超过 对手 force/2 + con → 不触发" do
      # 150 + 15 = 165 <= 400/2 + 20 = 220
      assert HuoyanDao.hit_ob(
               atk(%{"huoyan-dao" => 150}),
               vic(%{"force" => 400}, con: 20),
               150,
               0,
               max_rng()
             ) == {0, nil}
    end

    test "过门后追加 (damage-80)/3 创伤，二分文案" do
      a = atk(%{"huoyan-dao" => 150})
      v = vic(%{"force" => 0}, con: 20)

      assert {23, msg} = HuoyanDao.hit_ob(a, v, 150, 0, min_rng())
      assert msg =~ "肋骨断折"

      assert {23, msg2} = HuoyanDao.hit_ob(a, v, 150, 0, max_rng())
      assert msg2 =~ "鲜血狂喷"
    end

    test "shen < -lvl^3 时伤害再叠 random(lvl)" do
      # lvl=150 → 阈值 -3_375_000
      a = atk(%{"huoyan-dao" => 150}, shen: -3_375_001)
      v = vic(%{"force" => 0}, con: 20)

      # damage 150 + random(150)=149 → 299；(299-80)/3 = 73
      assert {73, _msg} = HuoyanDao.hit_ob(a, v, 150, 0, max_rng())
    end

    test "shen 未越过阈值时不叠加" do
      a = atk(%{"huoyan-dao" => 150}, shen: -3_375_000)
      v = vic(%{"force" => 0}, con: 20)

      assert {23, _msg} = HuoyanDao.hit_ob(a, v, 150, 0, max_rng())
    end
  end

  describe "huashan-jian" do
    defp hs_atk(overrides \\ %{}) do
      base = %{
        "huashan-jian" => 300,
        "kuangfeng-jian" => 300,
        "zixia-shengong" => 300
      }

      atk(Map.merge(base, overrides),
        neili: 500,
        weapon_name: "长剑",
        mapped: %{
          "sword" => "huashan-jian",
          "parry" => "kuangfeng-jian",
          "force" => "zixia-shengong"
        }
      )
    end

    # random(2) 取 1（LPC 真值）→ 早退
    defp hit_two_rng, do: fn n -> if n == 2, do: 2, else: n end
    # random(2) 取 0 → 继续；其余取最大值
    defp miss_two_rng, do: fn n -> if n == 2, do: 1, else: n end

    test "九道门任一成立 → damage/4 作为 plain_damage，不追加创伤" do
      v = vic(%{"force" => 0})

      assert {0, nil, [], %{plain_damage: 25}} =
               HuashanJian.hit_ob(hs_atk(), v, 100, 0, hit_two_rng())

      assert {0, nil, [], %{plain_damage: 25}} =
               HuashanJian.hit_ob(hs_atk(%{"huashan-jian" => 299}), v, 100, 0, miss_two_rng())

      assert {0, nil, [], %{plain_damage: 25}} =
               HuashanJian.hit_ob(
                 hs_atk(%{"kuangfeng-jian" => 299}),
                 v,
                 100,
                 0,
                 miss_two_rng()
               )

      assert {0, nil, [], %{plain_damage: 25}} =
               HuashanJian.hit_ob(
                 hs_atk(%{"zixia-shengong" => 299}),
                 v,
                 100,
                 0,
                 miss_two_rng()
               )

      assert {0, nil, [], %{plain_damage: 24}} =
               HuashanJian.hit_ob(hs_atk(), v, 99, 0, miss_two_rng())

      assert {0, nil, [], %{plain_damage: 25}} =
               HuashanJian.hit_ob(%{hs_atk() | neili: 499}, v, 100, 0, miss_two_rng())

      for key <- ["sword", "parry", "force"] do
        a = put_in(hs_atk().mapped[key], "other-skill")

        assert {0, nil, [], %{plain_damage: 25}} =
                 HuashanJian.hit_ob(a, v, 100, 0, miss_two_rng())
      end
    end

    test "过门且三路 random 之和 > 对手 force → 自耗 60 内力 + damage*4/5 创伤" do
      v = vic(%{"force" => 100})

      assert {160, msg, [], %{attacker_neili: 60}} =
               HuashanJian.hit_ob(hs_atk(), v, 200, 0, miss_two_rng())

      assert msg =~ "紫色剑气"
      assert msg =~ "长剑"
    end

    test "三路 random 之和不足 → 无创伤也不扣内力" do
      v = vic(%{"force" => 999})

      assert HuashanJian.hit_ob(hs_atk(), v, 200, 0, miss_two_rng()) == {0, nil}
    end
  end

  describe "sun-finger" do
    test "先抽穴位名，即使随后被门拒绝也消耗随机数" do
      parent = self()

      rng = fn n ->
        send(parent, {:rng, n})
        n
      end

      assert SunFinger.hit_ob(atk(%{"sun-finger" => 100}), vic(), 149, 0, rng) == {0, nil}
      assert_received {:rng, 18}
    end

    test "对手 busy / damage<150 / neili 不足 → 不触发" do
      a = atk(%{"sun-finger" => 101}, neili: 301)

      assert SunFinger.hit_ob(a, vic(%{}, busy: 1), 200, 0, min_rng()) == {0, nil}
      assert SunFinger.hit_ob(a, vic(), 149, 0, min_rng()) == {0, nil}
      assert SunFinger.hit_ob(%{a | neili: 300}, vic(), 200, 0, min_rng()) == {0, nil}

      assert SunFinger.hit_ob(atk(%{"sun-finger" => 100}, neili: 301), vic(), 200, 0, min_rng()) ==
               {0, nil}
    end

    test "过门：封招 2 轮 + 自耗 50 + (damage-100)/3 创伤，内力不足则清零" do
      a = atk(%{"sun-finger" => 101}, neili: 301)

      assert {33, msg, [{"busy", %{"rounds" => 2}}], %{attacker_neili: 50, victim_neili: 100}} =
               SunFinger.hit_ob(a, vic(%{}, neili: 100), 200, 0, min_rng())

      assert msg =~ "劳宫穴"
      assert msg =~ "真气不由得一滞"
    end

    test "对手内力充足时只按 damage/4 削减" do
      a = atk(%{"sun-finger" => 101}, neili: 301)

      assert {33, _msg, _affects, %{victim_neili: 50}} =
               SunFinger.hit_ob(a, vic(%{}, neili: 1000), 200, 0, min_rng())
    end
  end

  describe "sanwu-shou" do
    test "neili<200 或本技能<120 → 不触发" do
      assert SanwuShou.hit_ob(
               atk(%{"sanwu-shou" => 120}, neili: 199),
               vic(%{}, shen: 10),
               200,
               0,
               max_rng()
             ) ==
               {0, nil}

      assert SanwuShou.hit_ob(
               atk(%{"sanwu-shou" => 119}, neili: 200),
               vic(%{}, shen: 10),
               200,
               0,
               max_rng()
             ) ==
               {0, nil}
    end

    test "对手 shen <= 0 → LPC return 1（plain_damage: 1）" do
      a = atk(%{"sanwu-shou" => 120}, neili: 200)

      assert SanwuShou.hit_ob(a, vic(%{}, shen: 0), 200, 0, max_rng()) ==
               {0, nil, [], %{plain_damage: 1}}

      assert SanwuShou.hit_ob(a, vic(%{}, shen: -5), 200, 0, max_rng()) ==
               {0, nil, [], %{plain_damage: 1}}
    end

    test "对手 shen>0 且 random(2) 命中 → 整份 damage 创伤 + 自耗 30" do
      a = atk(%{"sanwu-shou" => 120}, neili: 200, weapon_name: "长鞭")

      assert {200, msg, [], %{attacker_neili: 30}} =
               SanwuShou.hit_ob(a, vic(%{}, shen: 10), 200, 0, max_rng())

      assert msg =~ "长鞭"
      assert msg =~ "抽尽天下的伪君子"
    end

    test "random(2) 未命中 → 仍走 plain_damage: 1" do
      a = atk(%{"sanwu-shou" => 120}, neili: 200, weapon_name: "长鞭")

      assert SanwuShou.hit_ob(a, vic(%{}, shen: 10), 200, 0, min_rng()) ==
               {0, nil, [], %{plain_damage: 1}}
    end
  end
end
