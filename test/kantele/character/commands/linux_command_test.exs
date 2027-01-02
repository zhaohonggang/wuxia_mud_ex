defmodule Kantele.Character.LinuxCommandTest do
  @moduledoc """
  `linux` 指令测试：验证路由解析、路径处理、目录存在性。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.LinuxCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @tmp_dir "/tmp/linux_test_dir"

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
    :ok = File.mkdir_p(@tmp_dir)
    on_exit(fn -> File.rm_rf(@tmp_dir) end)
    :ok
  end

  describe "linux 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("linux")
      assert parsed.module == LinuxCommand
    end

    test "无参数输出占位说明" do
      conn = LinuxCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：linux <路径>"
      assert text =~ "批量档案转换中，请稍候"
      assert text =~ "EX 暂无 linux 格式转换系统"
    end

    test "存在的目录输出转换占位" do
      conn = LinuxCommand.run(build_conn(mortal()), %{"arg" => @tmp_dir})
      text = output_text(conn)
      assert text =~ "批量档案转换中，请稍候"
      assert text =~ "开始转换目录"
      assert text =~ @tmp_dir
      assert text =~ "EX 暂无 linux 格式转换系统"
    end

    test "不存在的目录提示" do
      conn = LinuxCommand.run(build_conn(mortal()), %{"arg" => "/nonexistent/path"})
      text = output_text(conn)
      assert text =~ "没有/nonexistent/path这个目录"
    end
  end
end
