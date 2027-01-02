defmodule Kantele.Character.TongjiCommandTest do
  @moduledoc """
  `tongji` 指令测试：验证路由解析、管理员+ wiz_level>=4 权限门控、技能统计。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.TongjiCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Presence

  defp arch() do
    vitals = %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000}

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{"force" => 100},
      mapped: %{},
      combat_exp: 0,
      score: 0,
      weiwang: 0
    }

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: "arch-1",
      name: "大巫师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 4},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        env: %{mud_age: 0, age_modify: 0}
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

    combat = Kantele.Character.Combat.new()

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
        combat: combat,
        env: %{mud_age: 0, age_modify: 0}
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

    combat = Kantele.Character.Combat.new()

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
        combat: combat,
        env: %{mud_age: 0, age_modify: 0}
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
    # Presence 是 KalevalaSupervisor 下的常驻进程，测试不可 stop 它：
    # 反复 stop 常驻进程会触发监督重启风暴，连带 Repo / World.Items 崩溃。
    # 仅当本测试自行 start_link 成功（非常驻场景）时才负责停止。
    case Presence.start_link([]) do
      {:ok, _pid} ->
        on_exit(fn ->
          case Process.whereis(Presence) do
            pid when is_pid(pid) ->
              if Process.alive?(pid), do: GenServer.stop(Presence, :normal, :infinity)

            _ ->
              :ok
          end
        end)

      {:error, {:already_started, _pid}} ->
        :ok
    end

    :ok
  end

  describe "tongji 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("tongji")
      assert parsed.module == TongjiCommand
    end

    test "管理员 wiz_level>=4 可统计技能（无在线玩家）" do
      conn = TongjiCommand.run(build_conn(arch()), %{"arg" => "force"})
      text = output_text(conn)
      assert text =~ "总共 0 位玩家掌握force"
    end

    test "无参数提示" do
      conn = TongjiCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你要统计什么技能"
    end

    test "不存在的技能报错" do
      conn = TongjiCommand.run(build_conn(arch()), %{"arg" => "nonexistent_skill_xyz"})
      text = output_text(conn)
      assert text =~ "没有这个技能存在"
    end

    test "wiz_level<4 的巫师被拒绝" do
      conn = TongjiCommand.run(build_conn(wizard()), %{"arg" => "force"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = TongjiCommand.run(build_conn(mortal()), %{"arg" => "force"})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "在线玩家掌握技能时列出姓名年龄门派等级" do
      # 插入一个掌握 force 技能的在线玩家到 Presence
      player = %Kalevala.Character{
        id: "player-1",
        name: "张三",
        pid: self(),
        room_id: "test:room",
        inventory: [],
        attributes: %{"wiz_level" => 0},
        meta: %PlayerMeta{
          vitals: %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000},
          stats: %Stats{
            skills: %{"force" => 80},
            mapped: %{},
            combat_exp: 0,
            score: 0,
            weiwang: 0
          },
          combat: Kantele.Character.Combat.new(),
          family: %{name: "少林派"},
          # 年龄 25
          env: %{mud_age: 11 * 2_628_000, age_modify: 0}
        }
      }

      Presence.track(player)

      conn = TongjiCommand.run(build_conn(arch()), %{"arg" => "force"})
      text = output_text(conn)

      assert text =~ "张三(player-1)"
      assert text =~ "年龄：25"
      assert text =~ "所属门派：少林派"
      assert text =~ "等级：80"
      assert text =~ "总共 1 位玩家掌握force"
    end
  end
end
