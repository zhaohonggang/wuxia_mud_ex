defmodule Kantele.Character.EncumbranceTest do
  @moduledoc """
  `Kantele.Character.Encumbrance` 纯逻辑测试（来自 move.c 负重系统）。

  迁入自 test/kantele/batch6_test.exs。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Encumbrance

  test "weight() = weight + encumb" do
    s = %Encumbrance{weight: 10, encumb: 5}
    assert Encumbrance.weight(s) == 15
    assert Encumbrance.query_encumbrance(s) == 5
    assert Encumbrance.query_max_encumbrance(s) == 0
  end

  test "over_encumbranced?" do
    s = %Encumbrance{encumb: 11, max_encumb: 10}
    assert Encumbrance.over_encumbranced?(s)
    s2 = %Encumbrance{encumb: 10, max_encumb: 10}
    refute Encumbrance.over_encumbranced?(s2)
  end

  test "add_encumbrance 触发 on_over 回调" do
    {:ok, agent} = Agent.start_link(fn -> 0 end)

    s = %Encumbrance{encumb: 8, max_encumb: 10}
    s2 = Encumbrance.add_encumbrance(s, 5, on_over: fn -> Agent.update(agent, &(&1 + 1)) end)
    assert Encumbrance.query_encumbrance(s2) == 13
    assert Agent.get(agent, & &1) == 1
  end

  test "add_encumbrance 不重复触发" do
    {:ok, agent} = Agent.start_link(fn -> 0 end)

    s =
      Encumbrance.add_encumbrance(%Encumbrance{encumb: 8, max_encumb: 10}, 5,
        on_over: fn -> Agent.update(agent, &(&1 + 1)) end
      )

    s = Encumbrance.add_encumbrance(s, 1, on_over: fn -> Agent.update(agent, &(&1 + 1)) end)
    assert Agent.get(agent, & &1) == 1
  end

  test "set_weight 返回差额联动" do
    s = %Encumbrance{weight: 10}
    {s2, delt} = Encumbrance.set_weight(s, 15)
    assert delt == 5
    assert s2.weight == 15
    {_s3, delt0} = Encumbrance.set_weight(s, 10)
    assert delt0 == 0
  end

  test "move_in/out weight" do
    s = %Encumbrance{weight: 10, encumb: 5}
    assert Encumbrance.move_out_weight(s) == -15
    assert Encumbrance.move_in_weight(s) == 15
  end
end
