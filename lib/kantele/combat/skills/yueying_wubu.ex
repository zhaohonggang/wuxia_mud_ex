defmodule Kantele.Combat.Skills.YueyingWubu do
  @moduledoc """
  武学实装「yueying-wubu」（源 yueying-wubu.c，由 translate_skill.exs 生成）
  
  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill, valid_learn
  - perform/exert 路由骨架见 tmp/perf_out/yueying_wubu/
  """

  use Kantele.Combat.Skill

  @actions []

  @impl true
  def id(), do: "yueying-wubu"

  @impl true
  def valid_enable(usage), do: usage in ["dodge", "move"]

  @impl true
  def practice_cost(), do: %{qi: 40, neili: 0}

  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.qi < 50 ->
        {:error, "你的体力太差了，不能练月隐舞步。\n"}

      true ->
        :ok
    end
  end

  # LPC `string *dodge_msg` + `query_dodge_msg(string limb)`：
  # 逐条保真（剥离 HIY/NOR 等纯色码，保留 $n/$N/$p 占位符）。
  @dodge_msgs [
    "$n身形一晃，纤腰一扭，一招「星河鹭起」，弹地而起。\n",
    "$n一招「歌尽桃花扇底风」，$N只觉眼前一花，不见了$n的身影。\n",
    "$n一招「扫尽浮云风不定」，身形微晃，有惊无险地避开了$N这一招。\n",
    "只见$n身子向后一翻，一招「缥渺孤鸿影」，后荡而起，掠向一旁。\n",
    "$n一招「起舞弄清影」，长袖翻飞，躲过$N这一招。\n",
    "却见$n「万顷江田一鹭飞」，冲天而起，一波三折，端是美观。\n",
    "可是$n一个「流水落花春去也」，侧身一让，$N这一招扑了个空。\n",
    "只见$n一招「月轮穿沼水无痕」，倒掠身形，凌空两个翻转，退出两丈开外。\n",
    "$n息气上升，意存玉枕，一招「月在青天影在波」，身子飘然而起。\n"
  ]

  @impl true
  def query_dodge_msg(_limb), do: Enum.random(@dodge_msgs)

  @doc "LPC dodge_msg 表（供测试与审计）"
  def dodge_msgs(), do: @dodge_msgs

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions
end
