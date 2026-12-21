defmodule Kantele.Character.BanCommandTest do
  @moduledoc """
  `ban` 指令测试：验证路由解析、架构师权限门控、占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.BanCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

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
      name: "架构师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 2},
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

  describe "ban 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("ban")
      assert parsed.module == BanCommand
    end

    test "无参数返回占位提示" do
      conn = BanCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "EX 暂无 ban 封禁列表机制"
    end

    test "无参数（%{}）不报错" do
      conn = BanCommand.run(build_conn(mortal()), %{})
      text = output_text(conn)
      assert text =~ "EX 暂无 ban 封禁列表机制"
    end

    test "非架构师无权限被拒绝" do
      conn = BanCommand.run(build_conn(mortal()), %{"arg" => "+ 192.168.1.1"})
      text = output_text(conn)
      assert text =~ "你没有架构师的权限"
    end

    test "架构师无参数返回占位提示" do
      conn = BanCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "EX 暂无 ban 封禁列表机制"
    end

    test "架构师 +site 返回占位提示" do
      conn = BanCommand.run(build_conn(arch()), %{"arg" => "+ 192.168.1.1"})
      text = output_text(conn)
      assert text =~ "EX 暂无 ban 添加封禁机制"
    end

    test "架构师 -site 返回占位提示" do
      conn = BanCommand.run(build_conn(arch()), %{"arg" => "- 192.168.1.1"})
      text = output_text(conn)
      assert text =~ "EX 暂无 ban 移除封禁机制"
    end

    test "架构师无效参数返回格式提示" do
      conn = BanCommand.run(build_conn(arch()), %{"arg" => "invalid"})
      text = output_text(conn)
      assert text =~ "指令格式：ban [+|- site]"
    end
  end
end
