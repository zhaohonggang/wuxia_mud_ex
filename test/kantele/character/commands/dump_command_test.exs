defmodule Kantele.Character.DumpCommandTest do
  @moduledoc """
  `dump` 指令测试：验证路由解析、参数校验、对象 dump 输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.DumpCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Presence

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

    :ok
  end

  describe "dump 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("dump")
      assert parsed.module == DumpCommand
    end

    test "无参数执行 dump（无在线对象）" do
      conn = DumpCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "dumpallobj() 执行中"
      assert text =~ "dump all obj to OBJ_DUMP...ok"
    end

    test "有参数报错指令格式" do
      conn = DumpCommand.run(build_conn(mortal()), %{"arg" => "foo"})
      text = output_text(conn)
      assert text =~ "指令格式：dump"
    end

    test "有在线对象时列出对象信息" do
      player = %Kalevala.Character{
        id: "obj-1",
        name: "测试对象",
        pid: self(),
        room_id: "test:room",
        inventory: [],
        attributes: %{},
        meta: %PlayerMeta{
          vitals: %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000},
          stats: %Stats{skills: %{}, mapped: %{}, combat_exp: 0, score: 0, weiwang: 0},
          combat: Kantele.Character.Combat.new(),
          env: %{}
        }
      }

      Presence.track(player)

      conn = DumpCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)

      assert text =~ "obj-1"
      assert text =~ "测试对象"
      assert text =~ "dump all obj to OBJ_DUMP...ok"
    end
  end
end
