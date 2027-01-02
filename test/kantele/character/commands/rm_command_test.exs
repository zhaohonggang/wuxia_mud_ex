defmodule Kantele.Character.RmCommandTest do
  @moduledoc """
  `rm` 指令测试：验证路由解析、巫师权限门控、文件删除。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.RmCommand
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

  describe "rm 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("rm")
      assert parsed.module == RmCommand
    end

    test "巫师删除临时文件" do
      tmp = Path.join([File.cwd!(), "tmp", "rm_test_#{:os.system_time(:second)}.txt"])
      File.write!(tmp, "test content\n")
      conn = RmCommand.run(build_conn(wizard()), %{"arg" => tmp})
      text = output_text(conn)
      assert text =~ "成功的删除了"
    end

    test "无参数提示格式" do
      conn = RmCommand.run(build_conn(wizard()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：rm"
    end

    test "凡人被拒绝" do
      conn = RmCommand.run(build_conn(mortal()), %{"arg" => "some_file.txt"})
      text = output_text(conn)
      assert text =~ "你没有巫师的权限"
    end

    test "不存在的文件报错" do
      conn = RmCommand.run(build_conn(wizard()), %{"arg" => "/nonexistent/file.xyz"})
      text = output_text(conn)
      assert text =~ "没有这个文件"
    end
  end
end
