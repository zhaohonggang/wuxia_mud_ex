defmodule Kantele.Character.TellCommandTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.TellCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Presence
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat

  setup_all do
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

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000)
    }

    stats = %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      weiwang: Keyword.get(opts, :weiwang, 0)
    }

    combat = Keyword.get(opts, :combat, Kantele.Character.Combat.new())

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: Keyword.get(opts, :pid, self()),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  describe "tell 命令" do
    test "参数不足时不发送事件，提示格式" do
      p = player()
      conn = TellCommand.run(build_conn(p), %{})
      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "指令格式"
    end

    test "目标不在线时不发送事件，提示无法交谈" do
      p = player()
      conn = TellCommand.run(build_conn(p), %{"name" => "李四", "text" => "消息"})
      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "没有登录"
    end

    test "自我 tell 时不发送事件，提示喃喃自语" do
      p = player(name: "张三", id: "player-self")
      Presence.track(p)
      conn = TellCommand.run(build_conn(p), %{"name" => "张三", "text" => "消息"})
      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "喃喃自语"
    end

    test "发送者被禁言时不发送事件" do
      p = player(env: %{"ban_say" => true})
      target = player(id: "player-2", name: "李四")
      Presence.track(target)
      conn = TellCommand.run(build_conn(p), %{"name" => "李四", "text" => "消息"})
      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "无法说话"
    end

    test "目标屏蔽发送者时不发送事件" do
      sender = player(id: "player-1", name: "张三")
      target = player(id: "player-2", name: "李四", env: %{"no_tell" => "all"})
      Presence.track(sender)
      Presence.track(target)
      conn = TellCommand.run(build_conn(sender), %{"name" => "李四", "text" => "消息"})
      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "罗嗦"
    end

    test "目标 net_dead（pid 已不存活）时不发送事件，提示不在线" do
      sender = player(id: "player-1", name: "张三")
      dead_pid = spawn(fn -> :timer.sleep(5000) end)
      Process.exit(dead_pid, :kill)
      target = player(id: "player-2", name: "赵六", pid: dead_pid)
      Presence.track(sender)
      # Presence.track 对已死亡的 pid 会立即收到 :DOWN 并从 ETS 移除角色，
      # 故用 force_insert 绕过 monitor，模拟“已追踪但 pid 已不存活”的 net_dead 状态。
      GenServer.call(Kantele.Character.Presence, {:force_insert, target})
      conn = TellCommand.run(build_conn(sender), %{"name" => "赵六", "text" => "消息"})
      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "不在线上，听不到你的话"
    end

    test "目标已死（combat.dead）时不发送事件，提示听不到说话" do
      sender = player(id: "player-1", name: "张三")

      target =
        player(
          id: "player-2",
          name: "孙七",
          pid: self(),
          combat: %Combat{dead: true}
        )

      Presence.track(sender)
      Presence.track(target)
      conn = TellCommand.run(build_conn(sender), %{"name" => "孙七", "text" => "消息"})
      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "听不到你说的话"
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("tell 李四 消息")
      assert parsed.module == TellCommand
    end
  end
end
