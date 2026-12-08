defmodule Kantele.World.Story.LightingTest do
  @moduledoc """
  story:lighting（LPC lighting.c）的选人与三分支效果。

  盯三件事：
  1. `select_character` 的门（有房间，未持 story/lighting）；
  2. 三分支：gift/lighting 已持 或 !random(kar) → 内层 qi<1000 或 !random(kar) → 昏倒，
     否则「有惊无险」；外层 else → con+1 + gift/lighting+1；
  3. 无候选人时首步即撤档。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Lighting

  defp rng_always_zero, do: fn _n -> 1 end
  defp rng_never_zero, do: fn n -> if n >= 2, do: 2, else: 1 end

  defp base_player(overrides \\ %{}) do
    base = %{
      id: "player:1",
      name: "张三",
      room_id: "hangzhou:huifang",
      meta: %{
        stats: %{kar: 20},
        vitals: %{qi: 1500},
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
    test "有房间 且未持标记 通过" do
      assert Lighting.eligible?(base_player())
    end

    test "无房间拒绝" do
      refute Lighting.eligible?(base_player(%{room_id: nil}))
    end
  end

  describe "三分支效果（outcome/2）" do
    test "已持 gift/lighting 且 qi>=1000 → 「有惊无险」私发，无属性变化" do
      {effects, text} =
        Lighting.outcome(
          %{
            kar: 20,
            qi: 1500,
            marks: %{"gift/lighting" => 1}
          },
          rng_never_zero()
        )

      refute Enum.any?(effects, fn
               {:add, _, _} -> true
               _ -> false
             end)

      refute Enum.any?(effects, fn
               {:set_mark, _, _} -> true
               _ -> false
             end)

      assert text =~ "有惊无险"
    end

    test "已持 gift/lighting 且 qi<1000 → 昏倒（set_vitals + {:faint}）" do
      {effects, _text} =
        Lighting.outcome(
          %{
            kar: 20,
            qi: 500,
            marks: %{"gift/lighting" => 1}
          },
          rng_never_zero()
        )

      assert {:set_vitals, %{qi: 10, max_qi: 10, jing: 1, max_jing: 1}} in effects
      assert {:faint} in effects
    end

    test "未持 gift/lighting 且 !random(kar) 为真 → 内层分支，qi>=1000 且 !random(kar) 真 → 昏倒" do
      {effects, _text} =
        Lighting.outcome(
          %{
            kar: 20,
            qi: 1500,
            marks: %{}
          },
          rng_always_zero()
        )

      assert {:set_vitals, %{qi: 10, max_qi: 10, jing: 1, max_jing: 1}} in effects
      assert {:faint} in effects
    end

    test "未持 gift/lighting 且 random(kar) 真 → 外层 else：con+1 + gift/lighting+1" do
      {effects, text} =
        Lighting.outcome(
          %{
            kar: 20,
            qi: 1500,
            marks: %{}
          },
          rng_never_zero()
        )

      assert {:add, :con, 1} in effects
      assert {:set_mark, "gift/lighting", 1} in effects
      assert text =~ "浑身火花四射"
    end

    test "kar=0 时 !random(0) 视为真 → 昏倒" do
      {effects, _text} =
        Lighting.outcome(
          %{
            kar: 0,
            qi: 1500,
            marks: %{}
          },
          rng_always_zero()
        )

      assert {:set_vitals, %{qi: 10, max_qi: 10, jing: 1, max_jing: 1}} in effects
      assert {:faint} in effects
    end
  end

  describe "叙事推进" do
    test "无候选人时首步即撤档" do
      assert {:done, %{skip: true}} = Lighting.step(0, %{skip: true})
    end

    test "正常推进返回文本行与动作步" do
      inner = %{name: "张三", id: "player:1", room_id: "hangzhou:huifang"}

      assert {:text, first, _} = Lighting.step(0, inner)
      assert first =~ "电母：这...这是啥？"

      assert {:action, fun, _} = Lighting.step(9, inner)
      assert is_function(fun, 0)

      assert {:done, _} = Lighting.step(10, inner)
    end
  end
end
