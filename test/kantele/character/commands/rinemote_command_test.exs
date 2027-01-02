defmodule Kantele.Character.RinemoteCommandTest do
  @moduledoc """
  `rinemote` 指令测试：验证路由解析、管理员权限门控、远程表情输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.RinemoteCommand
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

  describe "rinemote 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("rinemote")
      assert parsed.module == RinemoteCommand
    end

    test "无参数显示格式提示" do
      conn = RinemoteCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：rinemote <目标> <表情>"
      assert text =~ "EX 暂无 rinemote 远程广播机制"
    end

    test "管理员执行 rinemote 输出远程表情结果" do
      conn = RinemoteCommand.run(build_conn(arch()), %{"arg" => "张西 smile"})
      text = output_text(conn)
      assert text =~ "远程表情已发送至 张西 smile"
      assert text =~ "EX 占位，底层广播逻辑留待后续补齐"
    end

    test "wiz_level<4 的巫师被拒绝" do
      conn = RinemoteCommand.run(build_conn(wizard()), %{"arg" => "张西 smile"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = RinemoteCommand.run(build_conn(mortal()), %{"arg" => "张西 smile"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
