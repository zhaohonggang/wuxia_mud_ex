defmodule Kantele.World.Story.WaterTest do
  @moduledoc """
  story:water（LPC water.c）的选人与双分支效果。

  盯三件事：
  1. `select_character` 的门（有房间，未持 story/water）；
  2. 双分支：gift/water 或 random(5) → 满血满精（6 项）；
     外层 else → int+1 + gift/water+1；
  3. 无候选人时首步即撤档。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Water

  # deterministic rng：:rand.uniform(5) 固定返回 1（即 LPC random(5)==0，falsy）
  defp rng_random5_zero,
    do: fn
      5 -> 1
      _n -> 2
    end

  # deterministic rng：:rand.uniform(5) 固定返回 2（即 LPC random(5)!=0，truthy）
  defp rng_random5_nonzero,
    do: fn
      5 -> 2
      _n -> 1
    end

  defp base_player(overrides \\ %{}) do
    base = %{
      id: "player:1",
      name: "张三",
      room_id: "hangzhou:huifang",
      meta: %{
        stats: %{str: 20},
        vitals: %{
          max_jing: 120,
          max_jingli: 0,
          max_qi: 150,
          max_neili: 200
        },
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
      assert Water.eligible?(base_player())
    end

    test "无房间拒绝" do
      refute Water.eligible?(base_player(%{room_id: nil}))
    end

    test "已持 story/water 可被选中（select_character 不查 gift/water，效果层再判）" do
      assert Water.eligible?(base_player(%{meta: %{marks: %{"story/water" => 1}}}))
    end
  end

  describe "双分支效果（outcome/2）" do
    test "未持 gift/water 且 random(5) 为真 → 满血满精（6 项同置）" do
      {effects, _text} =
        Water.outcome(
          %{
            str: 20,
            marks: %{}
          },
          rng_random5_nonzero()
        )

      vitals =
        Enum.find_value(effects, fn
          {:set_vitals, v} -> v
          _ -> nil
        end)

      refute vitals == nil

      assert vitals[:jing] == 120
      assert vitals[:max_jing] == 120
      assert vitals[:qi] == 150
      assert vitals[:max_qi] == 150
      assert vitals[:neili] == 200
      # str*10+100 = 20*10+100
      assert vitals[:food] == 300
      assert vitals[:water] == 300
    end

    test "未持 gift/water 且 random(5) 为假 → int+1 + gift/water+1" do
      {effects, _text} =
        Water.outcome(
          %{
            str: 20,
            marks: %{}
          },
          rng_random5_zero()
        )

      assert {:add, :int, 1} in effects
      assert {:set_mark, "gift/water", 1} in effects
    end

    test "已持 gift/water → 满血满精（无论 random(5)）" do
      {effects, _text} =
        Water.outcome(
          %{
            str: 25,
            marks: %{"gift/water" => 1}
          },
          rng_random5_zero()
        )

      vitals =
        Enum.find_value(effects, fn
          {:set_vitals, v} -> v
          _ -> nil
        end)

      refute vitals == nil
      # str*10+100 = 25*10+100
      assert vitals[:food] == 350
      assert vitals[:water] == 350
    end

    test "str 缺省为 0 时 food/water 为 100" do
      {effects, _text} =
        Water.outcome(
          %{
            marks: %{"gift/water" => 1}
          },
          rng_random5_zero()
        )

      vitals =
        Enum.find_value(effects, fn
          {:set_vitals, v} -> v
          _ -> nil
        end)

      refute vitals == nil
      # 0*10+100
      assert vitals[:food] == 100
      assert vitals[:water] == 100
    end
  end

  describe "叙事推进" do
    test "无候选人时首步即撤档" do
      assert {:done, %{skip: true}} = Water.step(0, %{skip: true})
    end

    test "正常推进返回文本行与动作步" do
      inner = %{name: "张三", id: "player:1", room_id: "hangzhou:huifang"}

      assert {:text, first, _} = Water.step(0, inner)
      assert first =~ "黄河忽然间怒吼起来"

      assert {:action, fun, _} = Water.step(4, inner)
      assert is_function(fun, 0)

      assert {:done, _} = Water.step(5, inner)
    end
  end
end
