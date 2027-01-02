defmodule Kantele.Character.SpCommandTest do
  @moduledoc """
  `sp` 指令测试：验证路由解析、管理员权限门控、站点权限查询/设置。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.SpCommand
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

  describe "sp 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("sp")
      assert parsed.module == SpCommand
    end

    test "管理员无参数列出当前权限" do
      conn = SpCommand.run(build_conn(admin()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "目前该站点没有赋予任何使用权限"
    end

    test "管理员设置站点权限返回 Ok" do
      conn = SpCommand.run(build_conn(admin()), %{"arg" => "login 1"})
      text = output_text(conn)
      assert text =~ "Ok."
    end

    test "管理员用 clear 取消站点权限" do
      conn = SpCommand.run(build_conn(admin()), %{"arg" => "login clear"})
      text = output_text(conn)
      assert text =~ "清除了"
    end

    test "管理员用 0 取消站点权限" do
      conn = SpCommand.run(build_conn(admin()), %{"arg" => "login 0"})
      text = output_text(conn)
      assert text =~ "清除了"
    end

    test "巫师非管理员被拒绝" do
      conn = SpCommand.run(build_conn(wizard()), %{"arg" => "login 1"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = SpCommand.run(build_conn(mortal()), %{"arg" => "login 1"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
