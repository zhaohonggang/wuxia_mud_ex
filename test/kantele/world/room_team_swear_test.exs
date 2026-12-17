defmodule Kantele.World.RoomTeamSwearTest do
  @moduledoc """
  team swear 房间层定向测试（LPC swear.c 全队校验 + message_vision + finalize）。

  覆盖：start 各守卫（人数/到齐/存活/玩家/战斗/已有同盟）、提议喊话、
  right/refuse 文案与转发、finalize 二次校验与 rumor/create_league。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Event
  alias Kalevala.World.Room.Context
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.League
  alias Kantele.World.Room
  alias Kantele.World.Room.TeamSwearEvent

  defp character(opts) do
    opts = Map.new(opts)
    stats = %{Stats.new() | weiwang: Map.get(opts, :weiwang, 0)}

    meta =
      %PlayerMeta{vitals: Kantele.Character.Vitals.new(), stats: stats, combat: Combat.new()}
      |> Map.put(:league, Map.get(opts, :league))

    meta =
      if Map.get(opts, :fighting) do
        %{meta | combat: %{Combat.new() | enemies: [%{id: "enemy", pid: self(), name: "敌"}]}}
      else
        meta
      end

    %Kalevala.Character{
      id: Map.get(opts, :id, "p1"),
      name: Map.get(opts, :name, "张三"),
      pid: Map.get(opts, :pid, self()),
      room_id: "test:room",
      status: Map.get(opts, :status),
      attributes: %{"can_speak" => true},
      meta: meta
    }
  end

  defp context(room, characters) do
    %Context{
      data: room,
      characters: characters,
      item_instances: [],
      assigns: %{},
      events: [],
      output: []
    }
  end

  defp rendered_texts(context) do
    Enum.flat_map(context.output, fn
      {_pid, %Kalevala.Character.Conn.Text{data: data}} -> [IO.iodata_to_binary(data)]
      {_pid, text} when is_binary(text) -> [text]
      _ -> []
    end)
  end

  defp start_event(from_pid, name, members) do
    %Event{
      from_pid: from_pid,
      topic: "team_swear/start",
      data: %{phase: "start", name: name, members: members}
    }
  end

  defp refs(chars), do: Enum.map(chars, &%{id: &1.id, pid: &1.pid, name: &1.name})

  # 房间 event/5 产物为 {pid, %Event{}} 元组
  defp event_topics(context) do
    Enum.map(context.events, fn
      {_pid, %Event{topic: topic}} -> topic
      %Event{topic: topic} -> topic
    end)
  end

  describe "team_swear/start 全队校验" do
    test "队伍不足 2 人：结什么义" do
      leader = character(id: "p1", name: "张三")
      ctx = context(%Room{id: "test:room"}, [leader])

      ctx = TeamSwearEvent.call(ctx, start_event(leader.pid, "日月神教", refs([leader])))

      assert rendered_texts(ctx) == ["你这个队伍中现在没有别人，结什么义？\n"]
    end

    test "有成员不在房间：人还没有到齐" do
      leader = character(id: "p1", name: "张三")
      absent = character(id: "p2", name: "李四", pid: spawn(fn -> Process.sleep(:infinity) end))
      ctx = context(%Room{id: "test:room"}, [leader])

      ctx = TeamSwearEvent.call(ctx, start_event(leader.pid, "日月神教", refs([leader, absent])))

      assert rendered_texts(ctx) == ["现在你队伍中的人还没有到齐呢。\n"]
      Process.exit(absent.pid, :kill)
    end

    test "成员是尸体：昏迷不醒" do
      leader = character(id: "p1", name: "张三")
      dead_pid = spawn(fn -> Process.sleep(:infinity) end)
      dead = character(id: "p2", name: "李四", pid: dead_pid, status: "尸体")
      ctx = context(%Room{id: "test:room"}, [leader, dead])

      ctx = TeamSwearEvent.call(ctx, start_event(leader.pid, "日月神教", refs([leader, dead])))

      assert rendered_texts(ctx) == ["现在你队伍中还有人昏迷不醒呢。\n"]
      Process.exit(dead_pid, :kill)
    end

    test "成员在战斗：有人正忙着打架" do
      leader = character(id: "p1", name: "张三")

      fighter =
        character(
          id: "p2",
          name: "李四",
          pid: spawn(fn -> Process.sleep(:infinity) end),
          fighting: true
        )

      ctx = context(%Room{id: "test:room"}, [leader, fighter])

      ctx = TeamSwearEvent.call(ctx, start_event(leader.pid, "日月神教", refs([leader, fighter])))

      assert rendered_texts(ctx) == ["现在你队伍中有人正忙着打架呢。\n"]
      Process.exit(fighter.pid, :kill)
    end

    test "成员已有同盟：有人已经加入别的同盟" do
      leader = character(id: "p1", name: "张三")

      league_member =
        character(
          id: "p2",
          name: "李四",
          pid: spawn(fn -> Process.sleep(:infinity) end),
          league: %{league_name: "旧同盟"}
        )

      ctx = context(%Room{id: "test:room"}, [leader, league_member])

      ctx =
        TeamSwearEvent.call(
          ctx,
          start_event(leader.pid, "日月神教", refs([leader, league_member]))
        )

      assert rendered_texts(ctx) == ["现在你队伍中有人已经加入别的同盟了。\n"]
      Process.exit(league_member.pid, :kill)
    end

    test "全队合法：提议喊话 + 给队长 pending + 给成员 request" do
      leader = character(id: "p1", name: "张三")
      member = character(id: "p2", name: "李四", pid: spawn(fn -> Process.sleep(:infinity) end))
      ctx = context(%Room{id: "test:room"}, [leader, member])

      ctx = TeamSwearEvent.call(ctx, start_event(leader.pid, "日月神教", refs([leader, member])))

      texts = rendered_texts(ctx)
      assert Enum.any?(texts, &String.contains?(&1, "我们众兄弟情投意合"))

      # 事件：队长 pending + 成员 request（event/5 产物在 ctx.events）
      topics = event_topics(ctx)
      assert "team_swear/pending" in topics
      assert "team_swear/request" in topics

      Process.exit(member.pid, :kill)
    end
  end

  describe "team_swear/answer right/refuse" do
    test "right：同意文案含 8 种之一 + 转发队长" do
      leader = character(id: "p1", name: "张三")
      answerer = character(id: "p2", name: "李四", pid: spawn(fn -> Process.sleep(:infinity) end))
      ctx = context(%Room{id: "test:room"}, [leader, answerer])

      ctx =
        TeamSwearEvent.call(ctx, %Event{
          from_pid: answerer.pid,
          topic: "team_swear/answer",
          data: %{answer: "right", target_name: "张三"}
        })

      texts = rendered_texts(ctx)
      assert Enum.any?(texts, &Regex.match?(~r/我同意|正合我意|真是不错|甚好|可喜|此言极是|谨随无异|此举甚妙/, &1))

      assert "team_swear/right" in event_topics(ctx)
      Process.exit(answerer.pid, :kill)
    end

    test "refuse：拒绝文案 + 广播 + 转发队长" do
      leader = character(id: "p1", name: "张三")
      answerer = character(id: "p2", name: "李四", pid: spawn(fn -> Process.sleep(:infinity) end))
      ctx = context(%Room{id: "test:room"}, [leader, answerer])

      ctx =
        TeamSwearEvent.call(ctx, %Event{
          from_pid: answerer.pid,
          topic: "team_swear/answer",
          data: %{answer: "refuse", target_name: "张三"}
        })

      texts = rendered_texts(ctx)
      assert Enum.any?(texts, &String.contains?(&1, "你们的事情我不管"))
      assert Enum.any?(texts, &String.contains?(&1, "拒绝了张三的结义提议"))
      assert "team_swear/refuse" in event_topics(ctx)
      Process.exit(answerer.pid, :kill)
    end

    test "队长不在房间：可惜啊人家已经不在这儿了" do
      answerer = character(id: "p2", name: "李四")
      ctx = context(%Room{id: "test:room"}, [answerer])

      ctx =
        TeamSwearEvent.call(ctx, %Event{
          from_pid: answerer.pid,
          topic: "team_swear/answer",
          data: %{answer: "right", target_name: "张三"}
        })

      assert rendered_texts(ctx) == ["可惜啊，人家已经不在这儿了。\n"]
    end
  end

  describe "team_swear/finalize 二次校验与结盟" do
    test "全员在场合法：create_league + rumor + joined" do
      # 用唯一名字避免与 League 全局表已有条目冲突
      name = "测试结义#{System.unique_integer([:positive])}"
      leader = character(id: "p#{System.unique_integer([:positive])}", name: "张三", weiwang: 50000)
      member_pid = spawn(fn -> Process.sleep(:infinity) end)

      member =
        character(
          id: "p#{System.unique_integer([:positive])}",
          name: "李四",
          pid: member_pid,
          weiwang: 30000
        )

      chars = [leader, member]
      ctx = context(%Room{id: "test:room"}, chars)

      ctx =
        TeamSwearEvent.call(ctx, %Event{
          from_pid: leader.pid,
          topic: "team_swear/finalize",
          data: %{phase: "finalize", name: name, members: refs(chars)}
        })

      assert League.valid_new_league(name) == "人家早就有叫这个的啦，你就别凑热闹了。\n"
      assert "team_swear/joined" in event_topics(ctx)
      Process.exit(member_pid, :kill)
    end

    test "有人不在：作罢 + declined" do
      name = "测试结义#{System.unique_integer([:positive])}"
      leader = character(id: "p1", name: "张三")
      absent = character(id: "p2", name: "李四", pid: spawn(fn -> Process.sleep(:infinity) end))
      ctx = context(%Room{id: "test:room"}, [leader])

      ctx =
        TeamSwearEvent.call(ctx, %Event{
          from_pid: leader.pid,
          topic: "team_swear/finalize",
          data: %{phase: "finalize", name: name, members: refs([leader, absent])}
        })

      assert Enum.any?(rendered_texts(ctx), &String.contains?(&1, "可惜现在有人不在"))
      assert "team_swear/declined" in event_topics(ctx)
      Process.exit(absent.pid, :kill)
    end
  end

  describe "房间路由解析（防 N6 式注册坑）" do
    test "team_swear/* 四 topic 均能经 Events.call 分派到 TeamSwearEvent" do
      # 用无 characters 的 context：各 call 子句会走 nil requester 分支返回 context，
      # 关键是不抛 "Received an unknown event"（注册正确）+ 不抛 UndefinedFunctionError。
      ctx = context(%Room{id: "test:room"}, [])

      for {topic, data} <- [
            {"team_swear/start", %{phase: "start", name: "日月神教", members: []}},
            {"team_swear/answer", %{answer: "right", target_name: "张三"}},
            {"team_swear/finalize", %{phase: "finalize", name: "日月神教", members: []}},
            {"team_swear/cancel", %{}}
          ] do
        result =
          Kantele.World.Room.Events.call(ctx, %Event{topic: topic, from_pid: self(), data: data})

        assert %Context{} = result, "topic #{topic} 未正确分派"
      end

      # 加强：answer 专属子句（非 cancel 兜底）应产出「可惜啊」而非取消文案
      answerer = character(id: "p2", name: "李四")
      ctx2 = context(%Room{id: "test:room"}, [answerer])

      result =
        Kantele.World.Room.Events.call(ctx2, %Event{
          topic: "team_swear/answer",
          from_pid: answerer.pid,
          data: %{answer: "right", target_name: "不存在的队长"}
        })

      assert Enum.any?(rendered_texts(result), &String.contains?(&1, "可惜啊，人家已经不在这儿了"))
    end
  end
end
