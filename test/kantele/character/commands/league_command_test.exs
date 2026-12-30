defmodule Kantele.Character.LeagueCommandTest do
  @moduledoc """
  `league` 命令与 `league kill` 号召协同攻击命令测试。

  对齐 LPC cmds/usr/league.c 的全量门控与协同开战语义，
  涵盖 league 子命令 (?/set/top/hatred/add/kick/dismiss/out/grant/join/kill/info/member)
  与 league kill 的门控判定。

  由以下两个文件合并而成（模块名原冲突，已统一）：
  - test/kantele/character/commands/league_command_test.exs（保留，league kill 门控）
  - test/kantele/character/league_command_test.exs（迁入，league 子命令，后删除）
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.LeagueCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Communication
  alias Kantele.League
  alias Kalevala.Character

  # ---- 构造角色 ----

  defp vitals(opts \\ []) do
    %Kantele.Character.Vitals{
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000),
      jing: Keyword.get(opts, :jing, 2000),
      max_jing: Keyword.get(opts, :max_jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000)
    }
  end

  defp stats(opts \\ []) do
    %Kantele.Character.Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      weiwang: Keyword.get(opts, :weiwang, 0)
    }
  end

  defp league_meta(grant, leader_id) do
    %{
      league_name: "天龙帮",
      leader_id: leader_id,
      leader_name: "帮主",
      grant: grant,
      set: %{no_kill: 0, weiwang: 0, follow: 0}
    }
  end

  defp player_meta(league) do
    %PlayerMeta{
      vitals: vitals(),
      stats: stats(),
      combat: nil,
      temp: %{},
      league: league
    }
  end

  defp player(opts \\ []) do
    league =
      Keyword.get(
        opts,
        :league,
        league_meta(Keyword.get(opts, :grant, 2), Keyword.get(opts, :leader_id, "leader-1"))
      )

    %Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      attributes: %{"wiz_level" => 0},
      inventory: [],
      meta: player_meta(league)
    }
  end

  defp target_character(opts \\ []) do
    %Character{
      id: Keyword.get(opts, :id, "target-1"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:room"),
      attributes: %{"wiz_level" => 0},
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals(),
        stats: stats(),
        combat: nil,
        temp: %{},
        league: Keyword.get(opts, :league, nil)
      }
    }
  end

  defp member_character(opts \\ []) do
    %Character{
      id: Keyword.get(opts, :id, "player-2"),
      name: Keyword.get(opts, :name, "王五"),
      pid: self(),
      room_id: "test:room",
      attributes: %{"wiz_level" => 0},
      inventory: [],
      meta: player_meta(league_meta(0, "leader-1"))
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

  defp conn_with_chars(conn, characters, room_flags \\ []) do
    private = Map.merge(conn.private, %{characters: characters, room_flags: room_flags})
    %{conn | private: private}
  end

  defp run_kill(conn, arg) do
    LeagueCommand.run(conn, %{"rest" => "kill " <> arg})
  end

  # =========================================================
  # league 子命令测试（迁入自 test/kantele/character/league_command_test.exs）
  # =========================================================

  describe "league 命令" do

    test "无帮派时 league 查看信息提示" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{})
      assert output_text(conn) =~ "你现在还没有和别人结义成盟呢"
    end

    test "league ? 帮助信息" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "?"})
      text = output_text(conn)
      assert text =~ "指令格式"
      assert text =~ "info"
      assert text =~ "hatred"
      assert text =~ "top"
    end

    test "league set 无参数显示当前设置" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-1",
            leader_name: "张三",
            grant: 0,
            set: %{no_kill: 0, weiwang: 50, follow: 1}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "set"})
      text = output_text(conn)
      assert text =~ "no_kill"
      assert text =~ "weiwang"
    end

    test "league set 修改设置" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-1",
            leader_name: "张三",
            grant: 0,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "set no_kill 1"})
      assert output_text(conn) =~ "OK"
    end

    test "league set 无效参数" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-1",
            leader_name: "张三",
            grant: 0,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "set invalid_param 1"})
      text = output_text(conn)
      assert text =~ "指令格式"
    end

    test "league top 排行（无帮派）" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "top"})
      text = output_text(conn)
      assert text =~ "排行"
    end

    test "league hatred 无帮派提示" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "hatred"})
      assert output_text(conn) =~ "你现在还没有和别人结义成盟呢"
    end

    test "league add 无帮派拒绝" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "add 某人"})
      assert output_text(conn) =~ "你现在还没有和任何人结义成盟呢"
    end

    test "league add 非领袖无权限" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-2",
            leader_name: "李四",
            grant: 0,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "add 某人"})
      assert output_text(conn) =~ "没有足够权限"
    end

    test "league kick 无帮派拒绝" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "kick 某人"})
      assert output_text(conn) =~ "你现在还没有和任何人结义成盟呢"
    end

    test "league kick 非领袖无权限" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-2",
            leader_name: "李四",
            grant: 1,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "kick player-3"})
      assert output_text(conn) =~ "没有足够权限开除成员"
    end

    test "league kick 自己踢自己" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-1",
            leader_name: "张三",
            grant: 0,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "kick player-1"})
      assert output_text(conn) =~ "自己踢自己"
    end

    test "league kick 踢领袖" do
      p =
        player(
          id: "player-3",
          league: %{
            league_name: "江湖帮",
            leader_id: "player-1",
            leader_name: "张三",
            grant: 3,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "kick player-1"})
      assert output_text(conn) =~ "连领袖都敢踢"
    end

    test "league dismiss 无帮派拒绝" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "dismiss"})
      assert output_text(conn) =~ "你现在还没有和任何人结义成盟呢"
    end

    test "league dismiss 非领袖拒绝" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-2",
            leader_name: "李四",
            grant: 0,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "dismiss"})
      assert output_text(conn) =~ "只有同盟领袖才能解散同盟"
    end

    test "league out 无帮派拒绝" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "out"})
      assert output_text(conn) =~ "你现在还没有和任何人结义成盟呢"
    end

    test "league out 第一次确认" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-1",
            leader_name: "张三",
            grant: 0,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "out"})
      assert output_text(conn) =~ "背弃"
      assert output_text(conn) =~ "再输入一次"
    end

    test "league grant 格式错误" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-1",
            leader_name: "张三",
            grant: 0,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "grant"})
      assert output_text(conn) =~ "指令格式"
    end

    test "league grant 非领袖拒绝" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-2",
            leader_name: "李四",
            grant: 0,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "grant player-3 1"})
      assert output_text(conn) =~ "只有同盟领袖才能使用该指令"
    end

    test "league join 无邀请" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "join"})
      assert output_text(conn) =~ "现在没有同盟邀请你加入"
    end

    test "league kill 无帮派" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "kill 某人"})
      assert output_text(conn) =~ "你现在还没有和任何人结义成盟呢"
    end

    test "league kill 非领袖无权限" do
      p =
        player(
          league: %{
            league_name: "江湖帮",
            leader_id: "player-2",
            leader_name: "李四",
            grant: 1,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "kill 某人"})
      assert output_text(conn) =~ "没有足够权限号召同盟成员"
    end

    test "league info 无帮派" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "info"})
      assert output_text(conn) =~ "你现在还没有和别人结义成盟呢"
    end

    test "league member 无帮派" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "member"})
      assert output_text(conn) =~ "你现在还没有加入任何一个同盟呢"
    end

    test "league 无效子命令" do
      conn = LeagueCommand.run(build_conn(player(league: nil)), %{"rest" => "invalid_cmd"})
      assert output_text(conn) =~ "无效的参数"
    end

    # ---- T7: 踢人 rumor 广播 (G6) ----

    test "league kick 成功开除离线成员（G6 代码路径）" do
      fname = "T7-踢人测试同盟"
      League.dismiss_league(fname)
      on_exit(fn -> League.dismiss_league(fname) end)

      assert :ok ==
               League.create_league(fname, 100, %{id: "kicker", pid: self()}, "kicker", "踢人者")

      assert :ok == League.add_member_into_league(fname, "target")

      p =
        player(
          id: "kicker",
          league: %{
            league_name: fname,
            leader_id: "kicker",
            leader_name: "踢人者",
            grant: 3,
            set: %{}
          }
        )

      conn = LeagueCommand.run(build_conn(p), %{"rest" => "kick target"})
      assert output_text(conn) =~ "你开除了target"
    end

    test "Communication.announce rumor 频道不崩溃" do
      result = Communication.announce("rumor", "测试踢人 rumor 广播。\n")
      assert result == :ok or result == {:error, :announce_failed}
    end
  end

  # =========================================================
  # league kill 门控与成功路径测试（保留自 test/kantele/character/commands/league_command_test.exs）
  # =========================================================

  describe "league kill 号召协同攻击" do

    # ---- 门控测试 ----

    test "没有同盟：提示未结义" do
      p = player(id: "p1", name: "张三", league: nil)
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "你现在还没有和任何人结义成盟呢。\n"
    end

    test "权限不足（grant<2）：提示无权限" do
      p = player(id: "p1", name: "张三", grant: 1)
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "你没有足够权限号召同盟成员参与战斗！\n"
    end

    test "房间 no_fight：提示不能战斗" do
      p = player(id: "p1", name: "张三")
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p], ["no_fight"])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "这里不能战斗。\n"
    end

    test "目标不在房间：提示你想攻击谁" do
      p = player(id: "p1", name: "张三")
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p])

      text = output_text(run_kill(conn, "不存在的人"))

      assert text =~ "你想攻击谁？\n"
    end

    test "目标是尸体：提示那不是活人" do
      p = player(id: "p1", name: "张三")
      tgt = target_character(id: "t1", name: "李四")
      # 注入死掉的目标
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p, %{tgt | status: "尸体：李四"}])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "看清楚了，那不是活人！\n"
    end

    test "领袖在房间：提示领袖未发话" do
      p = player(id: "p1", name: "张三", grant: 2)
      leader = player(id: "leader-1", name: "帮主", leader_id: "leader-1")
      tgt = target_character(id: "t1", name: "李四", league: %{league_name: "别帮"})
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p, leader, tgt])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "领袖都还没发话，你着什么急？\n"
    end

    test "同房间无其他可听号召成员：提示没人能听号召" do
      p = player(id: "p1", name: "张三", grant: 2)
      tgt = target_character(id: "t1", name: "李四", league: %{league_name: "别帮"})
      # 只有 caller 和 target，过滤掉 target 后只剩 caller -> length <= 1
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p, tgt])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "目前没有人能听你号召！\n"
    end

    test "目标是自己：提示不可自杀" do
      p = player(id: "p1", name: "张三", grant: 2)
      m2 = member_character(id: "p2", name: "王五")
      m3 = member_character(id: "p3", name: "赵六")

      # 3 位同盟成员在房间，过滤掉自己后仍剩 2 人，门槛通过，进而命中自杀判定
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p, m2, m3])

      text = output_text(run_kill(conn, "张三"))

      assert text =~ "什么？你要自杀也不要叫别人啊！\n"
    end

    test "目标是同盟成员：提示不可攻击同盟" do
      p = player(id: "p1", name: "张三", grant: 2)
      m2 = member_character(id: "p2", name: "王五")
      tgt = target_character(id: "t1", name: "李四", league: league_meta(0, "leader-1"))
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p, m2, tgt])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "你想攻击你自己同盟成员？好像没人会听你的话。\n"
    end

    # ---- 成功路径 ----

    test "号召成功：广播并输出确认文案" do
      p = player(id: "p1", name: "张三", grant: 2)
      m2 = member_character(id: "p2", name: "王五")
      tgt = target_character(id: "t1", name: "李四", league: %{league_name: "别帮"})
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p, m2, tgt])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "你振臂一呼：「天龙帮」的兄弟们，一起对付李四！\n"
    end

    test "号召成功：target 不在同一房间不被发现" do
      p = player(id: "p1", name: "张三", grant: 2)
      m2 = member_character(id: "p2", name: "王五")
      # target 在另一个房间，不应被 room_characters 发现
      tgt = %{target_character(id: "t1", name: "李四") | room_id: "other:room"}
      conn = build_conn(p)
      conn = conn_with_chars(conn, [p, m2, tgt])

      text = output_text(run_kill(conn, "李四"))

      assert text =~ "你想攻击谁？\n"
    end
  end
end
