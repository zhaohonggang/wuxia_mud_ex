defmodule Kantele.World.Story.HuanyinTest do
  @moduledoc """
  story:huanyin（LPC huanyin.c）的选人与效果。

  盯三件事：
  1. `select_character` 的五门（huanyin-zhi<1，有门派，!=明教，经验>=400000，未持标记）；
  2. `give_gift` 的效果列表（<10 才置 10，不降级；set_mark + 私发）；
  3. 无候选人时首步即撤档。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Huanyin

  defp player(overrides \\ %{}) do
    base = %{
      id: "player:1",
      name: "张三",
      room_id: "hangzhou:huifang",
      meta: %{
        stats: %{combat_exp: 500_000, skills: %{"huanyin-zhi" => 0}},
        family: %{family_name: "丐帮"},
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

  describe "select_character 五门" do
    test "全部门通过" do
      assert Huanyin.eligible?(player())
    end

    test "huanyin-zhi 已>=1 拒绝（LPC huanyin-zhi<1）" do
      refute Huanyin.eligible?(player(%{meta: %{stats: %{skills: %{"huanyin-zhi" => 1}}}}))
    end

    test "无门派拒绝" do
      refute Huanyin.eligible?(%{
               id: "player:1",
               name: "张三",
               room_id: "hangzhou:huifang",
               meta: %{
                 stats: %{combat_exp: 500_000, skills: %{"huanyin-zhi" => 0}},
                 family: %{},
                 marks: %{}
               }
             })
    end

    test "明教门派拒绝" do
      refute Huanyin.eligible?(player(%{meta: %{family: %{family_name: "明教"}}}))
    end

    test "经验不足 400000 拒绝" do
      refute Huanyin.eligible?(player(%{meta: %{stats: %{combat_exp: 399_999}}}))
    end

    test "已持 story/huanyin 拒绝" do
      refute Huanyin.eligible?(player(%{meta: %{marks: %{"story/huanyin" => 1}}}))
    end
  end

  describe "give_gift 效果列表" do
    test "0 级时置 10 并落标记 + 私发" do
      effects = Huanyin.effects_for(%{skill_level: 0})

      assert {:set_skill, "huanyin-zhi", 10} in effects
      assert {:set_mark, "story/huanyin", 1} in effects

      assert Enum.any?(effects, fn
               {:text, text} -> text =~ "你从成昆那里学习到了幻阴指法"
               _ -> false
             end)
    end

    test "已超 10 级时不降级（LPC 只在 < 10 时 set_skill）" do
      effects = Huanyin.effects_for(%{skill_level: 80})

      refute Enum.any?(effects, fn
               {:set_skill, _, _} -> true
               _ -> false
             end)

      assert {:set_mark, "story/huanyin", 1} in effects
    end
  end

  describe "叙事推进" do
    test "无候选人时首步即撤档" do
      assert {:done, %{skip: true}} = Huanyin.step(0, %{skip: true})
    end

    test "正常推进返回文本行与动作步" do
      inner = %{name: "张三", id: "player:1", room_id: "hangzhou:huifang"}

      assert {:text, first, _} = Huanyin.step(0, inner)
      assert first =~ "江湖上有一门失传已久的功夫"

      assert {:action, fun, _} = Huanyin.step(5, inner)
      assert is_function(fun, 0)

      assert {:done, _} = Huanyin.step(6, inner)
    end
  end
end
