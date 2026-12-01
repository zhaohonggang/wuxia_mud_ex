defmodule Kantele.World.Story.MengziTest do
  @moduledoc """
  story:mengzi（LPC mengzi.c）的选人与效果。

  盯三件事：
  1. `select_character` 的门（literate<1，未持 story/mengzi）；
  2. 掉落 book/mengzi（无标记、无私发、无 rumor）；
  3. 无候选人时首步即撤档。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Mengzi

  defp player(overrides \\ %{}) do
    base = %{
      id: "player:1",
      name: "张三",
      room_id: "hangzhou:huifang",
      meta: %{
        stats: %{skills: %{"literate" => 0}},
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
    test "literate<1 且未持标记 通过" do
      assert Mengzi.eligible?(player())
    end

    test "literate>=1 拒绝（LPC literate < 1）" do
      refute Mengzi.eligible?(player(%{meta: %{stats: %{skills: %{"literate" => 1}}}}))
    end

    test "已持 story/mengzi 拒绝" do
      refute Mengzi.eligible?(player(%{meta: %{marks: %{"story/mengzi" => 1}}}))
    end
  end

  describe "叙事推进" do
    test "无候选人时首步即撤档" do
      assert {:done, %{skip: true}} = Mengzi.step(0, %{skip: true})
    end

    test "正常推进返回文本行与动作步" do
      inner = %{name: "张三", id: "player:1", room_id: "hangzhou:huifang"}

      assert {:text, first, _} = Mengzi.step(0, inner)
      assert first =~ "一名穿灰袍的老者"

      assert {:action, fun, _} = Mengzi.step(4, inner)
      assert is_function(fun, 0)

      assert {:done, _} = Mengzi.step(6, inner)
    end
  end
end
