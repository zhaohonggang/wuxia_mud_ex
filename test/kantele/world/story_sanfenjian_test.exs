defmodule Kantele.World.Story.SanfenjianTest do
  @moduledoc """
  story:sanfenjian（LPC `adm/daemons/story/sanfenjian.c`）的选人与效果。

  盯三件事：

  1. `select_character` 的五个门（经验 / 剑法 / 未学三分 / 红花会 / 未持剧情标记）；
  2. `give_gift` 的效果列表（`sanfen-jianshu < 50` 才置 50，否则不降级）；
  3. 叙事数组的规模与结构（29 行 + 动作步），防止有人再把它「简化」成几句。

  背景：该剧情是 GAP #1017 霍青桐「海市蜃楼」的前置标记 `story/sanfenjian` 的**唯一**
  写入器；旧版是「简化赠礼版」（只掉一颗仙丹、不落标记），导致绝招在游戏内不可达。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Sanfenjian

  # Presence 快照形状：`Conn.character(conn, trim: true)` → meta 只保留
  # vitals/stats/family/temp/env/combat/coins/option/marks
  defp player(overrides \\ %{}) do
    base = %{
      id: "player:1",
      name: "张三",
      room_id: "hangzhou:huifang",
      meta: %{
        stats: %{combat_exp: 600_000, skills: %{"sword" => 120}},
        family: %{family_name: "红花会"},
        marks: %{}
      }
    }

    deep_merge(base, overrides)
  end

  defp deep_merge(left, right) do
    Map.merge(left, right, fn
      _k, %{} = l, %{} = r -> deep_merge(l, r)
      _k, _l, r -> r
    end)
  end

  defp with_skills(skills), do: player(%{meta: %{stats: %{skills: skills}}})

  describe "select_character 五门" do
    test "全部门通过" do
      assert Sanfenjian.eligible?(player())
    end

    test "经验不足 500000 拒绝" do
      refute Sanfenjian.eligible?(player(%{meta: %{stats: %{combat_exp: 499_999}}}))
    end

    test "剑法不足 101 拒绝（LPC sword > 100）" do
      refute Sanfenjian.eligible?(with_skills(%{"sword" => 100}))

      assert Sanfenjian.eligible?(with_skills(%{"sword" => 101}))
    end

    test "已学三分剑术拒绝（LPC sanfen-jianshu < 1）" do
      refute Sanfenjian.eligible?(with_skills(%{"sword" => 120, "sanfen-jianshu" => 1}))
    end

    test "非红花会拒绝" do
      refute Sanfenjian.eligible?(player(%{meta: %{family: %{family_name: "武当派"}}}))
      refute Sanfenjian.eligible?(player(%{meta: %{family: nil}}))
    end

    test "已持 story/sanfenjian 拒绝（LPC !query(\"story/sanfenjian\")）" do
      refute Sanfenjian.eligible?(player(%{meta: %{marks: %{"story/sanfenjian" => 1}}}))
    end
  end

  describe "give_gift 效果列表" do
    test "未学（0 级）时置 50 并落标记 + 私发" do
      effects = Sanfenjian.effects_for(%{skill_level: 0})

      assert {:set_skill, "sanfen-jianshu", 50} in effects
      assert {:set_mark, "story/sanfenjian", 1} in effects

      assert Enum.any?(effects, fn
               {:text, text} -> text =~ "你从霍青桐那里学习到了三分剑术"
               _ -> false
             end)
    end

    test "已超 50 级时不降级（LPC 只在 < 50 时 set_skill）" do
      effects = Sanfenjian.effects_for(%{skill_level: 80})

      refute Enum.any?(effects, fn
               {:set_skill, _, _} -> true
               _ -> false
             end)

      # 标记与私发仍然下发
      assert {:set_mark, "story/sanfenjian", 1} in effects
    end
  end

  describe "叙事数组" do
    test "29 行原文 + 动作步 + 收尾（旧版被简化成 5 行）" do
      inner = %{name: "张三", id: "player:1", family: "红花会", skill_level: 0}

      # 首行是 LPC 原文，且 $N/$F 由 Lines.substitute 替换
      assert {:text, first, _} = Sanfenjian.step(0, inner)
      assert first =~ "阎世章五行双轮一招「指天划地」"

      # 第 26 行（index 25）含 $N/$F
      assert {:text, line26, _} = Sanfenjian.step(25, inner)
      assert line26 =~ "红花会的张三"

      # 最后一行叙事在 index 28，index 29 是动作步
      assert {:text, _last, _} = Sanfenjian.step(28, inner)
      assert {:action, fun, _} = Sanfenjian.step(29, inner)
      assert is_function(fun, 0)

      # 越界即收尾
      assert {:done, _} = Sanfenjian.step(30, inner)
    end

    test "无候选人时首步即撤档（LPC create() 的 remove_story）" do
      assert {:done, %{skip: true}} = Sanfenjian.step(0, %{skip: true})
    end
  end
end
