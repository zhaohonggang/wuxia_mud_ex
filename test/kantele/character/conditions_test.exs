defmodule Kantele.Character.ConditionsTest do
  @moduledoc """
  `Kantele.Character.Conditions` 纯逻辑测试（condition.c 通用化）。

  迁入自 test/kantele/batch6_test.exs。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Conditions

  defmodule DemoCond do
    def update_condition(%{hits: h} = info) do
      if h <= 0, do: {:expire}, else: {:continue, %{info | hits: h - 1}}
    end

    def do_effect(state, _cnd, _para), do: {:effect, Map.get(state, :hp, 0)}
  end

  test "apply/query/clear" do
    s = Conditions.apply_condition(%{}, "poison", %{hits: 3})
    assert Conditions.query_condition(s, "poison") == %{hits: 3}
    assert map_size(Conditions.query_condition(s)) == 1
    s2 = Conditions.clear_condition(s, "poison")
    assert Conditions.query_condition(s2, "poison") == nil
  end

  test "clear nil 清空全部" do
    s = Conditions.apply_condition(%{}, "a", 1) |> Conditions.apply_condition("b", 2)
    s = Conditions.apply_condition(s, "b", 2)
    assert map_size(Conditions.query_condition(s)) == 2
    assert Conditions.clear_condition(s, nil) == %{}
  end

  test "update_condition 迭代/到期/失败移除" do
    s = Conditions.apply_condition(%{}, "poison", %{hits: 1})

    daemon = fn
      "poison" -> {:ok, DemoCond}
      _ -> :error
    end

    {s2, live} = Conditions.update_condition(s, daemon)
    assert live
    assert Conditions.query_condition(s2, "poison") == %{hits: 0}

    {s3, live2} = Conditions.update_condition(s2, daemon)
    refute live2
    assert Conditions.query_condition(s3, "poison") == nil
  end

  test "update_condition 无法解析 -> 移除" do
    s = %{conditions: %{"gone" => 1}}
    {s2, live} = Conditions.update_condition(s, fn _ -> :error end)
    refute live
    assert s2.conditions == nil
  end

  test "affect_by 调用 do_effect + piyi 免疫" do
    s = Conditions.apply_condition(%{hp: 50}, "poison", %{hits: 1})

    assert Conditions.affect_by(
             s,
             fn
               "poison" -> {:ok, DemoCond}
               _ -> :error
             end,
             "poison",
             nil
           ) == {:ok, {:effect, 50}}

    immune = %{attributes: %{"special_skills" => %{"piyi" => true}}}

    assert Conditions.affect_by(
             immune,
             fn
               "poison" -> {:ok, DemoCond}
               _ -> :error
             end,
             "poison",
             nil
           ) == {:immune}
  end
end
