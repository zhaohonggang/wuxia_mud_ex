defmodule Kantele.Combat.SkillsEffectDodgeTest do
  @moduledoc """
  `query_effect_dodge/1` 的 LPC 阶梯锁定（B3 批次 50）

  LPC 里这七个技能都实现了 `query_effect_dodge(object attacker, object me)`，
  只读 `me->query_skill(<id>, 1)`；引擎 `combat/engine.ex` 会实调本回调，
  旧实现缺失时静默回落到 `Skill.query_effect_dodge/1` 的 0，属于真实失配。
  本测试按 LPC 原文逐段锁死边界（含每段下界与上界）。
  """

  use ExUnit.Case, async: true

  alias Kantele.Combat.Skills.JinyanGong
  alias Kantele.Combat.Skills.KuihuaMogong
  alias Kantele.Combat.Skills.LingboWeibu
  alias Kantele.Combat.Skills.PixieJian
  alias Kantele.Combat.Skills.QingfuShenfa
  alias Kantele.Combat.Skills.SixiangBufa
  alias Kantele.Combat.Skills.ZhuangziWu

  @ladders [
    {KuihuaMogong, "kuihua-mogong",
     [
       {0, 70},
       {200, 70},
       {201, 90},
       {249, 90},
       {250, 100},
       {299, 100},
       {300, 115},
       {349, 115},
       {350, 130},
       {500, 130}
     ]},
    {LingboWeibu, "lingbo-weibu",
     [
       {0, 0},
       {49, 0},
       {50, 30},
       {99, 30},
       {100, 50},
       {149, 50},
       {150, 80},
       {199, 80},
       {200, 100},
       {249, 100},
       {250, 120},
       {299, 120},
       {300, 140},
       {349, 140},
       {350, 160},
       {500, 160}
     ]},
    {JinyanGong, "jinyan-gong",
     [
       {0, 0},
       {29, 0},
       {30, 10},
       {49, 10},
       {50, 20},
       {99, 20},
       {100, 30},
       {149, 30},
       {150, 40},
       {199, 40},
       {200, 50},
       {350, 50}
     ]},
    {PixieJian, "pixie-jian",
     [
       {0, 0},
       {49, 0},
       {50, 30},
       {99, 30},
       {100, 40},
       {149, 40},
       {150, 60},
       {199, 60},
       {200, 80},
       {249, 80},
       {250, 100},
       {299, 100},
       {300, 120},
       {349, 120},
       {350, 130},
       {500, 130}
     ]},
    {QingfuShenfa, "qingfu-shenfa",
     [
       {0, 0},
       {49, 0},
       {50, 10},
       {99, 10},
       {100, 20},
       {149, 20},
       {150, 30},
       {199, 30},
       {200, 40},
       {249, 40},
       {250, 50},
       {299, 50},
       {300, 60},
       {349, 60},
       {350, 80},
       {500, 80}
     ]},
    {SixiangBufa, "sixiang-bufa",
     [
       {0, 0},
       {49, 0},
       {50, 10},
       {99, 10},
       {100, 20},
       {149, 20},
       {150, 30},
       {199, 30},
       {200, 40},
       {249, 40},
       {250, 50},
       {350, 50}
     ]},
    {ZhuangziWu, "zhuangzi-wu",
     [
       {0, 0},
       {49, 0},
       {50, 30},
       {99, 30},
       {100, 50},
       {149, 50},
       {150, 70},
       {199, 70},
       {200, 80},
       {249, 80},
       {250, 90},
       {299, 90},
       {300, 100},
       {349, 100},
       {350, 120},
       {500, 120}
     ]}
  ]

  test "七个技能的 query_effect_dodge/1 与 LPC 阶梯逐段一致" do
    for {module, skill_id, expected} <- @ladders do
      for {level, bonus} <- expected do
        assert module.query_effect_dodge(%{skills: %{skill_id => level}}) == bonus,
               "#{inspect(module)} @ #{skill_id}=#{level} 应为 #{bonus}"
      end
    end
  end

  test "缺失技能等级时按 LPC lvl=0 处理，返回该技能的首档" do
    for {module, _skill_id, [{_level, zero_expected} | _]} <- @ladders do
      assert module.query_effect_dodge(%{skills: %{}}) == zero_expected
      assert module.query_effect_dodge(%{}) == zero_expected
    end
  end
end
