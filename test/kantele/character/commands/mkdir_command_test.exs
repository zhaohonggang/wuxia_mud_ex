defmodule Kantele.Character.MkdirCommandTest do
  @moduledoc """
  `mkdir` 指令测试：验证路由解析、巫师权限门控、目录创建。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.MkdirCommand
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

  describe "mkdir 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("mkdir")
      assert parsed.module == MkdirCommand
    end

    test "巫师创建目录" do
      tmp = Path.join([File.cwd!(), "tmp", "mkdir_test_#{:os.system_time(:second)}"])
      conn = MkdirCommand.run(build_conn(wizard()), %{"arg" => tmp})
      text = output_text(conn)
      assert text =~ "Ok."
      File.rm_rf(tmp)
    end

    test "无参数提示格式" do
      conn = MkdirCommand.run(build_conn(wizard()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：mkdir"
    end

    test "凡人被拒绝" do
      conn = MkdirCommand.run(build_conn(mortal()), %{"arg" => "some_dir"})
      text = output_text(conn)
      assert text =~ "你没有巫师的权限"
    end
  end
end
