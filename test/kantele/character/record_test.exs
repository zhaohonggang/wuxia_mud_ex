defmodule Kantele.Character.RecordTest do
  @moduledoc """
  #7 R1/R2：`record` 命令与真实计数器接入。

  逐项对齐 LPC `cmds/usr/record.c` 的字段、文案、色码、分隔线、列宽、
  缺省回落、女性行、丐帮分支、`state/go * 5`，以及巫师/未出生权限门。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.{Commands, PlayerMeta, Record, RecordCommand, Stats, Vitals}

  # ---- 角色构建 ----

  defp player(opts \\ []) do
    born = Keyword.get(opts, :born, "扬州人氏")

    env =
      Keyword.get(opts, :env, %{})
      |> Map.put(:born, born)

    quest_count = Keyword.get(opts, :quest_count, 0)
    mirror_count = Keyword.get(opts, :mirror_count, 0)

    stats =
      %Stats{str: 10, int: 10, con: 10, dex: 10}
      |> Map.put(:mirror_count, mirror_count)

    %Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:record:room"),
      attributes: Keyword.get(opts, :attributes, %{"wiz_level" => 0}),
      meta: %PlayerMeta{
        env: env,
        stats: stats,
        marks: Keyword.get(opts, :marks, %{}),
        quests: %{quest_count: quest_count},
        family: Keyword.get(opts, :family, nil),
        vitals: %Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100}
      }
    }
  end

  defp wizard(opts \\ []), do: player(Keyword.merge([attributes: %{"wiz_level" => 1}], opts))

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  # ---- R1 路由与权限 ----

  describe "record 命令路由" do
    test "routes: record 带/不带参数都命中 RecordCommand" do
      assert {:ok, parsed} = Commands.parse("record")
      assert parsed.module == RecordCommand

      assert {:ok, parsed} = Commands.parse("record 李四")
      assert parsed.module == RecordCommand
      assert Map.get(parsed.params, "name") == "李四"
    end
  end

  describe "权限门与分支文案" do
    test "无参看自己：抬头为「你」" do
      conn = build_conn(player()) |> RecordCommand.run(%{})
      text = output_text(conn)
      assert String.starts_with?(text, "你的游戏记录如下：\n")
      assert String.contains?(text, "……更多游戏记录完善中……")
    end

    test "未出生：拒绝文案" do
      conn = build_conn(player(born: nil)) |> RecordCommand.run(%{})
      assert output_text(conn) == "还没有出生呐，察看什么？\n"
    end

    test "非巫师看他人：只有天神能察看别人的状态" do
      conn = build_conn(player()) |> RecordCommand.run(%{"name" => "李四"})
      assert output_text(conn) == "只有天神能察看别人的状态。\n"
    end

    test "巫师看不存在的目标：你要察看谁的状态？" do
      conn = build_conn(wizard()) |> RecordCommand.run(%{"name" => "查无此人"})
      assert output_text(conn) == "你要察看谁的状态？\n"
    end
  end

  # ---- R2 真实计数器 ----

  describe "已有计数器接入（真实数据）" do
    test "birthgift/* 从 meta.env 计数" do
      character = player(env: %{"birthgift/20" => 1, "birthgift/25" => 1, "birthgift/30" => 1})
      text = Record.build(character, character, true)

      assert String.contains?(text, "生日礼物领取次数：3 次")
    end

    test "state/pray 从 meta.env 读取" do
      values = Record.values(player(env: %{"state/pray" => 7}))
      assert values.pray == 7
    end

    test "mark/*  Job 计数从 meta.marks 读取（含 job_cook 历史键名）" do
      values =
        Record.values(
          player(
            marks: %{
              "mark/job_smith" => 11,
              "mark/job_copy" => 22,
              "mark/job_sew" => 33,
              "job_cook" => 44,
              "mark/job_peiyao" => 55,
              "mark/guofu_job" => 66
            }
          )
        )

      assert values.job_smith == 11
      assert values.job_copy == 22
      assert values.job_sew == 33
      assert values.job_cook == 44
      assert values.job_peiyao == 55
      assert values.guofu_job == 66
    end

    test "state/quest 缺省回落到 stats.quest_count；显式 state/quest 优先" do
      assert Record.values(player(quest_count: 9)).quest == 9
      assert Record.values(player(quest_count: 9, marks: %{"state/quest" => 3})).quest == 3
    end

    test "state/mirror 缺省回落到 stats.mirror_count" do
      assert Record.values(player(mirror_count: 4)).mirror == 4
      assert Record.values(player(mirror_count: 4, marks: %{"state/mirror" => 2})).mirror == 2
    end

    test "state/challenge[_win] 从 meta.marks 读取" do
      values = Record.values(player(marks: %{"state/challenge" => 5, "state/challenge_win" => 3}))

      assert values.challenge == 5
      assert values.challenge_win == 3
    end

    test "thief 从 character.attributes 读取" do
      assert Record.values(player(attributes: %{"thief" => 12})).thief == 12
    end

    test "over_quest/liandan_quest 从 meta.env 读取" do
      assert Record.values(player(env: %{"over_quest/liandan_quest" => 8})).liandan_quest == 8
    end

    test "所有计数器缺省为 0" do
      values = Record.values(player())

      for key <- [
            :pray,
            :job_smith,
            :job_copy,
            :job_sew,
            :job_cook,
            :job_peiyao,
            :job_zhonghua,
            :guofu_job,
            :job_mine1,
            :job_transit1,
            :job_mine2,
            :job_transit2,
            :quest,
            :mirror,
            :challenge,
            :challenge_win,
            :pk,
            :pk_win,
            :puzzle,
            :fish,
            :hunt,
            :zhenjiu,
            :liandan_quest,
            :thief,
            :sleep,
            :go,
            :beg
          ] do
        assert Map.get(values, key) == 0, "#{key} 应为 0"
      end
    end
  end

  # ---- 输出格式逐行对齐 ----

  describe "LPC 输出格式" do
    test "分隔线色码逐字对齐 HIC≡HIY----HIC≡NOR" do
      text = Record.build(player(), player(), true)
      hic = "\e[1;36m"
      hiy = "\e[1;33m"
      nor = "\e[0m"
      sep = hic <> "≡" <> hiy <> String.duplicate("-", 64) <> hic <> "≡\n" <> nor
      assert text =~ sep
      assert length(String.split(text, sep)) == 3
    end

    test "HIW 色码：" do
      assert Record.build(player(), player(), true) =~ "\e[1;37m 生日礼物领取次数：0 次\n"
    end

    test "state/go * 5（移动距离）" do
      values = Record.values(player(marks: %{"state/go" => 20}))
      assert values.go * 5 == 100
      assert Record.build(player(marks: %{"state/go" => 20}), player(), true) =~ "移动距离：100 米"
    end

    test "女性多两列（裁缝/炒菜）" do
      male = Record.build(player(), player(), true)
      female = Record.build(player(env: %{:gender => "女性"}), player(), true)
      refute String.contains?(male, "裁缝次数")
      assert String.contains?(female, "裁缝次数：0 次")
      assert String.contains?(female, "炒菜次数：0 次")
    end

    test "丐帮查看者多一行乞讨成功次数" do
      beggar_family = %{name: "丐帮"}
      plain = Record.build(player(), player(), true)
      with_beggar = Record.build(player(), player(family: beggar_family), true)
      refute String.contains?(plain, "乞讨成功次数")
      assert String.contains?(with_beggar, "乞讨成功次数：0 次")
    end

    test "女丐帮：裁缝行 + 乞讨行同时出现" do
      text =
        Record.build(
          player(env: %{:gender => "女性"}, marks: %{"state/beg" => 9}),
          player(family: %{name: "丐帮"}),
          true
        )

      assert String.contains?(text, "裁缝次数：0 次")
      assert String.contains?(text, "乞讨成功次数：9 次")
    end
  end

  describe "R4 未建模计数器清单（不静默显示真实数据）" do
    test "unmodeled 列出所有无行为侧写入的键" do
      for key <- [
            "job_zhonghua",
            "job_mine1",
            "job_transit1",
            "job_mine2",
            "job_transit2",
            "pk",
            "pk_win",
            "puzzle",
            "fish",
            "zhenjiu",
            "liandan_quest",
            "go"
          ] do
        assert key in Record.unmodeled()
      end
    end
  end
end
