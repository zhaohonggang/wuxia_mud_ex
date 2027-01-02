defmodule Kantele.Character.UpdateallCommandTest do
  @moduledoc """
  `updateall` 指令测试：验证路由解析、管理员权限门控、批量更新占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.UpdateallCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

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

  describe "updateall 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("updateall")
      assert parsed.module == UpdateallCommand
    end

    test "无参数提示路径与格式" do
      conn = UpdateallCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你要重新编译那个路径下档案？"
      assert text =~ "指令格式：updateall <路径名> [1]"
      assert text =~ "EX 暂无 updateall 批量编译机制"
    end

    test "管理员执行 updateall 输出更新占位" do
      conn = UpdateallCommand.run(build_conn(arch()), %{"arg" => "/cmds/adm"})
      text = output_text(conn)
      assert text =~ "开始更新 /cmds/adm 下的全部档案"
      assert text =~ "EX 占位，底层编译逻辑留待后续补齐"
    end

    test "管理员执行 updateall 带标志位 1" do
      conn = UpdateallCommand.run(build_conn(arch()), %{"arg" => "/cmds/adm 1"})
      text = output_text(conn)
      assert text =~ "开始更新 /cmds/adm 1 下的全部档案"
    end

    test "wiz_level<4 的巫师被拒绝" do
      conn = UpdateallCommand.run(build_conn(wizard()), %{"arg" => "/cmds/adm"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = UpdateallCommand.run(build_conn(mortal()), %{"arg" => "/cmds/adm"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
