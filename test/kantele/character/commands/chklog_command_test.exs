defmodule Kantele.Character.ChklogCommandTest do
  @moduledoc """
  `chklog` 指令测试：验证路由解析、管理员权限门控、日志文件存在/不存在处理。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.ChklogCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @tmp_logfile "/tmp/chklog_test_ex.log"

  defp arch() do
    vitals = %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000}

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      mapped: %{},
      combat_exp: 0,
      score: 0,
      weiwang: 0
    }

    %Kalevala.Character{
      id: "arch-1",
      name: "大巫师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 5},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{}
      }
    }
  end

  defp wizard() do
    vitals = %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000}

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      mapped: %{},
      combat_exp: 0,
      score: 0,
      weiwang: 0
    }

    %Kalevala.Character{
      id: "wiz-1",
      name: "巫师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 1},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{}
      }
    }
  end

  defp mortal() do
    vitals = %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000}

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      mapped: %{},
      combat_exp: 0,
      score: 0,
      weiwang: 0
    }

    %Kalevala.Character{
      id: "mortal-1",
      name: "凡人",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{}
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

  setup do
    :ok = File.write(@tmp_logfile, "test log content\n")
    on_exit(fn -> File.rm(@tmp_logfile) end)
    :ok
  end

  describe "chklog 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("chklog")
      assert parsed.module == ChklogCommand
    end

    test "管理员无参数，默认 logfile 不存在提示" do
      conn = ChklogCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "文件不存在"
      assert text =~ "log/log"
    end

    test "管理员指定不存在的日志文件" do
      conn = ChklogCommand.run(build_conn(arch()), %{"arg" => "/nonexistent/path.log"})
      text = output_text(conn)
      assert text =~ "文件不存在"
    end

    test "管理员指定存在的日志文件，输出占位说明" do
      conn = ChklogCommand.run(build_conn(arch()), %{"arg" => @tmp_logfile})
      text = output_text(conn)
      assert text =~ "开始检查日志文件"
      assert text =~ @tmp_logfile
      assert text =~ "EX 暂无 chklog 日志检查"
      assert text =~ "等价占位"
    end

    test "wiz_level<4 的巫师被拒绝" do
      conn = ChklogCommand.run(build_conn(wizard()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = ChklogCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
