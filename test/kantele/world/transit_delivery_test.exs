defmodule Kantele.World.TransitDeliveryTest do
  @moduledoc """
  A-5-i 下游交付链：工匠收货（LPC `worker-wang.c` / `worker-liu.c` heart_beat）
  与玩家侧奖励落地。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kalevala.Character.Conn
  alias Kantele.Character.{PlayerMeta, Stats, Vitals}
  alias Kantele.Character.TransitDeliveryEvent
  alias Kantele.Communication
  alias Kantele.World.Room
  alias Kantele.World.TransitDelivery

  @delivery_spec %{
    worker: "王石匠",
    goods_id: "stone",
    goods_name: "石料",
    mark: "job_transit1",
    pay_divisor: 100,
    pay_multiplier: 300,
    exp_base: 1500,
    exp_span: 1500,
    pot_base: 1000,
    pot_span: 1000,
    score_base: 30,
    score_span: 20
  }

  defmodule FakeRoom do
    use GenServer

    def start_link({room_id, state, private}) do
      GenServer.start_link(__MODULE__, {room_id, state, private},
        name: {:global, {Kalevala.World.Room, room_id}}
      )
    end

    @impl true
    def init({room_id, state, private}) do
      {:ok,
       %{
         data: %Kantele.World.Room{
           id: room_id,
           key: String.split(room_id, ":") |> List.last(),
           zone_id: "test",
           state: state
         },
         private: Map.merge(%{characters: [], item_instances: []}, private)
       }}
    end
  end

  defp room_id, do: "test:a5i_delivery_#{System.unique_integer([:positive])}"

  defp owner(id, room) do
    %Kalevala.Character{
      id: id,
      name: "押货玩家",
      pid: self(),
      room_id: room
    }
  end

  defp cart(owner_id, amount) do
    %Instance{
      id: Instance.generate_id(),
      item_id: "clone_lib:cart",
      created_at: DateTime.utc_now(),
      meta: %{
        "goods/id" => "stone",
        "goods/name" => "石料",
        "goods/amount" => amount,
        "job/info" => "gw_stone",
        "job/owner" => owner_id,
        "owner_id" => owner_id
      }
    }
  end

  setup do
    room = room_id()

    case Communication.register("rooms:#{room}", Kantele.RoomChannel, room_id: room) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    opts = [character: %Kalevala.Character{id: "sub-a5i-delivery", room_id: room}]
    :ok = Communication.subscribe("rooms:#{room}", opts)
    on_exit(fn -> Communication.unsubscribe("rooms:#{room}", opts) end)

    %{room: room}
  end

  test "owner 不在场 / 无货 → 不收货", %{room: room} do
    {:ok, _} = FakeRoom.start_link({room, %{}, %{item_instances: [cart("absent", 100)]}})
    assert :skip = TransitDelivery.scan(room, @delivery_spec, fn _ -> 1 end)

    {:ok, _} =
      FakeRoom.start_link({
        room <> "_empty",
        %{},
        %{item_instances: [cart("owner", 0)], characters: [owner("owner", room <> "_empty")]}
      })

    assert :skip = TransitDelivery.scan(room <> "_empty", @delivery_spec, fn _ -> 1 end)
  end

  test "收货：补货、付工钱、广播、发奖励事件、销毁车辆", %{room: room} do
    player = owner("owner-a5i", room)
    vehicle = cart(player.id, 3000)

    {:ok, _} =
      FakeRoom.start_link({
        room,
        %{"product/stone" => 500},
        %{item_instances: [vehicle], characters: [player]}
      })

    assert {:delivered, info} = TransitDelivery.scan(room, @delivery_spec, fn _ -> 1 end)
    assert info.owner_id == player.id
    assert info.amount == 3000
    assert info.own_job?

    assert Room.get_state_by_id(room, "product/stone") == 3500
    assert Room.item_instances_by_id(room) == []

    assert_receive {:room_message, msg}
    assert msg =~ "很好！很好！就卸到这里吧！"

    assert_receive %Event{topic: "transit/delivery"} = event
    assert event.data.rewards.coins == 9000
    assert event.data.rewards.exp == 1501
    assert event.data.job_info == "gw_stone"
  end

  test "他人代押：只付工钱不计 mark / 不清 job 标记", %{room: room} do
    player = owner("owner-a5i", room)

    vehicle = %{
      cart(player.id, 1000)
      | meta: Map.put(cart(player.id, 1000).meta, "job/owner", "other")
    }

    {:ok, _} =
      FakeRoom.start_link({room, %{}, %{item_instances: [vehicle], characters: [player]}})

    {:delivered, info} = TransitDelivery.scan(room, @delivery_spec, fn _ -> 1 end)
    refute info.own_job?

    assert_receive %Event{topic: "transit/delivery"} = event
    refute event.data.own_job?
  end

  test "王石匠工钱按 LPC 整数除法结算（amount / 100 * 300）", %{room: room} do
    player = owner("owner-wage", room)
    vehicle = cart(player.id, 3150)

    {:ok, _} =
      FakeRoom.start_link({
        room,
        %{"product/stone" => 0},
        %{item_instances: [vehicle], characters: [player]}
      })

    {:delivered, info} = TransitDelivery.scan(room, @delivery_spec, fn _ -> 1 end)
    assert info.rewards.coins == 9300
    assert_receive %Event{topic: "transit/delivery"} = event
    assert event.data.rewards.coins == 9300
  end

  test "玩家侧落地：奖励、清 job 标记、记 mark/job_transit1" do
    stats = %Stats{combat_exp: 100, potential: 200, score: 300}

    conn = %Conn{
      character: %Kalevala.Character{
        id: "integration:a5i-delivery",
        name: "押货玩家",
        meta: %PlayerMeta{
          stats: stats,
          vitals: %Vitals{},
          coins: 50,
          marks: %{"job/gw_stone" => 3000, "other" => 1},
          temp: %{"job/gw_cart" => 1}
        }
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }

    conn =
      TransitDeliveryEvent.run(conn, %Event{
        topic: "transit/delivery",
        data: %{
          goods_name: "石料",
          mark: "job_transit1",
          job_info: "gw_stone",
          own_job?: true,
          rewards: %{coins: 9000, exp: 1500, potential: 1000, score: 30}
        }
      })

    character = conn.private.update_character
    assert character.meta.stats.combat_exp == 1600
    assert character.meta.stats.potential == 1200
    assert character.meta.stats.score == 330
    assert character.meta.coins == 9050
    assert character.meta.marks["job/gw_stone"] == nil
    assert character.meta.marks["job_transit1"] == 1
    assert character.meta.marks["other"] == 1
    assert character.meta.temp["job/gw_cart"] == nil
  end
end
