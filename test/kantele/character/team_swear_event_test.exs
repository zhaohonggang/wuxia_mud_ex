defmodule Kantele.Character.TeamSwearEventTest do
  @moduledoc """
  team swear 角色事件层定向测试（LPC swear.c 双向确认状态机）。
  
  覆盖：队长 pending 写入、成员 request 提示、队长 right 累积 accept、
  全员同意触发 finalize、重复 right 不重复累积、refuse 清状态、
  joined 写 league、declined/cancelled 清 pending。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.TeamEvent
  alias Kantele.Character.Vitals

  defp player(opts) do
    opts = Map.new(opts)
    stats = %{Stats.new() | weiwang: Map.get(opts, :weiwang, 0)}

    meta =
      %PlayerMeta{vitals: Vitals.new(), stats: stats, combat: Kantele.Character.Combat.new()}
      |> Map.put(:league, Map.get(opts, :league))
      |> Map.put(:team, Map.get(opts, :team))
      |> PlayerMeta.put_temp("pending/team_swear", Map.get(opts, :team_swear_pending))
      |> PlayerMeta.put_temp("pending/team_swear_from", Map.get(opts, :swear_from))
      |> PlayerMeta.put_temp("pending/team_doing", Map.get(opts, :team_doing))

    %Kalevala.Character{
      id: Map.get(opts, :id, "player-1"),
      name: Map.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      meta: meta
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp updated(conn), do: conn.private.update_character || conn.character

  describe "swear_pending 队长发起" do
    test "写入 pending/team_swear（member/name/accept=[self]）与 team_doing" do
      members = [
        %{id: "p1", pid: self(), name: "张三"},
        %{id: "p2", pid: self(), name: "李四"}
      ]

      conn =
        TeamEvent.swear_pending(build_conn(player(id: "p1")), %Event{
          topic: "team_swear/pending",
          data: %{name: "日月神教", members: members}
        })

      character = updated(conn)
      pending = PlayerMeta.get_temp(character.meta, "pending/team_swear")
      assert pending.name == "日月神教"
      assert pending.member == members
      assert length(pending.accept) == 1
      assert hd(pending.accept).id == "p1"
      assert PlayerMeta.get_temp(character.meta, "pending/team_doing") == "swear"
    end
  end

  describe "swear_request 成员收到邀请" do
    test "写来源队长并提示 right/refuse" do
      leader = %{id: "p1", pid: self(), name: "张三"}

      conn =
        TeamEvent.swear_request(build_conn(player(id: "p2")), %Event{
          topic: "team_swear/request",
          data: %{leader: leader, name: "日月神教"}
        })

      character = updated(conn)
      assert PlayerMeta.get_temp(character.meta, "pending/team_swear_from") == leader
      assert output_text(conn) =~ "你是否同意(right/refuse)"
    end
  end

  describe "swear_right_pending 队长累积 accept" do
    test "部分成员同意：累积 accept 不触发 finalize" do
      members = [
        %{id: "p1", pid: self(), name: "张三"},
        %{id: "p2", pid: self(), name: "李四"},
        %{id: "p3", pid: self(), name: "王五"}
      ]

      pending = %{name: "日月神教", member: members, accept: [hd(members)]}

      conn =
        TeamEvent.swear_right_pending(
          build_conn(player(id: "p1", team_swear_pending: pending)),
          %Event{
            topic: "team_swear/right",
            data: %{answerer: Enum.at(members, 1)}
          }
        )

      updated_pending = PlayerMeta.get_temp(updated(conn).meta, "pending/team_swear")
      assert length(updated_pending.accept) == 2
      refute Enum.any?(conn.events, &(&1.topic == "team_swear/finalize"))
    end

    test "全员同意：发 team_swear/finalize" do
      members = [
        %{id: "p1", pid: self(), name: "张三"},
        %{id: "p2", pid: self(), name: "李四"}
      ]

      pending = %{name: "日月神教", member: members, accept: [hd(members)]}

      conn =
        TeamEvent.swear_right_pending(
          build_conn(player(id: "p1", team_swear_pending: pending)),
          %Event{
            topic: "team_swear/right",
            data: %{answerer: Enum.at(members, 1)}
          }
        )

      assert [
               %Event{
                 topic: "team_swear/finalize",
                 data: %{phase: "finalize", name: "日月神教"}
               }
             ] = conn.events
    end

    test "重复 right：不重复累积" do
      members = [
        %{id: "p1", pid: self(), name: "张三"},
        %{id: "p2", pid: self(), name: "李四"}
      ]

      pending = %{name: "日月神教", member: members, accept: [hd(members), Enum.at(members, 1)]}

      conn =
        TeamEvent.swear_right_pending(
          build_conn(player(id: "p1", team_swear_pending: pending)),
          %Event{
            topic: "team_swear/right",
            data: %{answerer: Enum.at(members, 1)}
          }
        )

      assert conn.events == []
      updated_pending = PlayerMeta.get_temp(updated(conn).meta, "pending/team_swear")
      assert length(updated_pending.accept) == 2
    end

    test "无 pending：人家不打算结义了" do
      conn =
        TeamEvent.swear_right_pending(build_conn(player(id: "p1")), %Event{
          topic: "team_swear/right",
          data: %{answerer: %{id: "p2", pid: self(), name: "李四"}}
        })

      assert output_text(conn) =~ "人家现在已经不打算结义了"
    end
  end

  describe "swear_refuse_pending 队长收到拒绝" do
    test "清 pending 与 team_doing" do
      pending = %{name: "日月神教", member: [], accept: []}

      conn =
        TeamEvent.swear_refuse_pending(
          build_conn(player(id: "p1", team_swear_pending: pending, team_doing: "swear")),
          %Event{
            topic: "team_swear/refuse",
            data: %{answerer: %{id: "p2", pid: self(), name: "李四"}}
          }
        )

      character = updated(conn)
      assert PlayerMeta.get_temp(character.meta, "pending/team_swear") == nil
      assert PlayerMeta.get_temp(character.meta, "pending/team_doing") == nil
      assert output_text(conn) =~ "拒绝了结义提议"
    end
  end

  describe "swear_joined 结义成功" do
    test "队长 grant=4、成员 grant=0，写 league 并清 pending" do
      conn =
        TeamEvent.swear_joined(
          build_conn(player(id: "p1", team_swear_pending: %{}, team_doing: "swear")),
          %Event{
            topic: "team_swear/joined",
            data: %{name: "日月神教", leader_id: "p1", leader_name: "张三"}
          }
        )

      character = updated(conn)
      assert character.meta.league.league_name == "日月神教"
      assert character.meta.league.grant == 4
      assert PlayerMeta.get_temp(character.meta, "pending/team_swear") == nil
      assert PlayerMeta.get_temp(character.meta, "pending/team_doing") == nil
      assert output_text(conn) =~ "结义成盟"
    end

    test "成员 grant=0" do
      conn =
        TeamEvent.swear_joined(build_conn(player(id: "p2")), %Event{
          topic: "team_swear/joined",
          data: %{name: "日月神教", leader_id: "p1", leader_name: "张三"}
        })

      assert updated(conn).meta.league.grant == 0
    end
  end

  describe "swear_declined / swear_cancelled 清状态" do
    test "declined 清 pending" do
      conn =
        TeamEvent.swear_declined(
          build_conn(player(team_swear_pending: %{}, team_doing: "swear")),
          %Event{topic: "team_swear/declined", data: %{}}
        )

      character = updated(conn)
      assert PlayerMeta.get_temp(character.meta, "pending/team_swear") == nil
      assert output_text(conn) =~ "结义提议作罢"
    end

    test "cancelled 清 pending" do
      conn =
        TeamEvent.swear_cancelled(
          build_conn(player(team_swear_pending: %{}, team_doing: "swear")),
          %Event{topic: "team_swear/cancelled", data: %{}}
        )

      assert PlayerMeta.get_temp(updated(conn).meta, "pending/team_swear") == nil
      assert output_text(conn) =~ "倡议被取消"
    end
  end

  describe "formation 阵形事件（team/formation）" do
    test "formation 写入 team.formation 并提示" do
      team = %{
        id: "team_x",
        leader_pid: self(),
        members: [%{id: "p1", pid: self(), name: "张三"}],
        formation: nil
      }

      conn =
        TeamEvent.formation(build_conn(player(id: "p1", team: team)), %Event{
          topic: "team/formation",
          data: %{formation_name: "fanliangyi-dao"}
        })

      assert updated(conn).meta.team.formation == "fanliangyi-dao"
      assert output_text(conn) =~ "组成了「fanliangyi-dao」阵形"
    end
  end

  describe "角色事件路由解析（防 N6 式 scope 坑）" do
    test "team_swear/* 七 topic 均能经 Character.Events.call 分派" do
      leader = %{id: "p1", pid: self(), name: "张三"}

      events = [
        %Event{
          topic: "team_swear/pending",
          from_pid: self(),
          data: %{name: "日月神教", members: [leader]}
        },
        %Event{
          topic: "team_swear/request",
          from_pid: self(),
          data: %{leader: leader, name: "日月神教"}
        },
        %Event{topic: "team_swear/right", from_pid: self(), data: %{answerer: leader}},
        %Event{topic: "team_swear/refuse", from_pid: self(), data: %{answerer: leader}},
        %Event{
          topic: "team_swear/joined",
          from_pid: self(),
          data: %{name: "日月神教", leader_id: "p1", leader_name: "张三"}
        },
        %Event{topic: "team_swear/declined", from_pid: self(), data: %{}},
        %Event{topic: "team_swear/cancelled", from_pid: self(), data: %{}}
      ]

      for event <- events do
        result = Kantele.Character.Events.call(build_conn(player(id: "p1")), event)
        assert is_map(result), "topic #{event.topic} 未正确分派"
      end
    end
  end
end
