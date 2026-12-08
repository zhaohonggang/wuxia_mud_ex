defmodule Kantele.World.Story.BizhenTest do
  @moduledoc """
  story:bizhen（LPC bizhen.c）的选人与效果。

  盯三件事：
  1. `select_character` 的门（经验>=400000，未持 story/bizhen）；
  2. `give_gift` 的效果列表（set_mark + 私发）；
  3. 无候选人时首步即撤档。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Bizhen

  defp player(overrides \\ %{}) do
    base = %{
      id: "player:1",
      name: "张三",
      room_id: "hangzhou:huifang",
      meta: %{
        stats: %{combat_exp: 500_000},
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

  describe "select_character 门" do
    test "经验>=400000 且未持标记 通过" do
      assert Bizhen.eligible?(player())
    end

    test "经验不足 400000 拒绝" do
      refute Bizhen.eligible?(player(%{meta: %{stats: %{combat_exp: 399_999}}}))
    end

    test "已持 story/bizhen 拒绝" do
      refute Bizhen.eligible?(player(%{meta: %{marks: %{"story/bizhen" => 1}}}))
    end

    test "缺省 marks 为空视为未持" do
      assert Bizhen.eligible?(player(%{meta: %{stats: %{combat_exp: 500_000}}}))
    end
  end

  describe "give_gift 效果列表" do
    test "落标记 + 私发「你得到了玄铁令。」" do
      effects = Bizhen.effects_for(%{})

      assert {:set_mark, "story/bizhen", 1} in effects

      assert Enum.any?(effects, fn
               {:text, text} -> text =~ "你得到了玄铁令"
               _ -> false
             end)
    end
  end

  describe "叙事推进" do
    test "无候选人时首步即撤档（LPC create() 的 remove_story）" do
      assert {:done, %{skip: true}} = Bizhen.step(0, %{skip: true})
    end

    test "正常推进返回文本行" do
      inner = %{name: "张三", id: "player:1", room_id: "hangzhou:huifang"}

      assert {:text, first, _} = Bizhen.step(0, inner)
      assert first =~ "只听那那黑衣高个儿"

      assert {:action, fun, _} = Bizhen.step(25, inner)
      assert is_function(fun, 0)

      assert {:done, _} = Bizhen.step(26, inner)
    end
  end
end
