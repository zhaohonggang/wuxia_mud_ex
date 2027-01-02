defmodule Kantele.Quest.MilestoneGiftsTest do
  use ExUnit.Case, async: false

  alias Kantele.Quest.MilestoneGifts

  defp offer(count, exp \\ 0, opts \\ []) do
    opts = Keyword.put_new(opts, :picker, fn ids -> hd(ids) end)
    MilestoneGifts.offer(count, exp, opts)
  end

  test "milestone ladder matches LPC questd.c special = 1" do
    assert MilestoneGifts.milestones() == [
             30,
             50,
             100,
             200,
             300,
             400,
             500,
             600,
             700,
             800,
             900,
             1000
           ]

    for count <- MilestoneGifts.milestones() do
      assert MilestoneGifts.milestone?(count)
    end

    refute MilestoneGifts.milestone?(1)
    refute MilestoneGifts.milestone?(101)
  end

  test "milestone tiers select the LPC pools and gongxian costs" do
    tiers = [
      {30, 0, 2, 15},
      {50, 0, 3, 25},
      {100, 0, 4, 50},
      {200, 0, 5, 100},
      {300, 0, 6, 150},
      {400, 0, 7, 200},
      {500, 500_000, 8, 250},
      {600, 600_000, 9, 300},
      {700, 700_000, 10, 350},
      {800, 800_000, 11, 400},
      {900, 900_000, 12, 450}
    ]

    for {count, exp, pool, cost} <- tiers do
      assert offer(count, exp) == %{
               obj: hd(MilestoneGifts.pool(pool)),
               gongxian: cost,
               pool: pool
             }
    end
  end

  test "500–900 fall through to ob1 with cost 1 when combat_exp is short" do
    gates = [
      {500, 500_000},
      {600, 600_000},
      {700, 700_000},
      {800, 800_000},
      {900, 900_000}
    ]

    for {count, gate} <- gates do
      assert offer(count, gate - 1) == %{
               obj: hd(MilestoneGifts.pool(1)),
               gongxian: 1,
               pool: 1
             }
    end
  end

  test "1000 selects cumulative pools by combat_exp and always costs 500" do
    exp_tiers = [
      {0, 13},
      {9_999_999, 13},
      {10_000_000, 14},
      {20_000_000, 15},
      {50_000_000, 16},
      {100_000_000, 17}
    ]

    for {exp, pool} <- exp_tiers do
      assert offer(1000, exp) == %{
               obj: hd(MilestoneGifts.pool(pool)),
               gongxian: 500,
               pool: pool
             }
    end
  end

  test "random 1/200 gift fires only after 100 and not on milestones" do
    assert offer(101, 0, roll_200: 1) == %{
             obj: hd(MilestoneGifts.pool(1)),
             gongxian: 1,
             pool: 1
           }

    assert offer(101, 0, roll_200: 0) == nil
    assert offer(101, 0, roll_200: 2) == nil
    assert offer(99, 0, roll_200: 1) == nil

    # 里程碑档位强制 special_bonus，roll_200 注入不参与。
    assert offer(30, 0, roll_200: 1).pool == 2
  end

  test "ob1 keeps LPC duplicate weight and high pools are cumulative" do
    assert Enum.count(MilestoneGifts.pool(1), &(&1 == "beijing:danS_4")) == 2

    for {high, low} <- [{14, 13}, {15, 14}, {16, 15}, {17, 16}] do
      assert MapSet.subset?(
               MapSet.new(MilestoneGifts.pool(low)),
               MapSet.new(MilestoneGifts.pool(high))
             )
    end
  end

  test "every pool item id has a UCL definition" do
    world = Kantele.World.TestWorld.load()
    ids = MapSet.new(Enum.map(world.items, & &1.id))

    missing =
      MilestoneGifts.pools()
      |> Enum.flat_map(fn {pool, item_ids} ->
        item_ids
        |> Enum.reject(&MapSet.member?(ids, &1))
        |> Enum.map(&{pool, &1})
      end)

    assert missing == []
  end
end
