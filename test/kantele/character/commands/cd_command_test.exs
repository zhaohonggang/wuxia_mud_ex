defmodule Kantele.Character.CdCommandTest do
  @moduledoc """
  `cd` 指令测试：验证路由解析、巫师权限门控、目录变更。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.CdCommand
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

  describe "cd 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("cd")
      assert parsed.module == CdCommand
    end

    test "巫师变更目录" do
      conn = CdCommand.run(build_conn(wizard()), %{"arg" => "lib"})
      text = output_text(conn)
      assert text =~ "当前目录变更为："
    end

    test "凡人被拒绝" do
      conn = CdCommand.run(build_conn(mortal()), %{"arg" => "lib"})
      text = output_text(conn)
      assert text =~ "你没有巫师的权限"
    end

    test "不存在的目录报错" do
      conn = CdCommand.run(build_conn(wizard()), %{"arg" => "/nonexistent/path/xyz"})
      text = output_text(conn)
      assert text =~ "没有这个目录"
    end
  end
end
