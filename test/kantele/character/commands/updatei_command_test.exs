defmodule Kantele.Character.UpdateiCommandTest do
  @moduledoc """
  `updatei` 指令测试：验证路由解析、管理员权限门控、档案更新占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.UpdateiCommand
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

  describe "updatei 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("updatei")
      assert parsed.module == UpdateiCommand
    end

    test "无参数提示路径与格式" do
      conn = UpdateiCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你必须指明想编辑的继承的根档案路径名"
      assert text =~ "指令格式：updatei <档案名> [-c] [-d] [-f]"
      assert text =~ "EX 暂无 updatei 档案编译机制"
    end

    test "管理员执行 updatei 输出更新占位" do
      conn = UpdateiCommand.run(build_conn(arch()), %{"arg" => "/feature/message"})
      text = output_text(conn)
      assert text =~ "开始更新 /feature/message 及其继承对象"
      assert text =~ "EX 占位，底层编译逻辑留待后续补齐"
    end

    test "管理员执行 updatei 带选项 -c -d -f" do
      conn = UpdateiCommand.run(build_conn(arch()), %{"arg" => "/feature/message -c -d -f"})
      text = output_text(conn)
      assert text =~ "开始更新 /feature/message -c -d -f 及其继承对象"
    end

    test "wiz_level<4 的巫师被拒绝" do
      conn = UpdateiCommand.run(build_conn(wizard()), %{"arg" => "/feature/message"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = UpdateiCommand.run(build_conn(mortal()), %{"arg" => "/feature/message"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
