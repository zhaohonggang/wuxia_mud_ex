defmodule Kantele.Character.WhisperCommandTest do
  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.WhisperCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defmodule MockRoom do
    use GenServer

    def start_link(state) do
      GenServer.start_link(__MODULE__, state, name: {:global, {Kalevala.World.Room, "test:room"}})
    end

    def init(state), do: {:ok, state}

    def update_chars(pid, chars) do
      GenServer.call(pid, {:update_chars, chars})
    end

    def handle_call({:update_chars, chars}, _from, state) do
      {:reply, :ok, %{state | private: Map.put(state.private || %{}, :characters, chars)}}
    end
  end

  setup_all do
    {:ok, _pid} =
      MockRoom.start_link(%{private: %{characters: [], item_instances: []}, data: %{}})

    on_exit(fn ->
      :global.unregister_name({Kalevala.World.Room, "test:room"})
    end)

    :ok
  end

  defp room_pid do
    :global.whereis_name({Kalevala.World.Room, "test:room"})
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

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat,
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  describe "whisper 命令" do
    test "参数不足时不发送事件，提示格式" do
      p = player()
      conn = WhisperCommand.run(build_conn(p), %{})
      refute Enum.any?(conn.events, fn e -> e.topic == "whisper/send" end)
      assert output_text(conn) =~ "耳语些什么"
    end

    test "目标不在房间时不发送事件" do
      p = player()
      MockRoom.update_chars(room_pid(), [])
      conn = WhisperCommand.run(build_conn(p), %{"name" => "李四", "text" => "悄悄话"})
      refute Enum.any?(conn.events, fn e -> e.topic == "whisper/send" end)
      assert output_text(conn) =~ "对谁耳语"
    end

    test "自我 whisper 时不发送事件" do
      p = player(name: "张三", id: "player-self")
      MockRoom.update_chars(room_pid(), [p])
      conn = WhisperCommand.run(build_conn(p), %{"name" => "张三", "text" => "悄悄话"})
      refute Enum.any?(conn.events, fn e -> e.topic == "whisper/send" end)
      assert output_text(conn) =~ "自己的耳朵"
    end

    test "发送者被禁言时不发送事件" do
      sender = player(env: %{"ban_say" => true}, id: "player-sender")
      target = player(id: "player-2", name: "李四")
      MockRoom.update_chars(room_pid(), [sender, target])
      conn = WhisperCommand.run(build_conn(sender), %{"name" => "李四", "text" => "悄悄话"})
      refute Enum.any?(conn.events, fn e -> e.topic == "whisper/send" end)
      assert output_text(conn) =~ "无法说话"
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("whisper 李四 悄悄话")
      assert parsed.module == WhisperCommand
    end
  end
end
