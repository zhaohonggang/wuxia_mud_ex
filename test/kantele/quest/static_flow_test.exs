defmodule Kantele.Quest.StaticFlowTest do
  @moduledoc """
  LPC QUEST_D 静态任务纯流程测试：pre/postCondition、物品收取、奖励区间与接受。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Quest
  alias Kantele.Quest.StaticFlow

  defp solved_quests(files) do
    Enum.reduce(files, Quest.new(), fn file, quests ->
      {:ok, quests} = Quest.set_solved(quests, %{file: file})
      quests
    end)
  end

  defp character(opts \\ []) do
    stats = %{
      Stats.new()
      | combat_exp: Keyword.get(opts, :exp, 1000),
        potential: Keyword.get(opts, :potential, 100),
        score: Keyword.get(opts, :score, 0),
        gongxian: Keyword.get(opts, :gongxian, 0)
    }

    %Kalevala.Character{
      id: "player:1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      meta: %PlayerMeta{
        stats: stats,
        marks: Keyword.get(opts, :marks, %{}),
        env: Keyword.get(opts, :env, %{}),
        bank_coins: Keyword.get(opts, :bank, 0),
        quests: Keyword.get(opts, :quests, Quest.new()),
        temp: %{}
      },
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  test "spec 保留 LPC 完整击杀/物品键并推导 chain/mutex" do
    spec = StaticFlow.spec("_1_mao18.c")

    assert spec.file == "_1_mao18.c"
    assert "city:shisong" in spec.kill
    assert "clone_lib:heilongbian" in spec.item
    assert spec.level == 50
    assert spec.chain == []
    assert spec.mutex == ["_1_shisong.c"]

    tutorial2 = StaticFlow.spec("_0_tutorial2.c")
    assert tutorial2.chain == ["_0_tutorial1.c"]
  end

  test "preCondition 按 LPC 经验/已解/互斥判定" do
    assert StaticFlow.precondition_met?(%{op: :combat_exp_lt, value: 10_000}, character(), %{})

    refute StaticFlow.precondition_met?(
             %{op: :combat_exp_lt, value: 10_000},
             character(exp: 10_000),
             %{}
           )

    assert StaticFlow.precondition_met?(
             %{op: :combat_exp_gt, value: 10_000},
             character(exp: 20_000),
             %{}
           )

    solved = Quest.set_solved(Quest.new(), %{file: "_0_tutorial1.c"}) |> elem(1)

    assert StaticFlow.precondition_met?(
             %{op: :solved, quest: "_0_tutorial1.c"},
             character(),
             solved
           )

    refute StaticFlow.precondition_met?(
             %{op: :not_todo_solved, quest: "_0_tutorial1.c"},
             character(),
             solved
           )

    assert StaticFlow.precondition_met?(
             %{all: [%{op: :combat_exp_gt, value: 10_000}, %{op: :not_todo_solved, quest: "x"}]},
             character(exp: 20_000),
             Quest.new()
           )
  end

  test "postCondition 覆盖 mark/balance/family/festival/quest_count" do
    assert StaticFlow.postcondition_met?(
             %{op: :mark_gte, key: "mark/job_smith", value: 20},
             character(marks: %{"mark/job_smith" => 20}),
             Quest.new(),
             nil
           )

    assert StaticFlow.postcondition_met?(
             %{op: :balance_gte, value: 2000},
             character(bank: 2000),
             Quest.new(),
             nil
           )

    assert StaticFlow.postcondition_met?(
             %{op: :map, key: "family"},
             character(env: %{"family" => %{"name" => "少林"}}),
             Quest.new(),
             nil
           )

    assert StaticFlow.postcondition_met?(
             %{op: :map, key: "festival"},
             character(env: %{"festival" => %{}}),
             Quest.new(),
             nil
           )

    quests = %{Quest.new() | quest_count: 5}

    assert StaticFlow.postcondition_met?(
             %{op: :quest_count_gte, value: 5},
             character(),
             quests,
             nil
           )
  end

  test "collect_items 收取背包物品并写回任务进度" do
    solved = solved_quests(["_0_tutorial1.c", "_0_tutorial2.c"])
    {:ok, solved} = Quest.set_todo(solved, StaticFlow.spec("_0_tutorial3.c"))

    character =
      character(quests: solved, inventory: [%{item_id: "city.items.baozi", meta: %{amount: 1}}])

    {:ok, char, quests, taken} = StaticFlow.collect_items(character, "_0_tutorial3.c")

    assert taken == ["city.items.baozi"]
    assert char.inventory == []
    assert Quest.get_item(quests, StaticFlow.spec("_0_tutorial3.c"), "city.items.baozi") == 1
  end

  test "collect_items 缺货返回 missing 并保留部分收取结果" do
    solved = solved_quests(["_0_tutorial1.c", "_0_tutorial2.c"])
    {:ok, solved} = Quest.set_todo(solved, StaticFlow.spec("_0_tutorial3.c"))

    {:missing, _char, _quests, taken} =
      StaticFlow.collect_items(character(quests: solved), "_0_tutorial3.c")

    assert taken == []
  end

  test "register_kill_any 对完整键与裸键只计一次" do
    spec = StaticFlow.spec("_1_mao18.c")
    {:ok, quests} = Quest.set_todo(Quest.new(), spec)
    {:ok, quests} = Quest.register_kill_any(quests, ["shisong", "city:shisong"])

    assert Quest.get_killed(quests, spec, "city:shisong") == 1
  end

  test "reward_values 保留区间与直接奖励差异" do
    values = StaticFlow.reward_values("_0_tutorial1.c", fn _ -> 0 end)
    assert values == %{exp: 500, potential: 100, score: 10}

    gift = StaticFlow.gift_reward_text(values)
    assert gift =~ "通过这次锻炼，你获得了五百点经验、一百点潜能、十点江湖阅历、"

    direct = StaticFlow.direct_reward_text("_1_mao18.c", %{exp: 1000, potential: 500, score: 5})
    assert direct =~ "你成功的帮助茅十八弄到了黑龙鞭！"
    assert direct =~ "一千点经验、五百点潜能以及五点江湖阅历。"
  end

  test "accept 按 LPC 经验门槛与前置链接受任务" do
    {:ok, character} = StaticFlow.accept(character(), "_0_tutorial1.c")
    assert Quest.get_todo(PlayerMeta.quests(character.meta), "_0_tutorial1.c")

    assert {:error, :precondition} = StaticFlow.accept(character(exp: 20_000), "_0_tutorial1.c")
    assert {:error, :precondition} = StaticFlow.accept(character(), "_0_tutorial2.c")

    solved = Quest.set_solved(Quest.new(), %{file: "_0_tutorial1.c"}) |> elem(1)
    {:ok, character} = StaticFlow.accept(character(quests: solved), "_0_tutorial2.c")
    assert Quest.get_todo(PlayerMeta.quests(character.meta), "_0_tutorial2.c")
  end
end
