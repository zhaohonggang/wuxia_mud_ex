defmodule Kantele.Character.GuileiCommandTest do
  @moduledoc """
  `guilei` 指令测试：验证路由解析、管理员权限门控、参数校验、目录存在性。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.GuileiCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @tmp_dir "/tmp/guilei_test_dir"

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

  setup do
    :ok = File.mkdir_p(@tmp_dir)
    on_exit(fn -> File.rm_rf(@tmp_dir) end)
    :ok
  end

  describe "guilei 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("guilei")
      assert parsed.module == GuileiCommand
    end

    test "无参数提示格式" do
      conn = GuileiCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "格式：guilei <路径> room|npc|obj"
    end

    test "巫师被拒绝" do
      conn = GuileiCommand.run(build_conn(wizard()), %{"arg" => "#{@tmp_dir} room"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = GuileiCommand.run(build_conn(mortal()), %{"arg" => "#{@tmp_dir} room"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "只有一个参数提示格式" do
      conn = GuileiCommand.run(build_conn(arch()), %{"arg" => @tmp_dir})
      text = output_text(conn)
      assert text =~ "格式：guilei <路径> room|npc|obj"
    end

    test "类型无效提示格式" do
      conn = GuileiCommand.run(build_conn(arch()), %{"arg" => "#{@tmp_dir} invalid"})
      text = output_text(conn)
      assert text =~ "格式：guilei <路径> room|npc|obj"
    end

    test "目录不存在提示" do
      conn = GuileiCommand.run(build_conn(arch()), %{"arg" => "/nonexistent/path room"})
      text = output_text(conn)
      assert text =~ "没有/nonexistent/path这个路径"
    end

    test "存在的目录 room 归类占位" do
      conn = GuileiCommand.run(build_conn(arch()), %{"arg" => "#{@tmp_dir} room"})
      text = output_text(conn)
      assert text =~ "整理归类房间档案中，请稍候"
      assert text =~ "开始检查目录"
      assert text =~ "EX 暂无 guilei 归类系统"
    end

    test "存在的目录 npc 归类占位" do
      conn = GuileiCommand.run(build_conn(arch()), %{"arg" => "#{@tmp_dir} npc"})
      text = output_text(conn)
      assert text =~ "整理归类NPC档案中，请稍候"
    end

    test "存在的目录 obj 归类占位" do
      conn = GuileiCommand.run(build_conn(arch()), %{"arg" => "#{@tmp_dir} obj"})
      text = output_text(conn)
      assert text =~ "整理归类物品档案中，请稍候"
    end
  end
end
