defmodule Kantele.Character.FCommandTest do
  @moduledoc """
  `f` 指令测试：验证路由解析、管理员权限门控、控制目标玩家执行指令。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.FCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp admin() do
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
      id: "admin-1",
      name: "管理员",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 3},
      meta: %PlayerMeta{vitals: vitals, stats: stats, combat: combat}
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

  describe "f 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("f")
      assert parsed.module == FCommand
    end

    test "管理员控制目标玩家执行指令（目标不存在时提示）" do
      # find_character/2 是 stub，EX 端尚未建模按名查找在线角色，返回 nil
      conn = FCommand.run(build_conn(admin()), %{"arg" => "tester to say hello"})
      text = output_text(conn)
      assert text =~ "这里没有这个人可供你控制"
    end

    test "无参数提示格式" do
      conn = FCommand.run(build_conn(admin()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：f"
    end

    test "没有 to 的裸参数且无上次控制对象提示格式" do
      conn = FCommand.run(build_conn(admin()), %{"arg" => "say hello"})
      text = output_text(conn)
      assert text =~ "指令格式：f"
    end

    test "目标不存在提示没有这个人" do
      # find_character/2 总是返回 nil（EX 端未建模按名查找在线角色）
      conn = FCommand.run(build_conn(admin()), %{"arg" => "nonexistent to say hello"})
      text = output_text(conn)
      assert text =~ "这里没有这个人可供你控制"
    end

    test "巫师非管理员被拒绝" do
      conn = FCommand.run(build_conn(wizard()), %{"arg" => "tester to say hello"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = FCommand.run(build_conn(mortal()), %{"arg" => "tester to say hello"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
