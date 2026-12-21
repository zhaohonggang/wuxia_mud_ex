defmodule Kantele.Character.CleanupCommandTest do
  @moduledoc """
  `cleanup` 指令测试：验证路由解析、架构师权限门控、占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.CleanupCommand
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

  describe "cleanup 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("cleanup")
      assert parsed.module == CleanupCommand
    end

    test "无参数返回格式提示" do
      conn = CleanupCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：cleanup <档名>"
    end

    test "无参数（%{}）不报错" do
      conn = CleanupCommand.run(build_conn(mortal()), %{})
      text = output_text(conn)
      assert text =~ "指令格式：cleanup <档名>"
    end

    test "非架构师无权限被拒绝" do
      conn = CleanupCommand.run(build_conn(mortal()), %{"arg" => "/clone/npc/foo.c"})
      text = output_text(conn)
      assert text =~ "你没有架构师的权限"
    end

    test "架构师无参数返回格式提示" do
      conn = CleanupCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：cleanup <档名>"
    end

    test "架构师有参数返回占位提示" do
      conn = CleanupCommand.run(build_conn(arch()), %{"arg" => "/clone/npc/foo.c"})
      text = output_text(conn)
      assert text =~ "EX 暂无 cleanup 对象清理机制"
    end
  end
end
