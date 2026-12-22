defmodule Kantele.World.InquiryHandlers.TransitJobTest do
  @moduledoc """
  A-5-i 定向测试：监工 `ask_transit()`（guanwai / hangzhou 两套货单）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Communication
  alias Kantele.World.InquiryHandlers
  alias Kantele.World.InquiryHandlers.TransitJob
  alias Kantele.World.Loader
  alias Kantele.World.Room

  @player_id "integration:a5i-transit"

  defmodule FakeRoom do
    use GenServer

    def start_link({room_id, state}) do
      GenServer.start_link(__MODULE__, {room_id, state},
        name: {:global, {Kalevala.World.Room, room_id}}
      )
    end

    @impl true
    def init({room_id, state}) do
      {:ok,
       %{
         data: %Kantele.World.Room{
           id: room_id,
           key: String.split(room_id, ":") |> List.last(),
           zone_id: String.split(room_id, ":") |> hd(),
           state: state
         },
         private: %{characters: [], item_instances: []}
       }}
    end
  end

  defp test_room(prefix), do: "test:a5i_transit_#{prefix}_#{System.unique_integer([:positive])}"

  defp config(profile, room), do: %{"profile" => profile, "startroom" => room}

  defp start_room(room_id, state) do
    case GenServer.start_link(FakeRoom, {room_id, state},
           name: {:global, {Kalevala.World.Room, room_id}}
         ) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
    end
  end

  defp conn(room_id, opts \\ []) do
    stats = %Stats{
      score: Keyword.get(opts, :score, 5000),
      combat_exp: Keyword.get(opts, :exp, 100_000)
    }

    %Conn{
      character: %Kalevala.Character{
        id: @player_id,
        name: "测试玩家",
        room_id: room_id,
        meta: %PlayerMeta{
          stats: stats,
          vitals: %Vitals{},
          marks: Keyword.get(opts, :marks, %{}),
          temp: Keyword.get(opts, :temp, %{})
        }
      },
      private: %Conn.Private{room: %Room{id: room_id}, channel_changes: []},
      output: []
    }
  end

  defp data(room_id, overrides \\ %{}),
    do:
      %{
        kind: "transit_job",
        npc_name: "监工",
        npc_room_id: room_id,
        asker_id: @player_id,
        asker_name: "测试玩家"
      }
      |> Map.merge(overrides)

  defp out_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp character(conn), do: conn.private.update_character || conn.character

  test "kind 已注册" do
    assert InquiryHandlers.lookup("transit_job") == TransitJob
  end

  test "UCL：两名监工的 transit 与运货都挂 transit_job profile" do
    chars = Loader.load().characters |> Enum.filter(&(&1.name == "监工"))

    expected = %{
      "guanwai:shichang" => "guanwai",
      "hangzhou:kuangshan" => "hangzhou"
    }

    for {room_id, profile} <- expected do
      found =
        Enum.filter(chars, fn c ->
          c.meta.startroom == room_id and is_map(c.meta.inquiries)
        end)

      assert found != [], "缺少 #{room_id} 监工"

      assert Enum.any?(found, fn c ->
               for key <- ["transit", "运货"],
                   %{"kind" => "transit_job", "profile" => ^profile} <- [c.meta.inquiries[key]] do
                 :ok
               end != []
             end)
    end
  end

  describe "guanwai 门序" do
    test "起点房 / 阅历 / 经验 / 老手 / 在途车" do
      room = test_room("gw")
      start_room(room, %{})
      config = config("guanwai", room)

      assert out_text(TransitJob.run(conn(room), config, data("other:room"))) =~
               "我...我有点头晕..."

      assert out_text(TransitJob.run(conn(room, score: 999), config, data(room))) =~ "你这人阅历这么浅"

      assert out_text(TransitJob.run(conn(room, exp: 29_999), config, data(room))) =~
               "本事太差"

      veteran = conn(room, exp: 300_001, marks: %{"job_transit1" => 1001})
      assert out_text(TransitJob.run(veteran, config, data(room))) =~ "干这活太委屈你了"

      active = conn(room, temp: %{"job/gw_cart" => 1})
      assert out_text(TransitJob.run(active, config, data(room))) =~ "快去！别罗嗦！"
    end

    test "欠货：按向上取整的赔偿数回话" do
      room = test_room("gw")
      start_room(room, %{})
      config = config("guanwai", room)

      case Communication.register("rooms:#{room}", Kantele.RoomChannel, room_id: room) do
        :ok -> :ok
        {:error, :already_registered} -> :ok
      end

      opts = [character: %Kalevala.Character{id: "sub-a5i-debt", room_id: room}]
      :ok = Communication.subscribe("rooms:#{room}", opts)
      on_exit(fn -> Communication.unsubscribe("rooms:#{room}", opts) end)

      debtor = conn(room, marks: %{"job/gw_stone" => 21})
      TransitJob.run(debtor, config, data(room))

      assert_receive {:room_message, msg}
      assert msg =~ "你先赔了二两白银再说"
    end

    test "库存不足：不写标记" do
      room = test_room("gw")
      start_room(room, %{"product/stone" => 799})
      config = config("guanwai", room)

      conn = TransitJob.run(conn(room), config, data(room))
      assert out_text(conn) =~ "现在还没有多少石料呢"
      assert character(conn).meta.marks["job/gw_stone"] == nil
    end

    test "成功：扣库存、生成货车实例、写标记与临时标记" do
      room = test_room("gw")
      start_room(room, %{"product/stone" => 5000})
      config = config("guanwai", room)

      case Communication.register("rooms:#{room}", Kantele.RoomChannel, room_id: room) do
        :ok -> :ok
        {:error, :already_registered} -> :ok
      end

      opts = [character: %Kalevala.Character{id: "sub-a5i-success", room_id: room}]
      :ok = Communication.subscribe("rooms:#{room}", opts)
      on_exit(fn -> Communication.unsubscribe("rooms:#{room}", opts) end)

      conn = TransitJob.run(conn(room), config, data(room))
      character = character(conn)

      assert character.meta.marks["job/gw_stone"] == 3000
      assert character.meta.temp["job/gw_cart"] == 1
      assert Room.get_state_by_id(room, "product/stone") == 2000

      instances =
        :sys.get_state(:global.whereis_name({Kalevala.World.Room, room})).private.item_instances

      assert [instance] = instances
      assert instance.item_id == "clone_lib:cart"
      assert instance.meta["goods/id"] == "stone"
      assert instance.meta["goods/amount"] == 3000
      assert instance.meta["owner_id"] == @player_id

      broadcasts =
        for _ <- 1..3 do
          assert_receive {:room_message, msg}
          msg
        end

      assert Enum.any?(broadcasts, &String.contains?(&1, "送到长安工部石厂去"))
      assert out_text(conn) =~ "交给你一斤石料"
    end
  end

  describe "hangzhou 门序" do
    test "经验门 50000 / 库存矿 300 / 成功扣 1000" do
      room = test_room("hz")
      start_room(room, %{"product/cuprum_ore" => 1200})
      config = config("hangzhou", room)

      assert out_text(TransitJob.run(conn(room, exp: 49_999), config, data(room))) =~
               "本事太差"

      success = TransitJob.run(conn(room), config, data(room))
      assert out_text(success) =~ "交给你一斤铜矿石"
      assert Room.get_state_by_id(room, "product/cuprum_ore") == 200
      assert character(success).meta.temp["job/hz_cart"] == 1
    end
  end
end
