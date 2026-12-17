defmodule Kantele.Character.TeamCommandTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Team
  alias Kantele.Character.TeamCommand
  alias Kantele.Character.TeamEvent
  alias Kantele.Character.Vitals

  defp player(opts \\ %{}) do
    opts = Map.new(opts)

    weiwang = Map.get(opts, :weiwang, 0)
    stats = %{Stats.new() | weiwang: weiwang}

    meta =
      %PlayerMeta{
        vitals: Vitals.new(),
        stats: stats,
        combat: Kantele.Character.Combat.new()
      }
      |> Map.put(:team, Map.get(opts, :team))
      |> Map.put(:team_pending, Map.get(opts, :team_pending))
      |> PlayerMeta.put_temp("pending/team_doing", Map.get(opts, :team_doing))
      |> PlayerMeta.put_temp("pending/team_swear", Map.get(opts, :team_swear_pending))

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

  defp team_with(members) do
    %{id: "team_x", leader_pid: self(), members: members, formation: nil}
  end

  defp member(id, pid, name), do: %{id: id, pid: pid, name: name}

  describe "路由与子命令分发" do
    test "team 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("team list")
      assert parsed.module == Kantele.Character.TeamCommand

      {:ok, parsed} = Kantele.Character.Commands.parse("组队 with 李四")
      assert parsed.module == Kantele.Character.TeamCommand
    end

    test "无队伍时 list 提示" do
      conn = TeamCommand.run(build_conn(player()), %{"rest" => ""})
      assert output_text(conn) =~ "没有参加任何队伍"
    end

    test "with 邀请发 team/invite 事件" do
      sender = player(name: "张三", pid: self(), id: "sender-1")
      target = player(name: "李四", pid: self(), id: "target-1")

      conn = build_conn(sender)
      conn = TeamCommand.invite(conn, "李四", fn -> [target] end)

      assert [%Event{topic: "team/invite", data: %{name: "李四"}}] = conn.events
      assert conn.assigns[:prompt] == false
    end
  end

  describe "list 名单" do
    test "列出队伍成员与队长" do
      team = team_with([member("player-1", self(), "张三"), member("player-2", self(), "李四")])
      conn = TeamCommand.run(build_conn(player(team: team)), %{"rest" => "list"})
      text = output_text(conn)
      assert text =~ "张三"
      assert text =~ "李四"
      assert text =~ "队长"
    end
  end

  describe "talk 队伍会话" do
    test "无队伍提示" do
      conn = TeamCommand.run(build_conn(player()), %{"rest" => "talk 大家好"})
      assert output_text(conn) =~ "没有和别人组成队伍"
    end

    test "在队伍中发送 team/talk 给自己" do
      team = team_with([member("player-1", self(), "张三"), member("player-2", self(), "李四")])
      conn = TeamCommand.run(build_conn(player(team: team)), %{"rest" => "talk 大家好"})

      assert_receive %Event{topic: "team/talk", data: %{from_name: "张三", text: "大家好"}}
      assert conn.assigns[:prompt] == false
    end

    test "TeamEvent.talk 展示会话" do
      conn =
        TeamEvent.talk(build_conn(player()), %Event{
          topic: "team/talk",
          data: %{from_name: "李四", text: "你好"}
        })

      assert output_text(conn) =~ "【队伍】李四：你好"
    end
  end

  describe "accept 接受邀请" do
    test "无待处理邀请提示" do
      conn = TeamCommand.run(build_conn(player()), %{"rest" => "accept"})
      assert output_text(conn) =~ "并没有收到任何队伍邀请"
    end

    test "有邀请时通知队长 team/accept" do
      leader = member("player-9", self(), "王五")
      conn = TeamCommand.run(build_conn(player(team_pending: leader)), %{"rest" => "accept"})

      assert_receive %Event{topic: "team/accept", data: %{accepter: accepter}}
      assert accepter.name == "张三"
      assert conn.assigns[:prompt] == false
    end

    test "队长侧 accept 创建新队伍" do
      accepter = member("player-2", self(), "李四")

      conn =
        TeamEvent.accept(build_conn(player()), %Event{
          topic: "team/accept",
          data: %{accepter: accepter}
        })

      updated = conn.private.update_character || conn.character
      team = updated.meta.team
      assert team.leader_pid == self()
      assert length(team.members) == 1
      assert hd(team.members).name == "张三"
      assert updated.meta.team_pending == nil
      assert output_text(conn) =~ "加入了你的队伍"
    end
  end

  describe "set_team 写入队伍" do
    test "被邀者接受后写入 team 并清 pending" do
      team = team_with([member("player-1", self(), "张三"), member("player-2", self(), "李四")])

      conn =
        TeamEvent.set_team(
          build_conn(player(team_pending: member("player-9", self(), "王五"))),
          %Event{
            topic: "team/set",
            data: %{team: team}
          }
        )

      updated = conn.private.update_character || conn.character
      assert updated.meta.team.id == "team_x"
      assert updated.meta.team_pending == nil
      assert output_text(conn) =~ "加入了队伍"
    end
  end

  describe "dismiss 解散/离开" do
    test "队长解散队伍并通知成员" do
      test_pid = self()

      other_pid =
        spawn(fn ->
          receive do
            %Event{topic: "team/disband", data: %{leader_name: "张三"}} ->
              send(test_pid, :disbanded)
          end
        end)

      team = team_with([member("player-1", self(), "张三"), member("player-2", other_pid, "李四")])

      conn = TeamCommand.run(build_conn(player(team: team)), %{"rest" => "dismiss"})

      assert_receive :disbanded
      updated = conn.private.update_character || conn.character
      assert updated.meta.team == nil
      assert output_text(conn) =~ "解散"
      Process.exit(other_pid, :kill)
    end

    test "非队长离开" do
      test_pid = self()

      leader_pid =
        spawn(fn ->
          receive do
            %Event{topic: "team/member-left", data: %{member_name: "张三"}} ->
              send(test_pid, :member_left)
          end
        end)

      team = %{
        id: "team_x",
        leader_pid: leader_pid,
        members: [member("player-1", self(), "张三"), member("player-2", leader_pid, "王五")],
        formation: nil
      }

      conn = TeamCommand.run(build_conn(player(team: team)), %{"rest" => "dismiss"})

      assert_receive :member_left
      updated = conn.private.update_character || conn.character
      assert updated.meta.team == nil
      Process.exit(leader_pid, :kill)
    end
  end

  describe "kick 踢出" do
    test "只有队长能踢" do
      leader_pid = spawn(fn -> Process.sleep(:infinity) end)

      team = %{
        id: "team_x",
        leader_pid: leader_pid,
        members: [member("player-1", self(), "张三"), member("player-2", leader_pid, "王五")],
        formation: nil
      }

      conn = TeamCommand.run(build_conn(player(team: team)), %{"rest" => "kick 李四"})
      assert output_text(conn) =~ "只有队伍领袖可以踢人"
      Process.exit(leader_pid, :kill)
    end
  end

  describe "xp_share 经验分享" do
    test "增加 combat_exp 与 potential" do
      conn =
        TeamEvent.xp_share(build_conn(player()), %Event{
          topic: "team/xp-share",
          data: %{exp: 100, potential: 50}
        })

      updated = conn.private.update_character || conn.character
      assert updated.meta.stats.combat_exp == 1100
      assert updated.meta.stats.potential == 150
      assert output_text(conn) =~ "分享了队友"
    end
  end

  test "Team.new 结构" do
    team = Team.new(member("player-1", self(), "张三"))
    assert team.leader_pid == self()
    assert team.members == [%{id: "player-1", pid: self(), name: "张三"}]
    assert team.formation == nil
  end

  describe "with 邀请守卫（同房间 / 12 人上限 / 不可邀请自己 / 领袖限制）" do
    defp sender_with(room_id) do
      player(name: "张三", pid: self(), room_id: room_id)
    end

    defp target_with(name, room_id \\ "test:room") do
      player(name: name, pid: self(), room_id: room_id)
    end

    test "目标不在同房间：提示你想和谁成为伙伴" do
      sender = sender_with("test:room")
      target = target_with("李四", "other:room")

      conn = build_conn(sender)
      conn = TeamCommand.invite(conn, "李四", fn -> [target] end)

      assert output_text(conn) =~ "你想和谁成为伙伴？"
    end

    test "邀请自己：提示你想和谁成为伙伴" do
      sender = sender_with("test:room")

      conn = build_conn(sender)
      conn = TeamCommand.invite(conn, "张三", fn -> [sender] end)

      assert output_text(conn) =~ "你想和谁成为伙伴？"
    end

    test "非队长有队伍：只有队伍领袖可以邀请别人加入" do
      leader_pid = spawn(fn -> Process.sleep(:infinity) end)
      sender = sender_with("test:room")
      target = target_with("王五")

      team = %{
        id: "team_x",
        leader_pid: leader_pid,
        members: [
          member("player-2", leader_pid, "李四"),
          member("player-3", self(), "王五")
        ],
        formation: nil
      }

      sender = %{sender | meta: Map.put(sender.meta, :team, team)}

      conn = build_conn(sender)
      conn = TeamCommand.invite(conn, "王五", fn -> [%{target | id: "target-5"}] end)

      assert output_text(conn) =~ "只有队伍领袖可以邀请别人加入。"

      Process.exit(leader_pid, :kill)
    end

    test "队伍已满 12 人：你这个队伍里面的人实在是太多了" do
      sender = sender_with("test:room")
      target = target_with("李四")

      members =
        for i <- 1..12 do
          member("player-#{i}", self(), "成员#{i}")
        end

      team = %{
        id: "team_x",
        leader_pid: self(),
        members: members,
        formation: nil
      }

      sender = %{sender | meta: Map.put(sender.meta, :team, team)}

      conn = build_conn(sender)
      conn = TeamCommand.invite(conn, "李四", fn -> [%{target | id: "target-6"}] end)

      assert output_text(conn) =~ "你这个队伍里面的人实在是太多了"
    end

    test "正常邀请：发送 team/invite 事件" do
      sender = sender_with("test:room")
      target = target_with("李四")

      conn = build_conn(sender)
      conn = TeamCommand.invite(conn, "李四", fn -> [%{target | id: "target-7"}] end)

      assert [%Event{topic: "team/invite", data: %{name: "李四"}}] = conn.events
      assert conn.assigns[:prompt] == false
    end
  end

  describe "talk 无 arg 缺省 \"...\"" do
    test "talk 无参数发送 text 为 \"...\" 的 team/talk 事件" do
      team = team_with([member("player-1", self(), "张三"), member("player-2", self(), "李四")])
      conn = TeamCommand.run(build_conn(player(team: team)), %{"rest" => "talk"})

      assert_receive %Event{topic: "team/talk", data: %{from_name: "张三", text: "..."}}
      assert conn.assigns[:prompt] == false
    end
  end

  describe "kill 全队攻击（命令层守卫）" do
    test "无队伍提示直接下 kill" do
      conn = TeamCommand.run(build_conn(player()), %{"rest" => "kill 李四"})
      assert output_text(conn) =~ "没有别人"
      assert output_text(conn) =~ "直接下 kill 命令"
    end

    test "非队长不能下杀命令" do
      leader_pid = spawn(fn -> Process.sleep(:infinity) end)
      sender = player(name: "张三", pid: self())

      team = %{
        id: "team_x",
        leader_pid: leader_pid,
        members: [
          member("player-2", leader_pid, "王五"),
          member("player-3", self(), "张三")
        ],
        formation: nil
      }

      sender = %{sender | meta: Map.put(sender.meta, :team, team)}

      conn = TeamCommand.run(build_conn(sender), %{"rest" => "kill 李四"})
      assert output_text(conn) =~ "只有队伍的领袖才能下命令攻击别人"

      Process.exit(leader_pid, :kill)
    end

    test "无目标提示" do
      team = team_with([member("player-1", self(), "张三")])
      conn = TeamCommand.run(build_conn(player(team: team)), %{"rest" => "kill"})
      assert output_text(conn) =~ "你想率领队伍攻击谁"
    end

    test "队长下杀命令发 team/attack 事件" do
      team = team_with([member("player-1", self(), "张三"), member("player-2", self(), "李四")])
      conn = TeamCommand.run(build_conn(player(team: team)), %{"rest" => "kill 王五"})

      assert [%Event{topic: "team/attack", data: %{name: "王五"}}] = conn.events
      assert conn.assigns[:prompt] == false
    end
  end

  describe "form 阵形（命令层守卫，LPC form.c）" do
    defp learned_team do
      team_with([
        member("player-1", self(), "张三"),
        member("player-2", spawn(fn -> Process.sleep(:infinity) end), "李四")
      ])
    end

    defp skilled_player(team, skill_name \\ "fanliangyi-dao") do
      character = player(team: team)

      stats = %{
        character.meta.stats
        | skills: Map.put(character.meta.stats.skills, skill_name, 60)
      }

      %{character | meta: %{character.meta | stats: stats}}
    end

    test "不在队伍：领袖守卫文案" do
      conn = TeamCommand.run(build_conn(player()), %{"rest" => "form fanliangyi-dao"})
      assert output_text(conn) =~ "你必须是一个队伍的领袖才能组织阵形"
    end

    test "非队长：领袖守卫文案" do
      leader_pid = spawn(fn -> Process.sleep(:infinity) end)

      team = %{
        id: "team_x",
        leader_pid: leader_pid,
        members: [member("player-2", leader_pid, "王五"), member("player-1", self(), "张三")],
        formation: nil
      }

      conn = TeamCommand.run(build_conn(skilled_player(team)), %{"rest" => "form fanliangyi-dao"})

      assert output_text(conn) =~ "你必须是一个队伍的领袖才能组织阵形"
      Process.exit(leader_pid, :kill)
    end

    test "未学过该阵形：这种阵形你没学过" do
      conn = TeamCommand.run(build_conn(player(team: learned_team())), %{"rest" => "form 某阵"})
      assert output_text(conn) =~ "这种阵形你没学过"
    end

    test "无参数：格式提示" do
      conn = TeamCommand.run(build_conn(player(team: learned_team())), %{"rest" => "form"})
      assert output_text(conn) =~ "队伍阵形格式"
    end

    test "队长学过：广播 team/formation 并回执成功文案" do
      test_pid = self()

      member_pid =
        spawn(fn ->
          receive do
            %Event{topic: "team/formation", data: %{formation_name: name}} ->
              send(test_pid, {:formation, name})
          end
        end)

      team = %{
        id: "team_x",
        leader_pid: self(),
        members: [member("player-1", self(), "张三"), member("player-2", member_pid, "李四")],
        formation: nil
      }

      conn = TeamCommand.run(build_conn(skilled_player(team)), %{"rest" => "form fanliangyi-dao"})

      assert_receive {:formation, "fanliangyi-dao"}
      assert output_text(conn) =~ "你将全队组成了「fanliangyi-dao」阵形"
    end
  end

  describe "swear 结义（命令层守卫，LPC swear.c）" do
    defp leader_team do
      team_with([
        member("player-1", self(), "张三"),
        member("player-2", spawn(fn -> Process.sleep(:infinity) end), "李四")
      ])
    end

    test "不在队伍：提示并不在队伍中" do
      conn = TeamCommand.run(build_conn(player(weiwang: 60000)), %{"rest" => "swear 日月神教"})
      assert output_text(conn) =~ "你现在并不在队伍中啊"
    end

    test "非队长：只有队伍的领袖才能发话" do
      leader_pid = spawn(fn -> Process.sleep(:infinity) end)

      team = %{
        id: "team_x",
        leader_pid: leader_pid,
        members: [member("player-2", leader_pid, "王五"), member("player-1", self(), "张三")],
        formation: nil
      }

      conn =
        TeamCommand.run(build_conn(player(team: team, weiwang: 60000)), %{
          "rest" => "swear 日月神教"
        })

      assert output_text(conn) =~ "只有队伍的领袖才能发话"

      Process.exit(leader_pid, :kill)
    end

    test "队伍只有自己：结什么义" do
      team = team_with([member("player-1", self(), "张三")])

      conn =
        TeamCommand.run(build_conn(player(team: team, weiwang: 60000)), %{"rest" => "swear 日月神教"})

      # 命令层放行，房间层校验人数；此处仅确认命令层不误拦威望足够的队长
      assert [%Event{topic: "team_swear/start"}] = conn.events
    end

    test "威望 <1000：无籍籍之名" do
      conn =
        TeamCommand.run(build_conn(player(team: leader_team(), weiwang: 500)), %{
          "rest" => "swear 日月神教"
        })

      assert output_text(conn) =~ "无籍籍之名"
    end

    test "威望 <10000：名望还不够振臂一呼" do
      conn =
        TeamCommand.run(build_conn(player(team: leader_team(), weiwang: 5000)), %{
          "rest" => "swear 日月神教"
        })

      assert output_text(conn) =~ "还不够振臂一呼"
    end

    test "威望 <20000：算是有些名头了可惜还是不够" do
      conn =
        TeamCommand.run(build_conn(player(team: leader_team(), weiwang: 15000)), %{
          "rest" => "swear 日月神教"
        })

      assert output_text(conn) =~ "可惜还是不够"
    end

    test "威望 <50000：再努力提升威望" do
      conn =
        TeamCommand.run(build_conn(player(team: leader_team(), weiwang: 30000)), %{
          "rest" => "swear 日月神教"
        })

      assert output_text(conn) =~ "能够聚义结盟的日子也不远了"
    end

    test "名字太短（1 汉字 = 2 字节）：太短了" do
      conn =
        TeamCommand.run(build_conn(player(team: leader_team(), weiwang: 60000)), %{
          "rest" => "swear 日"
        })

      assert output_text(conn) =~ "你这个名字太短了"
    end

    test "名字太长（7 汉字 = 14 字节）：太长了" do
      conn =
        TeamCommand.run(build_conn(player(team: leader_team(), weiwang: 60000)), %{
          "rest" => "swear 日月神教天地玄黄"
        })

      assert output_text(conn) =~ "你这个名字太长了"
    end

    test "名字非全中文：请你用中文起名字" do
      conn =
        TeamCommand.run(build_conn(player(team: leader_team(), weiwang: 60000)), %{
          "rest" => "swear 日月abc"
        })

      assert output_text(conn) =~ "请你用中文起名字"
    end

    test "重复倡议：你正倡议大家结义呢" do
      pending = %{member: [], name: "日月神教", accept: []}

      conn =
        TeamCommand.run(
          build_conn(player(team: leader_team(), weiwang: 60000, team_swear_pending: pending)),
          %{"rest" => "swear 日月神教"}
        )

      assert output_text(conn) =~ "你正倡议大家结义呢"
    end

    test "team_doing 冲突：等目前提议结束" do
      conn =
        TeamCommand.run(
          build_conn(player(team: leader_team(), weiwang: 60000, team_doing: "form")),
          %{"rest" => "swear 日月神教"}
        )

      assert output_text(conn) =~ "你还是等目前队伍中的提议结束了再说吧"
    end

    test "cancel 无倡议：并没有倡议大家结义" do
      conn = TeamCommand.run(build_conn(player(team: leader_team())), %{"rest" => "swear cancel"})
      assert output_text(conn) =~ "你现在并没有倡议大家结义啊"
    end

    test "cancel 有倡议：取消念头并清 team_doing" do
      pending = %{member: [], name: "日月神教", accept: []}

      conn =
        TeamCommand.run(
          build_conn(
            player(team: leader_team(), team_swear_pending: pending, team_doing: "swear")
          ),
          %{"rest" => "swear cancel"}
        )

      assert output_text(conn) =~ "你取消和大家结义的念头"
      updated = conn.private.update_character || conn.character
      assert PlayerMeta.get_temp(updated.meta, "pending/team_swear") == nil
      assert PlayerMeta.get_temp(updated.meta, "pending/team_doing") == nil
    end

    test "威望足够且名字合法：发 team_swear/start 事件带成员与 phase" do
      conn =
        TeamCommand.run(build_conn(player(team: leader_team(), weiwang: 50000)), %{
          "rest" => "swear 日月神教"
        })

      assert [
               %Event{
                 topic: "team_swear/start",
                 data: %{phase: "start", name: "日月神教", members: members}
               }
             ] = conn.events

      assert length(members) == 2
      assert conn.assigns[:prompt] == false
    end
  end
end
