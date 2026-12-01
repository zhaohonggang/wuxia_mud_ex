defmodule Kantele.Character.QuestEventMilestoneGiftTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.QuestEvent
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Quest

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: "player-milestone",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: struct(Stats.new(), Keyword.get(opts, :stats, [])),
        combat: Combat.new(),
        coins: 0
      }
    }
  end

  defp quest_state(count) do
    {:ok, state} = Quest.set_todo(Quest.new(), %{file: "milestone-test"})
    %{state | quest_count: count}
  end

  defp data(extra \\ %{}) do
    %{
      quest: "milestone-test",
      vendor_name: "任务发布人",
      rewards: %{},
      milestone_pick: fn ids -> hd(ids) end
    }
    |> Map.merge(extra)
  end

  defp run(data, opts \\ []) do
    count = Keyword.get(opts, :count, 29)
    character = player(opts)
    character = %{character | meta: PlayerMeta.put_quests(character.meta, quest_state(count))}

    conn =
      QuestEvent.report(build_conn(character), %Event{
        topic: "quest/report",
        data: data
      })

    {conn, conn.private.update_character || conn.character}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: text} -> [IO.iodata_to_binary(text)]
      _ -> []
    end)
    |> Enum.join("")
  end

  test "completion at 30 creates a quest_gift offer paid at the LPC cost" do
    {conn, updated} = run(data(), stats: [gongxian: 20])

    assert Quest.quest_count(updated.meta.quests) == 30

    assert PlayerMeta.get_temp(updated.meta, :quest_gift) == %{
             npc: "任务发布人",
             obj: "clone_lib:puti2",
             gongxian: 15
           }

    text = output_text(conn)
    assert text =~ "我这里有一"
    assert text =~ "answer Y|N"
  end

  test "insufficient gongxian suppresses the offer like LPC special_bonus" do
    {conn, updated} = run(data(), stats: [gongxian: 1])

    assert Quest.quest_count(updated.meta.quests) == 30
    assert PlayerMeta.get_temp(updated.meta, :quest_gift) == nil
    assert output_text(conn) =~ "还是算了"
  end

  test "non-milestone completion creates no gift offer" do
    {_conn, updated} = run(data(), stats: [gongxian: 20], count: 0)

    assert Quest.quest_count(updated.meta.quests) == 1
    assert PlayerMeta.get_temp(updated.meta, :quest_gift) == nil
  end
end
