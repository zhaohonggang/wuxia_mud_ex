defmodule Kantele.World.ObjectCleanupTest do
  @moduledoc """
  `Kantele.Object.CleanUp` 纯逻辑测试（clean_up.c 保留/清场判定）。

  迁入自 test/kantele/batch6_test.exs。
  """

  use ExUnit.Case, async: true

  alias Kantele.Object.CleanUp

  test "决定保留项" do
    assert CleanUp.decide(%{
             is_clone?: true,
             no_clean_up: 0,
             interactive?: true,
             quest_ob?: false,
             environment: nil,
             occupants: []
           }) == :again

    assert CleanUp.decide(%{
             is_clone?: false,
             no_clean_up: 1,
             interactive?: true,
             quest_ob?: false,
             environment: nil,
             occupants: []
           }) == :again

    assert CleanUp.decide(%{
             is_clone?: true,
             no_clean_up: 0,
             interactive?: false,
             quest_ob?: true,
             environment: nil,
             occupants: []
           }) == :again

    assert CleanUp.decide(%{
             is_clone?: true,
             no_clean_up: 0,
             interactive?: false,
             quest_ob?: false,
             environment: %{id: "r"},
             occupants: []
           }) == :again
  end

  test "环境有玩家/stay_in_room -> 保留" do
    assert CleanUp.decide(%{
             is_clone?: true,
             no_clean_up: 0,
             interactive?: false,
             quest_ob?: false,
             environment: nil,
             occupants: [%{interactive: true}]
           }) == :again

    assert CleanUp.decide(%{
             is_clone?: true,
             no_clean_up: 0,
             interactive?: false,
             quest_ob?: false,
             environment: nil,
             occupants: [%{stay_in_room: true}]
           }) == :again
  end

  test "无保留因素 -> never_again（清场）" do
    assert CleanUp.decide(%{
             is_clone?: true,
             no_clean_up: 0,
             interactive?: false,
             quest_ob?: false,
             environment: nil,
             occupants: []
           }) == :never_again
  end
end
