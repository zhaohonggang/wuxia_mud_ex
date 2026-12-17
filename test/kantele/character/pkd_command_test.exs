defmodule Kantele.Character.PkdCommandTest do
  # 与 SignTest 共用全局 PK_D ETS 表，串行执行避免互相串扰。
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.PkdCommand
  alias Kantele.Character.Pkd
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2_000),
      jingli: Keyword.get(opts, :jingli, 2_000),
      neili: Keyword.get(opts, :neili, 9_000),
      max_neili: Keyword.get(opts, :max_neili, 10_000),
      max_jingli: Keyword.get(opts, :max_jingli, 2_000),
      qi: Keyword.get(opts, :qi, 5_000),
      max_qi: Keyword.get(opts, :max_qi, 5_000)
    }

    stats = %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :exp, Keyword.get(opts, :combat_exp, 15_000)),
      score: Keyword.get(opts, :score, 0),
      weiwang: Keyword.get(opts, :weiwang, 0)
    }

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "pk:entry",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat
      }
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

  defp reset_pkd() do
    Pkd.ensure!()
    :ets.delete(:kantele_pkd, :kantele_pkd)
    :ets.insert(:kantele_pkd, {:kantele_pkd, %{state: :none, competitors: %{}}})
  end

  describe "pkd 命令（LPC cmds/usr/pkd.c）" do
    test "报名期拒绝查询" do
      reset_pkd()
      Pkd.set_state(:ready)
      conn = PkdCommand.run(build_conn(player()), %{})

      assert output_text(conn) == "现在正在报名呢，等会儿再说。\n"
    end

    test "无参赛者：非比赛态 / 比赛态两种文案" do
      reset_pkd()
      assert output_text(PkdCommand.run(build_conn(player()), %{})) == "现在屠人场内并没有什么人。\n"

      reset_pkd()
      Pkd.set_state(:starting)

      assert output_text(PkdCommand.run(build_conn(player()), %{})) ==
               "无法和 PK DAEMON 进行正常的联系。\n"
    end

    test "只有自己：报告唯一参赛者" do
      reset_pkd()
      Pkd.set_state(:starting)
      p = player(id: "self")

      :ets.insert(
        :kantele_pkd,
        {:kantele_pkd,
         Pkd.read_state()
         |> Map.put(:competitors, %{
           "self" => %{id: "self", name: "张三", combat_exp: 15_000}
         })}
      )

      assert output_text(PkdCommand.run(build_conn(p), %{})) == "现在屠人场中只有你一个人了。\n"
    end

    test "列出其它参赛者：中文数词 + 四人一行" do
      reset_pkd()
      p = player(id: "self")

      competitors =
        ["甲", "乙", "丙", "丁", "戊"]
        |> Enum.with_index()
        |> Enum.into(%{}, fn {name, index} ->
          {name, %{id: "p#{index}", name: name, combat_exp: 15_000}}
        end)

      :ets.insert(
        :kantele_pkd,
        {:kantele_pkd, Pkd.read_state() |> Map.put(:competitors, competitors)}
      )

      text = output_text(PkdCommand.run(build_conn(p), %{}))

      assert text =~ "除了你还剩下五人，他们是："
      assert text =~ "甲(p0)"
      assert text =~ "戊(p4)"

      assert String.contains?(
               text,
               "≡----------------------------------------------------------------------≡"
             )
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("pkd")
      assert parsed.module == PkdCommand
    end

    test "join 成功（EX 扩展报名捷径）" do
      reset_pkd()
      Pkd.set_state(:ready)
      p = player(exp: 200_000)
      conn = PkdCommand.run(build_conn(p), %{"rest" => "join"})

      assert output_text(conn) =~ "已成功报名屠人大赛"
      competitors = Pkd.query_all_competitor()
      assert length(competitors) == 1
      assert hd(competitors).name == "张三"
    end

    test "join 被拒绝（state 不是 :ready）" do
      reset_pkd()
      Pkd.set_state(:none)
      p = player(exp: 200_000)
      conn = PkdCommand.run(build_conn(p), %{"rest" => "join"})

      assert output_text(conn) =~ "现在没要举行比赛啊？你跑来干什么？"
    end

    test "join 重复报名被拒绝" do
      reset_pkd()
      Pkd.set_state(:ready)
      p = player(exp: 200_000)

      assert output_text(PkdCommand.run(build_conn(p), %{"rest" => "join"})) =~ "已成功报名"
      assert output_text(PkdCommand.run(build_conn(p), %{"rest" => "join"})) =~ "已经报名过了"
    end

    test "quit 成功" do
      reset_pkd()
      Pkd.set_state(:ready)
      p = player(exp: 200_000)
      PkdCommand.run(build_conn(p), %{"rest" => "join"})
      assert length(Pkd.query_all_competitor()) == 1

      conn = PkdCommand.run(build_conn(p), %{"rest" => "quit"})
      assert output_text(conn) =~ "已退出屠人大赛报名"
      assert Pkd.query_all_competitor() == []
    end

    test "无效子命令提示格式" do
      reset_pkd()
      conn = PkdCommand.run(build_conn(player()), %{"rest" => "invalid_subcmd"})
      assert output_text(conn) =~ "指令格式"
    end
  end

  describe "Pkd daemon" do
    test "is_ready/is_pking 随 state 切换" do
      reset_pkd()
      refute Pkd.is_ready()
      refute Pkd.is_pking()

      Pkd.set_state(:ready)
      assert Pkd.is_ready()
      refute Pkd.is_pking()

      Pkd.set_state(:pking)
      refute Pkd.is_ready()
      assert Pkd.is_pking()
    end

    test "reject_join 返回 nil 在 :ready 态且经验在区间内" do
      reset_pkd()
      Pkd.set_state(:ready)
      p = player(exp: 200_000)
      assert Pkd.reject_join(p) == nil
    end

    test "reject_join 返回文案在非 :ready 态" do
      reset_pkd()
      Pkd.set_state(:none)
      p = player()
      assert Pkd.reject_join(p) =~ "现在没要举行比赛"
    end
  end
end
