defmodule Kantele.Character.AuthCommandTest do
  @moduledoc """
  `auth` 指令测试：验证路由解析、管理员权限门控、安全权限查询/设置。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.AuthCommand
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

  describe "auth 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("auth")
      assert parsed.module == AuthCommand
    end

    test "管理员无参数显示安全配置" do
      conn = AuthCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "目前文件关于安全的配置信息"
      assert text =~ "读取禁止"
      assert text =~ "读取许可"
      assert text =~ "写入禁止"
      assert text =~ "写入许可"
      assert text =~ "指令格式"
    end

    test "auth read 显示读取权限配置" do
      conn = AuthCommand.run(build_conn(arch()), %{"arg" => "read"})
      text = output_text(conn)
      assert text =~ "read的设置"
      assert text =~ "read禁止"
      assert text =~ "read许可"
    end

    test "auth write 显示写入权限配置" do
      conn = AuthCommand.run(build_conn(arch()), %{"arg" => "write"})
      text = output_text(conn)
      assert text =~ "write的设置"
      assert text =~ "write禁止"
      assert text =~ "write许可"
    end

    test "auth <user> 显示用户权限" do
      conn = AuthCommand.run(build_conn(arch()), %{"arg" => "testuser"})
      text = output_text(conn)
      assert text =~ "目前关于testuser的权限"
      assert text =~ "读取禁止"
      assert text =~ "读取许可"
    end

    test "auth <user> -clear 清除权限" do
      conn = AuthCommand.run(build_conn(arch()), %{"arg" => "testuser -clear"})
      text = output_text(conn)
      assert text =~ "清除了该用户testuser所有的访问信息"
    end

    test "auth <user> <dir> 显示目录权限" do
      conn = AuthCommand.run(build_conn(arch()), %{"arg" => "testuser /backup"})
      text = output_text(conn)
      assert text =~ "testuser对档案(/backup)的权限"
    end

    test "auth <user> <dir> can_read 设置权限" do
      conn = AuthCommand.run(build_conn(arch()), %{"arg" => "testuser /backup can_read"})
      text = output_text(conn)
      assert text =~ "成功的修改了 testuser 对目录 /backup 的can_read权限"
    end

    test "auth 非法权限参数报错" do
      conn = AuthCommand.run(build_conn(arch()), %{"arg" => "testuser /backup invalid_para"})
      text = output_text(conn)
      assert text =~ "权限参数必须为"
    end

    test "wiz_level<4 的巫师被拒绝" do
      conn = AuthCommand.run(build_conn(wizard()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = AuthCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
