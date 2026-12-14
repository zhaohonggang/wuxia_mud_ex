defmodule Kantele.Character.StaticQuestTest do
  @moduledoc """
  LPC QUEST_D 静态任务端到端定向测试：NPC ask 回落、Y/N 确认、发布与交付。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event

  alias Kantele.Character.{
    AnswerCommand,
    Combat,
    NpcAskEvent,
    PlayerMeta,
    Stats,
    StaticQuestEvent,
    Vitals
  }

  alias Kantele.Quest
  alias Kantele.Quest.StaticFlow

  defp player(opts \\ []) do
    stats = %{Stats.new() | combat_exp: Keyword.get(opts, :exp, 1000)}

    meta = %PlayerMeta{
      vitals: Vitals.new(),
      stats: stats,
      combat: Combat.new(),
      marks: Keyword.get(opts, :marks, %{}),
      quests: Keyword.get(opts, :quests, Quest.new()),
      temp: Keyword.get(opts, :temp, %{})
    }

    %Kalevala.Character{
      id: "player:1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      meta: meta,
      inventory: Keyword.get(opts, :inventory, [])
    }
  end

  defp butong do
    %Kalevala.Character{
      id: "liuxi:butong",
      name: "周不通",
      pid: self(),
      room_id: "test:room",
      meta: %Kantele.Character.NonPlayerMeta{inquiries: %{}}
    }
  end

  defp ask_event(keyword),
    do: %Event{
      topic: "characters/ask",
      data: %{reply_to: self(), asker_id: "player:1", asker_name: "张三", keyword: keyword}
    }

  defp static_data(npc \\ butong(), extra \\ %{}) do
    Map.merge(
      %{npc_id: npc.id, npc_name: npc.name, roll: fn _width -> 0 end},
      extra
    )
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp updated_character(conn), do: conn.private.update_character || conn.character

  test "NPC ask quest 回落到 QUEST_D 静态任务事件" do
    NpcAskEvent.call(build_conn(butong()), ask_event("quest"))

    assert_receive %Event{
      topic: "quest/static-ask",
      data: %{npc_id: "liuxi:butong", npc_name: "周不通"}
    }
  end

  test "唯一可接任务直接进入 LPC Y/n 确认，answer Y 落 todo" do
    conn = StaticQuestEvent.ask(build_conn(player()), %{data: static_data()})
    assert output_text(conn) =~ "\n你要接受这一个任务吗？ (Y/n)\n"

    character = updated_character(conn)
    session = PlayerMeta.get_temp(character.meta, :static_quest)

    assert session == %{
             mode: :confirm,
             file: "_0_tutorial1.c",
             npc_id: "liuxi:butong",
             npc_name: "周不通"
           }

    answer = AnswerCommand.run(build_conn(character), %{"rest" => "Y"})
    assert output_text(answer) =~ "(你接受了任务：第一份工作)\n"

    state = updated_character(answer).meta |> PlayerMeta.quests()
    assert Quest.get_todo(state, "_0_tutorial1.c")
    refute PlayerMeta.get_temp(updated_character(answer).meta, :static_quest)
  end

  test "answer N 放弃接受且不写 todo" do
    session = %{mode: :confirm, file: "_0_tutorial1.c", npc_id: "liuxi:butong", npc_name: "周不通"}
    character = player(temp: %{static_quest: session})

    conn = AnswerCommand.run(build_conn(character), %{"rest" => "N"})

    assert output_text(conn) =~ "(你放弃接受任务：第一份工作)\n"
    refute PlayerMeta.get_temp(updated_character(conn).meta, :static_quest)
    refute Quest.get_todo(PlayerMeta.quests(updated_character(conn).meta), "_0_tutorial1.c")
  end

  test "answer 数字选择任务后进入对应任务的确认" do
    session = %{
      mode: :select,
      files: ["_0_tutorial1.c", "_0_smith.c"],
      npc_id: "liuxi:butong",
      npc_name: "周不通"
    }

    conn = AnswerCommand.run(build_conn(player(temp: %{static_quest: session})), %{"rest" => "2"})

    assert output_text(conn) =~ "\n你要接受这一个任务吗？ (Y/n)\n"
    next_session = PlayerMeta.get_temp(updated_character(conn).meta, :static_quest)
    assert next_session.file == "_0_smith.c"
  end

  test "满足条件时交付任务并应用 GIFT_D 奖励" do
    {:ok, quests} = Quest.set_todo(Quest.new(), StaticFlow.spec("_0_tutorial1.c"))
    character = player(quests: quests, marks: %{"mark/job_smith" => 20})

    conn = StaticQuestEvent.ask(build_conn(character), %{data: static_data()})
    text = output_text(conn)

    assert text =~ "不错不错，打铁很累吧？"
    assert text =~ "通过这次锻炼，你获得了五百点经验、一百点潜能、十点江湖阅历、"

    updated = updated_character(conn)
    state = PlayerMeta.quests(updated.meta)
    assert is_nil(Quest.get_todo(state, "_0_tutorial1.c"))
    assert Quest.is_solved(state, %{file: "_0_tutorial1.c"})
    assert updated.meta.stats.combat_exp == 1500
  end

  test "物品类任务交付时收取背包物品" do
    quests = Quest.new()

    quests =
      Enum.reduce(["_0_tutorial1.c", "_0_tutorial2.c"], quests, fn file, acc ->
        {:ok, acc} = Quest.set_solved(acc, %{file: file})
        acc
      end)

    {:ok, quests} = Quest.set_todo(quests, StaticFlow.spec("_0_tutorial3.c"))
    inventory = [%{item_id: "city.items.baozi", meta: %{amount: 1}}]
    character = player(quests: quests, inventory: inventory)

    conn = StaticQuestEvent.ask(build_conn(character), %{data: static_data()})
    updated = updated_character(conn)
    state = PlayerMeta.quests(updated.meta)

    assert Quest.is_solved(state, %{file: "_0_tutorial3.c"})
    assert updated.inventory == []
  end

  test "只可交付不可发布的 NPC 在无任务可解时按 LPC 原文拒绝" do
    guojing = %{butong() | id: "wuguan:guojing", name: "郭靖"}

    conn = StaticQuestEvent.ask(build_conn(player()), %{data: static_data(guojing)})

    assert output_text(conn) =~ "郭靖似乎不太想理你。\n"
  end
end
