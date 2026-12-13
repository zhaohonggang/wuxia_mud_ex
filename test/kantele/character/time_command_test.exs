defmodule Kantele.Character.TimeCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.TimeCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000)
    }

    stats = %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      weiwang: Keyword.get(opts, :weiwang, 0)
    }

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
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

  describe "time 命令" do
    @dragonboat_20260619 1_781_798_400

    test "无参：运行时长 + 游戏/北京时间 + 农历 + 未来七天预告" do
      conn = TimeCommand.run(build_conn(player()), %{now: @dragonboat_20260619})
      text = output_text(conn)

      assert text =~ "已运行："
      assert text =~ "现在 游戏 时间是："
      assert text =~ "现在 北京 时间是："
      assert text =~ "现在 农历 日期是：黄帝历"
      assert text =~ "五月五日甲子 端午节"
      assert text =~ "后天是" or text =~ "明天是"
    end

    test "带参：公历 → 黄帝历换算（LPC time 1999-12-31）" do
      conn = TimeCommand.run(build_conn(player()), %{"arg" => "1999-12-31"})
      text = output_text(conn)

      assert text =~ "换算的日期 黄帝历"
      assert text =~ "十一月二十四"
    end

    test "节日表与星期口径：2026-01-01 元旦" do
      conn = TimeCommand.run(build_conn(player()), %{now: 1_767_240_000})
      text = output_text(conn)

      assert text =~ "元旦"
      assert text =~ "星期四"
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("time")
      assert parsed.module == TimeCommand
    end
  end
end
