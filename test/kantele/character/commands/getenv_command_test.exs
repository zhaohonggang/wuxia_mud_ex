defmodule Kantele.Character.GetenvCommandTest do
  @moduledoc """
  `getenv` 指令测试：验证路由解析、环境变量显示、空环境变量提示。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.GetenvCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp with_env() do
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
      id: "env-1",
      name: "测试者",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{"ansicolor" => "1", "brief" => "0", "autogold" => "1"}
      }
    }
  end

  defp without_env() do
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
      id: "noenv-1",
      name: "新手",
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

  describe "getenv 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("getenv")
      assert parsed.module == GetenvCommand
    end

    test "显示环境变量列表" do
      conn = GetenvCommand.run(build_conn(with_env()), %{})
      text = output_text(conn)
      assert text =~ "您目前的环境变量："
      assert text =~ "ansicolor = 1"
      assert text =~ "autogold = 1"
      assert text =~ "brief = 0"
    end

    test "环境变量按键名排序" do
      conn = GetenvCommand.run(build_conn(with_env()), %{})
      text = output_text(conn)
      # ansicolor, autogold, brief 按字母顺序，每行前有 2 个空格缩进
      assert String.contains?(text, "  ansicolor = 1\n  autogold = 1\n  brief = 0")
    end

    test "无环境变量时提示未设置" do
      conn = GetenvCommand.run(build_conn(without_env()), %{})
      text = output_text(conn)
      assert text =~ "您目前没有设置任何环境变量。"
    end
  end
end
