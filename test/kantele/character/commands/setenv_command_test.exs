defmodule Kantele.Character.SetenvCommandTest do
  @moduledoc """
  `setenv` 指令测试：验证路由解析、管理员权限门控、环境变量设置/删除。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.SetenvCommand
  alias Kantele.Character.Commands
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

    %Kalevala.Character{
      id: "admin-1",
      name: "管理员",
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

  defp env_of(conn) do
    char = conn.private.update_character || conn.character
    Map.get(char.meta, :env, %{})
  end

  describe "setenv 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("setenv")
      assert parsed.module == SetenvCommand
    end

    test "非 admin 权限（巫师）被拒绝" do
      conn = SetenvCommand.run(build_conn(wizard()), %{"arg" => "testkey testval"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = SetenvCommand.run(build_conn(mortal()), %{"arg" => "testkey testval"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "admin 无参数提示参数不全" do
      conn = SetenvCommand.run(build_conn(admin()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "参数不全"
    end

    test "admin 无参数（%{}）不报错" do
      conn = SetenvCommand.run(build_conn(admin()), %{})
      text = output_text(conn)
      assert text =~ "参数不全"
    end

    test "admin 设置环境变量" do
      conn = SetenvCommand.run(build_conn(admin()), %{"arg" => "brief 1"})
      text = output_text(conn)
      assert text =~ "你的配置信息成功的更新了"
      assert Map.get(env_of(conn), "brief") == "1"
    end

    test "admin 删除环境变量" do
      char = %{
        admin()
        | meta: %{
            admin().meta
            | env: %{"brief" => "1", "autogold" => "1"}
          }
      }

      conn = build_conn(char)
      conn = SetenvCommand.run(conn, %{"arg" => "brief"})
      text = output_text(conn)
      assert text =~ "你的配置信息成功的更新了"
      env = env_of(conn)
      assert Map.get(env, "brief") == nil
      assert Map.get(env, "autogold") == "1"
    end

    test "admin 多行参数：设置与删除混合" do
      char = %{
        admin()
        | meta: %{
            admin().meta
            | env: %{"oldkey" => "oldval"}
          }
      }

      conn = build_conn(char)
      conn = SetenvCommand.run(conn, %{"arg" => "newkey newval\noldkey"})
      text = output_text(conn)
      assert text =~ "你的配置信息成功的更新了"
      env = env_of(conn)
      assert Map.get(env, "newkey") == "newval"
      assert Map.get(env, "oldkey") == nil
    end
  end
end
