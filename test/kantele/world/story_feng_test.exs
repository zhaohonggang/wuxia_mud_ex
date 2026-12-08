defmodule Kantele.World.Story.FengTest do
  @moduledoc """
  story:feng（LPC feng.c）的选人与三分支效果。

  盯三件事：
  1. `select_character` 的门（有房间，未持 story/feng）；
  2. 三分支：gift/feng 已持 或 !random(kar) → 内层 qi<1000 或 !random(kar) → 昏倒，
     否则「有惊无险」；外层 else → dex+1 + gift/feng+1；
  3. 无候选人时首步即撤档。
  """
  use ExUnit.Case, async: true

  alias Kantele.World.Story.Feng

  # deterministic rng：:rand.uniform(n) 固定返回 1（即 LPC random(n)==0，falsy）
  defp rng_always_zero, do: fn _n -> 1 end

  # deterministic rng：:rand.uniform(n) 固定返回 2（即 LPC random(n)!=0，truthy，当 n>=2）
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
      assert Feng.eligible?(base_player())
    end

    test "无房间拒绝" do
      refute Feng.eligible?(base_player(%{room_id: nil}))
    end

    test "已持 story/feng 可被选中（select_character 不查 gift/feng，效果层再判）" do
      assert Feng.eligible?(base_player(%{meta: %{marks: %{"story/feng" => 1}}}))
    end
  end

  describe "三分支效果（outcome/2）" do
    test "已持 gift/feng 且 qi>=1000 → 「有惊无险」私发，无属性变化" do
      {effects, text} =
        Feng.outcome(
          %{
            kar: 20,
            qi: 1500,
            marks: %{"gift/feng" => 1}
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

    test "已持 gift/feng 且 qi<1000 → 昏倒（set_vitals + {:faint}）" do
      {effects, _text} =
        Feng.outcome(
          %{
            kar: 20,
            qi: 500,
            marks: %{"gift/feng" => 1}
          },
          rng_never_zero()
        )

      assert {:set_vitals, %{qi: 10, max_qi: 10, jing: 1, max_jing: 1}} in effects
      assert {:faint} in effects
    end

    test "未持 gift/feng 且 !random(kar)（kar=20，rng 返回 1 → random(kar)==0 → 真）→ 内层分支" do
      # rng_always_zero 使 !random(kar) 为真，进入内层；qi>=1000 且 !random(kar) 也为真 → 昏倒
      {effects, _text} =
        Feng.outcome(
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

    test "未持 gift/feng 且 random(kar) 真 且 qi>=1000 → 「有惊无险」" do
      # rng_never_zero：random(20)!=0 → !random(kar) 为假；外层条件假 → 进入 else？不对
      # 外层：gift/feng 已持(假) 或 !random(kar)(假) → 假 → 进入外层 else
      {effects, text} =
        Feng.outcome(
          %{
            kar: 20,
            qi: 1500,
            marks: %{}
          },
          rng_never_zero()
        )

      assert {:add, :dex, 1} in effects
      assert {:set_mark, "gift/feng", 1} in effects
      assert text =~ "无意中看到了凤凰起舞"
    end

    test "kar=0 时 !random(0) 视为真，进入内层；qi>=1000 且 !random(0) 真 → 昏倒" do
      {effects, _text} =
        Feng.outcome(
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
      assert {:done, %{skip: true}} = Feng.step(0, %{skip: true})
    end

    test "正常推进返回文本行与动作步" do
      inner = %{name: "张三", id: "player:1", room_id: "hangzhou:huifang"}

      assert {:text, first, _} = Feng.step(0, inner)
      assert first =~ "路人：这位大哥"

      assert {:action, fun, _} = Feng.step(9, inner)
      assert is_function(fun, 0)

      assert {:done, _} = Feng.step(10, inner)
    end
  end
end
