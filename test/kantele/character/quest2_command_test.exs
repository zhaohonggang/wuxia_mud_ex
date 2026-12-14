defmodule Kantele.Character.Quest2CommandTest do
  @moduledoc """
  `quest2` 任务日志定向测试（对应 LPC cmds/usr/quest2.c）。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.{Combat, PlayerMeta, Quest2Command, Stats, Vitals}
  alias Kantele.Quest
  alias Kantele.Quest.Static

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      attributes: %{"wiz_level" => Keyword.get(opts, :wiz_level, 0)},
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: Stats.new(),
        combat: Combat.new(),
        quests: Quest.new()
      }
    }
  end

  defp quest_player(quests, opts \\ []) do
    character = player(opts)
    %{character | meta: PlayerMeta.put_quests(character.meta, quests)}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp updated_meta(conn), do: (conn.private.update_character || conn.character).meta

  test "无任务时仍输出 LPC 空任务框" do
    conn = Quest2Command.run(build_conn(player()), %{})

    assert output_text(conn) =~ "╭════════════════════════════════════════════════════════════╮"
    assert output_text(conn) =~ "0/40"
    assert output_text(conn) =~ "编号  等级  任务"
  end

  test "列出在办任务时使用静态任务名与等级" do
    {:ok, q} = Quest.set_todo(Quest.new(), %{file: "_1_mao18.c"})
    {:ok, q} = Quest.set_todo(q, %{file: "_2_demon.c"})
    conn = Quest2Command.run(build_conn(quest_player(q)), %{})

    assert output_text(conn) =~ "茅十八的友谊"
    assert output_text(conn) =~ "幻境心魔"
    assert output_text(conn) =~ "2/40"
    assert output_text(conn) =~ "║  1    50"
  end

  test "静态任务详情显示 LPC 说明、击杀/物品进度与奖励" do
    spec = %{
      file: "_1_mao18.c",
      kill: Map.keys(Static.kill("_1_mao18.c")),
      item: Map.keys(Static.item("_1_mao18.c"))
    }

    {:ok, q} = Quest.set_todo(Quest.new(), spec)
    {:ok, q} = Quest.add_killed(q, spec, "city:shisong", 1)
    {:ok, q} = Quest.add_item(q, spec, "clone_lib:heilongbian", 1)

    conn = Quest2Command.run(build_conn(quest_player(q)), %{"arg" => "1"})
    text = output_text(conn)

    assert text =~ "茅十八的友谊"
    assert text =~ "杀掉官府巡捕首领史松，取得黑龙鞭。"
    assert text =~ "已殺死："
    assert text =~ "史松(city:shisong)： 1/1"
    assert text =~ "已取得："
    assert text =~ "黑龙鞭(clone_lib:heilongbian)： 1/1"
    assert text =~ " - 技能：武虎断门刀"
  end

  test "放弃任务使用静态任务名" do
    {:ok, q} = Quest.set_todo(Quest.new(), %{file: "_0_tutorial1.c"})
    {:ok, q} = Quest.set_todo(q, %{file: "_1_mao18.c"})

    conn = Quest2Command.run(build_conn(quest_player(q)), %{"arg" => "2 -d"})

    assert output_text(conn) =~ "你放弃了 茅十八的友谊 任务。"
    refute Quest.get_todo_list(updated_meta(conn).quests) |> Map.has_key?("_1_mao18.c")
    assert Quest.get_todo_list(updated_meta(conn).quests) |> Map.has_key?("_0_tutorial1.c")
  end

  test "不可放弃任务按 LPC 原文拒绝" do
    {:ok, q} = Quest.set_todo(Quest.new(), %{file: "_2_demon.c"})

    conn = Quest2Command.run(build_conn(quest_player(q)), %{"arg" => "1 -d"})

    assert output_text(conn) =~ "任务 幻境心魔 不可放弃。"
    assert Quest.get_todo_list(updated_meta(conn).quests) |> Map.has_key?("_2_demon.c")
  end

  test "已解决列表按 LPC 标记可重复任务" do
    {:ok, q} = Quest.set_solved(Quest.new(), %{file: "_0_tutorial1.c"})
    {:ok, q} = Quest.set_solved(q, %{file: "_2_demon.c"})

    conn = Quest2Command.run(build_conn(quest_player(q)), %{"arg" => "-s"})
    text = output_text(conn)

    assert text =~ "已完成的任务列表"
    assert text =~ "第一份工作"
    assert text =~ "*  2   100"
  end

  test "已解决详情显示静态说明与奖励" do
    {:ok, q} = Quest.set_solved(Quest.new(), %{file: "_0_tutorial1.c"})

    conn = Quest2Command.run(build_conn(quest_player(q)), %{"arg" => "1 -s"})

    assert output_text(conn) =~ "第一份工作"
    assert output_text(conn) =~ "帮铁匠打铁20次"
    assert output_text(conn) =~ " - 江湖阅历：10+"
  end

  test "巫师可查看他人列表与详情" do
    {:ok, q} = Quest.set_todo(Quest.new(), %{file: "_0_tutorial1.c"})
    other = quest_player(q, id: "player-2", name: "李四")

    conn =
      build_conn(player(wiz_level: 1))
      |> Map.update!(:private, &Map.put(&1, :quest2_players, [other]))

    list_conn = Quest2Command.run(conn, %{"arg" => "李四"})
    assert output_text(list_conn) =~ "第一份工作"

    detail_conn = Quest2Command.run(conn, %{"arg" => "李四 1"})
    assert output_text(detail_conn) =~ "第一份工作 _0_tutorial1.c"
  end

  test "非巫师查玩家名返回参数错误" do
    conn = Quest2Command.run(build_conn(player()), %{"arg" => "李四"})

    assert output_text(conn) == "你要查哪一個编号的任务？\n"
  end

  test "quest2 路由解析" do
    {:ok, parsed} = Kantele.Character.Commands.parse("quest2")
    assert parsed.module == Kantele.Character.Quest2Command

    {:ok, parsed} = Kantele.Character.Commands.parse("任务日志")
    assert parsed.module == Kantele.Character.Quest2Command
  end
end
