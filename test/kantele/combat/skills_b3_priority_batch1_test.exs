defmodule Kantele.Combat.SkillsB3PriorityBatch1Test do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.PracticeCommand
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Skills
  alias Kantele.Combat.Skills.{BaguaXinfa, HuzhuaShou, Tiyunzong, WudangXinfa}

  defmodule DodgeHookSkill do
    use Kantele.Combat.Skill

    alias Kantele.Character.Stats

    @impl true
    def id(), do: "b3-dodge-hook-test"

    @impl true
    def valid_enable(_usage), do: true

    @impl true
    def query_action(_level, _rng \\ &:rand.uniform/1) do
      %{
        "action" => "$N试探一击",
        "force" => 0,
        "attack" => 0,
        "parry" => 0,
        "dodge" => 0,
        "damage" => 0,
        "lvl" => 0,
        "damage_type" => "瘀伤",
        "skill_name" => "试探"
      }
    end

    @impl true
    def query_effect_dodge(stats) do
      if Stats.skill(stats, "b3-dodge-hook-test") >= 50, do: 80, else: 0
    end

    @impl true
    def query_dodge_msg(_limb), do: "B3 hook dodge\n"
  end

  defmodule PracticeGateSkill do
    use Kantele.Combat.Skill

    @impl true
    def id(), do: "b3-practice-gate-test"

    @impl true
    def valid_enable(_usage), do: true

    @impl true
    def practice_cost(), do: %{qi: 1, neili: 1}

    @impl true
    def query_action(_level, _rng \\ &:rand.uniform/1) do
      %{
        "action" => "$N练习",
        "force" => 0,
        "attack" => 0,
        "parry" => 0,
        "dodge" => 0,
        "damage" => 0,
        "lvl" => 0,
        "damage_type" => "瘀伤",
        "skill_name" => "练习"
      }
    end

    @impl true
    def practice_check(_character), do: {:error, "B3 practice_check gate\n"}
  end

  defp seq_rng(values) do
    {:ok, agent} = Agent.start_link(fn -> values end)

    fn n ->
      Agent.get_and_update(agent, fn
        [v | rest] -> {min(v, n), rest}
        [] -> {n, []}
      end)
    end
  end

  defp player() do
    vitals = %Vitals{
      jing: 2000,
      jingli: 2000,
      neili: 9000,
      max_neili: 10000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      combat_exp: 0,
      score: 0,
      weiwang: 0
    }

    %Kalevala.Character{
      id: "b3-player",
      name: "测试者",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new()
      }
    }
  end

  setup do
    Skills.register("b3-dodge-hook-test", DodgeHookSkill)
    Skills.register("b3-practice-gate-test", PracticeGateSkill)

    on_exit(fn ->
      Skills.unregister("b3-dodge-hook-test")
      Skills.unregister("b3-practice-gate-test")
    end)

    :ok
  end

  describe "B3 批次 1：FORCE 心法继承门" do
    test "wudang-xinfa 与 bagua-xinfa 要求基本内功 >= 10" do
      low = %{skills: %{"force" => 9}}
      ok = %{skills: %{"force" => 10}}
      message = {:error, "你的基本内功火候不够，不能学习特殊内功。\n"}

      assert WudangXinfa.valid_learn(low, nil) == message
      assert WudangXinfa.valid_learn(ok, nil) == :ok
      assert BaguaXinfa.valid_learn(low, nil) == message
      assert BaguaXinfa.valid_learn(ok, nil) == :ok
    end
  end

  describe "B3 批次 1：梯云纵 practice_check / dodge 钩子" do
    test "practice_check 保留 LPC 的 qi / neili 顺序与文案" do
      character = fn qi, neili -> %{meta: %{vitals: %{qi: qi, neili: neili}}} end

      assert Tiyunzong.practice_check(character.(69, 60)) ==
               {:error, "你的体力太差了，不能练梯云纵。\n"}

      assert Tiyunzong.practice_check(character.(70, 59)) ==
               {:error, "你的内力太差了，不能练习梯云纵。\n"}

      assert Tiyunzong.practice_check(character.(70, 60)) == :ok
    end

    test "query_effect_dodge 按 LPC 五级阶梯返回加成" do
      expected = [
        {49, 0},
        {50, 20},
        {99, 20},
        {100, 30},
        {149, 30},
        {150, 50},
        {199, 50},
        {200, 70},
        {249, 70},
        {250, 80},
        {300, 80}
      ]

      for {level, bonus} <- expected do
        assert Tiyunzong.query_effect_dodge(%{skills: %{"tiyunzong" => level}}) == bonus
      end
    end

    test "query_dodge_msg 返回梯云纵专属七段文案之一" do
      msgs = [
        "只见$n一招「白鹤冲天」，身体向上笔直地纵起丈余，躲过了$N这一招。\n",
        "$n一个「鹞子翻身」，向后纵出数丈之远，避开了$N的凌厉攻势。\n",
        "$n使出「大鹏展翅」，向一旁飘然纵出，轻轻着地。\n但是$n身形飘忽，轻轻一纵，早已避开。\n",
        "$n身随意转，倏地往一旁挪开了三尺，避过了这一招。\n",
        "可是$n侧身一让，$N这一招扑了个空。\n",
        "却见$n足不点地，往旁窜开数尺，躲了开去。\n",
        "$n身形微晃，有惊无险地避开了$N这一招。\n"
      ]

      assert Tiyunzong.query_dodge_msg("头部") in msgs
    end
  end

  describe "B3 批次 1：虎抓手 practice_check" do
    test "空手 / qi / neili 门按顺序返回 LPC 文案" do
      base = %{meta: %{vitals: %{qi: 70, neili: 80}, combat: %{equipped: %{}}}}

      armed = put_in(base, [:meta, :combat, :equipped], %{weapon: %{name: "长剑"}})

      assert HuzhuaShou.practice_check(armed) == {:error, "你必须空手练习！\n"}

      low_qi = put_in(base, [:meta, :vitals, :qi], 69)

      assert HuzhuaShou.practice_check(low_qi) == {:error, "你的体力太低了。\n"}

      low_neili = put_in(base, [:meta, :vitals, :neili], 79)

      assert HuzhuaShou.practice_check(low_neili) ==
               {:error, "你的内力不够练虎抓绝户手。\n"}

      assert HuzhuaShou.practice_check(base) == :ok
    end
  end

  describe "B3 批次 1：引擎接线" do
    test "query_effect_dodge / query_dodge_msg 由映射的 dodge 特技提供" do
      attacker = %Fighter{
        Fighter.new()
        | id: "b3-attacker",
          name: "甲",
          str: 30,
          skills: %{"unarmed" => 60},
          attack_skill: "unarmed",
          weapon_name: nil
      }

      victim = %Fighter{
        Fighter.new()
        | id: "b3-victim",
          name: "乙",
          dex: 30,
          skills: %{"dodge" => 50, "b3-dodge-hook-test" => 200},
          mapped: %{"dodge" => "b3-dodge-hook-test"},
          weapon_name: nil
      }

      plain = %{victim | mapped: %{}}

      # ap=21600；基础 dp=12480；加成后 dp=22400。
      # rng 取 20000 时：无加成必不闪，有加成必闪。
      assert Engine.attack_round(attacker, plain, rng: seq_rng([1, 20000])).outcome != :dodge

      round = Engine.attack_round(attacker, victim, rng: seq_rng([1, 20000]))

      assert round.outcome == :dodge
      assert Enum.any?(round.segments, &String.contains?(&1, "B3 hook dodge"))
    end

    test "practice 命令在通用 qi/neili 检查前执行 practice_check" do
      conn = PracticeCommand.run(build_conn(player()), %{"skill" => "b3-practice-gate-test"})

      assert Enum.any?(conn.output, fn
               %Kalevala.Character.Conn.Text{data: data} ->
                 IO.iodata_to_binary(data) =~ "B3 practice_check gate"

               _ ->
                 false
             end)
    end
  end
end
