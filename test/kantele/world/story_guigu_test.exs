defmodule Kantele.World.Story.GuiguTest do
  @moduledoc """
  story:guigu（LPC guigu.c）的选人与效果。

  盯三件事：
  1. `select_character` 的门（literate>50，未持 story/guigu）；
  2. 掉落 book/guigu 并 rumor 播报；
  3. 无候选人时首步即撤档。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Guigu

  defp player(overrides \\ %{}) do
    base = %{
      id: "player:1",
      name: "张三",
      room_id: "hangzhou:huifang",
      meta: %{
        stats: %{skills: %{"literate" => 60}},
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
    test "literate>50 且未持标记 通过" do
      assert Guigu.eligible?(player())
    end

    test "literate 不足 51 拒绝（LPC literate > 50）" do
      refute Guigu.eligible?(player(%{meta: %{stats: %{skills: %{"literate" => 50}}}}))

      assert Guigu.eligible?(player(%{meta: %{stats: %{skills: %{"literate" => 51}}}}))
    end

    test "未识字（literate 缺省为 0）拒绝" do
      refute Guigu.eligible?(%{
               id: "player:1",
               name: "张三",
               room_id: "hangzhou:huifang",
               meta: %{
                 stats: %{skills: %{}},
                 marks: %{}
               }
             })
    end

    test "已持 story/guigu 拒绝" do
      refute Guigu.eligible?(player(%{meta: %{marks: %{"story/guigu" => 1}}}))
    end
  end

  describe "叙事推进" do
    test "无候选人时首步即撤档" do
      assert {:done, %{skip: true}} = Guigu.step(0, %{skip: true})
    end

    test "正常推进返回文本行与动作步" do
      inner = %{name: "张三", id: "player:1", room_id: "hangzhou:huifang"}

      assert {:text, first, _} = Guigu.step(0, inner)
      assert first =~ "是谁留下这本宋朝的"

      assert {:action, fun, _} = Guigu.step(6, inner)
      assert is_function(fun, 0)

      assert {:done, _} = Guigu.step(8, inner)
    end
  end
end
