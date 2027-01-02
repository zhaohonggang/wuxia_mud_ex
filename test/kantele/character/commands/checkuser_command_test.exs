defmodule Kantele.Character.CheckuserCommandTest do
  @moduledoc """
  `checkuser` 指令测试：验证路由解析、管理员权限门控、无参数检查自己、
  按名查找在线角色、目标不存在提示。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.CheckuserCommand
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

    # 清理之前测试文件残留的 Presence 状态，避免跨测试污染
    for {:ok, character} <- Presence.characters() do
      Presence.untrack(character)
    end

    :ok
  end

  describe "checkuser 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("checkuser")
      assert parsed.module == CheckuserCommand
    end

    test "无参数检查自己（管理员）" do
      conn = CheckuserCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "大巫师(arch-1) 的状态"
      assert text =~ "上次保存时间"
      assert text =~ "在线状态：在线"
    end

    test "按名查找在线角色" do
      player = %Kalevala.Character{
        id: "player-1",
        name: "张三",
        pid: self(),
        room_id: "test:room",
        inventory: [],
        attributes: %{"wiz_level" => 0},
        meta: %PlayerMeta{
          vitals: %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000},
          stats: %Stats{skills: %{}, mapped: %{}, combat_exp: 0, score: 0, weiwang: 0},
          combat: Kantele.Character.Combat.new(),
          env: %{}
        }
      }

      Presence.track(player)
      on_exit(fn -> Presence.untrack(player) end)

      conn = CheckuserCommand.run(build_conn(arch()), %{"arg" => "张三"})
      text = output_text(conn)
      assert text =~ "张三(player-1) 的状态"
    end

    test "按 ID 查找在线角色" do
      player = %Kalevala.Character{
        id: "player-2",
        name: "李四",
        pid: self(),
        room_id: "test:room",
        inventory: [],
        attributes: %{"wiz_level" => 0},
        meta: %PlayerMeta{
          vitals: %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000},
          stats: %Stats{skills: %{}, mapped: %{}, combat_exp: 0, score: 0, weiwang: 0},
          combat: Kantele.Character.Combat.new(),
          env: %{}
        }
      }

      Presence.track(player)
      on_exit(fn -> Presence.untrack(player) end)

      conn = CheckuserCommand.run(build_conn(arch()), %{"arg" => "player-2"})
      text = output_text(conn)
      assert text =~ "李四(player-2) 的状态"
    end

    test "目标不存在提示" do
      conn = CheckuserCommand.run(build_conn(arch()), %{"arg" => "nonexistent_user"})
      text = output_text(conn)
      assert text =~ "你要检查那一位使用者"
    end

    test "wiz_level<4 的巫师被拒绝" do
      conn = CheckuserCommand.run(build_conn(wizard()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = CheckuserCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end
  end
end
