defmodule Kantele.Character.LeagueCommandTest do
  @moduledoc """
  `league kill` 号召协同攻击命令测试。

  对齐 LPC cmds/usr/league.c `league_kill` 的全量门控与协同开战语义。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.LeagueCommand
  alias Kantele.Character.PlayerMeta
  alias Kalevala.Character

  # ---- 构造角色 ----

  defp vitals, do: %Kantele.Character.Vitals{qi: 5000, max_qi: 5000, jing: 2000, max_jing: 2000}

  defp stats, do: %Kantele.Character.Stats{str: 20, dex: 20, combat_exp: 0}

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

  defp player(opts) do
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

  defp target_character(opts) do
    %Character{
      id: Keyword.get(opts, :id, "target-1"),
      name: Keyword.get(opts, :name, "李四"),
      pid: self(),
      room_id: "test:room",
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

  defp member_character(opts) do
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
