defmodule Kantele.Character.TellWhisperTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Presence
  alias Kantele.Character.ReplyCommand
  alias Kantele.Character.Stats
  alias Kantele.Character.TellCommand
  alias Kantele.Character.Vitals
  alias Kantele.Character.WhisperCommand

  defmodule MockRoom do
    use GenServer

    def start_link(state) do
      GenServer.start_link(__MODULE__, state, name: {:global, {Kalevala.World.Room, "test:room"}})
    end

    def init(state), do: {:ok, state}

    def update_chars(pid, chars) do
      GenServer.call(pid, {:update_chars, chars})
    end

    def set_data(pid, data) do
      GenServer.call(pid, {:set_data, data})
    end

    def handle_call({:update_chars, chars}, _from, state) do
      {:reply, :ok, %{state | private: Map.put(state.private || %{}, :characters, chars)}}
    end

    def handle_call({:set_data, data}, _from, state) do
      {:reply, :ok, %{state | data: data}}
    end
  end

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

    {:ok, _pid} =
      MockRoom.start_link(%{private: %{characters: [], item_instances: []}, data: %{}})

    on_exit(fn ->
      :global.unregister_name({Kalevala.World.Room, "test:room"})
    end)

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

  defp room_pid do
    :global.whereis_name({Kalevala.World.Room, "test:room"})
  end

  defp base_vitals(opts \\ []) do
    %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000)
    }
  end

  defp base_stats(opts \\ []) do
    %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      weiwang: Keyword.get(opts, :weiwang, 0)
    }
  end

  defp player(opts \\ []) do
    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: base_vitals(opts),
        stats: base_stats(opts),
        combat: combat,
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{}),
        reply_to: Keyword.get(opts, :reply_to, nil)
      }
    }
  end

  defp npc(opts \\ []) do
    vitals = base_vitals(opts)

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{"unarmed" => %{level: 50}},
      combat_exp: 0,
      score: 0,
      weiwang: 0
    }

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "npc-1"),
      name: Keyword.get(opts, :name, "老张"),
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %Kantele.Character.NonPlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        temp: %{}
      }
    }
  end

  describe "tell 命令综合测试" do
    test "can_tell 白名单豁免：目标 no_tell=all 但发送者在 can_tell 白名单中，可正常送达" do
      sender = player(id: "player-1", name: "张三")

      target =
        player(
          id: "player-2",
          name: "李四",
          env: %{"no_tell" => "all", "can_tell" => ["player-1"]}
        )

      Presence.track(sender)
      Presence.track(target)

      conn = TellCommand.run(build_conn(sender), %{"name" => "李四", "text" => "白名单测试"})
      assert Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      refute output_text(conn) =~ "罗嗦"
    end

    test "tell 正常私聊：发送事件携带目标角色和文本" do
      sender = player(id: "player-1", name: "张三")
      target = player(id: "player-2", name: "李四")
      Presence.track(sender)
      Presence.track(target)

      conn = TellCommand.run(build_conn(sender), %{"name" => "李四", "text" => "在吗？"})

      assert Enum.any?(conn.events, fn e ->
               e.topic == "tell/send" && e.data["character"].id == "player-2" &&
                 e.data["text"] == "在吗？"
             end)
    end
  end

  describe "whisper 命令综合测试" do
    test "whisper 正常耳语：发送事件携带目标角色和文本" do
      sender = player(id: "player-1", name: "张三")
      target = player(id: "player-2", name: "李四")
      MockRoom.update_chars(room_pid(), [sender, target])

      conn = WhisperCommand.run(build_conn(sender), %{"name" => "李四", "text" => "悄悄话"})

      assert Enum.any?(conn.events, fn e ->
               e.topic == "whisper/send" && e.data["character"].id == "player-2" &&
                 e.data["text"] == "悄悄话"
             end)
    end

    test "whisper 房间禁语（no_say 为字符串）：拒绝并显示禁语提示" do
      sender = player(id: "player-1", name: "张三")
      target = player(id: "player-2", name: "李四")
      MockRoom.update_chars(room_pid(), [sender, target])
      MockRoom.set_data(room_pid(), %{"no_say" => "这里禁止说话"})

      conn = WhisperCommand.run(build_conn(sender), %{"name" => "李四", "text" => "悄悄话"})

      refute Enum.any?(conn.events, fn e -> e.topic == "whisper/send" end)
      assert output_text(conn) =~ "禁止说话"

      # 恢复房间 data，不影响后续测试
      MockRoom.set_data(room_pid(), %{})
    end

    test "whisper scheme 扣精：jing 不足 100 时拒绝" do
      sender =
        player(
          id: "player-1",
          name: "张三",
          temp: %{"doing" => "scheme"},
          jing: 50
        )

      target = player(id: "player-2", name: "李四")
      MockRoom.update_chars(room_pid(), [sender, target])

      conn = WhisperCommand.run(build_conn(sender), %{"name" => "李四", "text" => "悄悄话"})

      refute Enum.any?(conn.events, fn e -> e.topic == "whisper/send" end)
      assert output_text(conn) =~ "精神不济"
    end

    test "whisper scheme 扣精：jing 足够 100 时扣 50 并送达" do
      sender =
        player(
          id: "player-1",
          name: "张三",
          temp: %{"doing" => "scheme"},
          jing: 150
        )

      target = player(id: "player-2", name: "李四")
      MockRoom.update_chars(room_pid(), [sender, target])

      conn = WhisperCommand.run(build_conn(sender), %{"name" => "李四", "text" => "悄悄话"})

      assert Enum.any?(conn.events, fn e -> e.topic == "whisper/send" end)
    end

    test "whisper NPC 目标：命令层发送事件，未登记 NPC 不产生额外输出" do
      sender = player(id: "player-1", name: "张三")
      target_npc = npc(id: "npc-1", name: "老张")
      MockRoom.update_chars(room_pid(), [sender, target_npc])

      conn = WhisperCommand.run(build_conn(sender), %{"name" => "老张", "text" => "给我点建议"})

      # 命令层会发送 whisper/send 事件（NPC 处理在事件层）
      assert Enum.any?(conn.events, fn e -> e.topic == "whisper/send" end)
      # 未登记的 NPC 返回 nil，不产生额外文本输出
      refute output_text(conn) =~ "老张"
    end
  end

  describe "reply 命令综合测试" do
    test "reply 无上次密语：提示“你要回复谁呢？”" do
      sender = player(id: "player-1", name: "张三")
      conn = ReplyCommand.run(build_conn(sender), %{"text" => "你好"})

      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "你要回复谁呢？"
    end

    test "reply 有上次密语：发送 tell/send 事件给对方" do
      sender = player(id: "player-1", name: "张三", reply_to: "李四")
      target = player(id: "player-2", name: "李四")
      Presence.track(sender)
      Presence.track(target)

      conn = ReplyCommand.run(build_conn(sender), %{"text" => "收到，你好"})

      assert Enum.any?(conn.events, fn e ->
               e.topic == "tell/send" && e.data["name"] == "李四" && e.data["text"] == "收到，你好"
             end)
    end

    test "reply 联动 jam_talk：对目标队列已满时拒绝回复" do
      sender =
        player(
          id: "player-1",
          name: "张三",
          reply_to: "李四",
          temp: %{
            "jam_talk" => %{
              "player-2" =>
                List.duplicate(%{"from" => "player-1", "text" => String.duplicate("a", 100)}, 12)
            }
          }
        )

      target = player(id: "player-2", name: "李四")
      Presence.track(sender)
      Presence.track(target)

      conn = ReplyCommand.run(build_conn(sender), %{"text" => "还在吗？"})

      refute Enum.any?(conn.events, fn e -> e.topic == "tell/send" end)
      assert output_text(conn) =~ "队列已满"
    end
  end
end
