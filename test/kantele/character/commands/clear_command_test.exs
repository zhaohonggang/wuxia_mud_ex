defmodule Kantele.Character.ClearCommandTest do
  @moduledoc """
  `clear` 指令测试：验证路由解析、管理员权限门控、-u 分项与对象清除。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.ClearCommand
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

  describe "clear 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("clear")
      assert parsed.module == ClearCommand
    end

    test "管理员清除对象" do
      conn = ClearCommand.run(build_conn(admin()), %{"arg" => "some_object"})
      text = output_text(conn)
      assert text =~ "彻底的摧毁了"
    end

    test "无参数提示格式" do
      conn = ClearCommand.run(build_conn(admin()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：clear"
    end

    test "-u 缺少分项提示" do
      conn = ClearCommand.run(build_conn(admin()), %{"arg" => "-u"})
      text = output_text(conn)
      assert text =~ "你必须指明清除用户的什么数据"
    end

    test "-u 无效分项报错" do
      conn = ClearCommand.run(build_conn(admin()), %{"arg" => "-u player1 invalid_item"})
      text = output_text(conn)
      assert text =~ "未知分项"
    end

    test "巫师非管理员被拒绝" do
      conn = ClearCommand.run(build_conn(wizard()), %{"arg" => "some_object"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = ClearCommand.run(build_conn(mortal()), %{"arg" => "some_object"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
