defmodule Kantele.Character.MvCommandTest do
  @moduledoc """
  `mv` 指令测试：验证路由解析、巫师权限门控、文件重命名。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.MvCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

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

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: "wiz-1",
      name: "巫师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 1},
      meta: %PlayerMeta{vitals: vitals, stats: stats, combat: combat}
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

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: "mortal-1",
      name: "凡人",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{vitals: vitals, stats: stats, combat: combat}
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

  describe "mv 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("mv")
      assert parsed.module == MvCommand
    end

    test "巫师重命名文件" do
      tmp_dir = File.cwd!() <> "/tmp"
      src = Path.join([tmp_dir, "mv_src_#{:os.system_time(:second)}.txt"])
      dst = Path.join([tmp_dir, "mv_dst_#{:os.system_time(:second)}.txt"])
      File.write!(src, "test content\n")

      conn = MvCommand.run(build_conn(wizard()), %{"arg" => src <> " " <> dst})
      text = output_text(conn)
      assert text =~ "Ok."

      File.rm_rf(dst)
    end

    test "无参数提示格式" do
      conn = MvCommand.run(build_conn(wizard()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：mv"
    end

    test "凡人被拒绝" do
      conn = MvCommand.run(build_conn(mortal()), %{"arg" => "a b"})
      text = output_text(conn)
      assert text =~ "你没有巫师的权限"
    end

    test "源文件不存在报错" do
      conn = MvCommand.run(build_conn(wizard()), %{"arg" => "/nonexistent/src /tmp/dst"})
      text = output_text(conn)
      assert text =~ "源文件名字错误"
    end
  end
end
