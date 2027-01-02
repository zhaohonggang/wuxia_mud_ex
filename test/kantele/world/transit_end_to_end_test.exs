defmodule Kantele.World.TransitEndToEndTest do
  @moduledoc """
  A-5-i 下游端到端：监工领活 → 赶车到工部 → 工匠收货 → 玩家奖励落地。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, DriveCommand, MoveEvent, PlayerMeta, Stats, Vitals}
  alias Kantele.Communication
  alias Kantele.World.{Items, Loader, Room, TransitDelivery}

  defmodule FakeRoom do
    use GenServer

    def start_link({room_id, name, exits, state, private}) do
      GenServer.start_link(__MODULE__, {room_id, name, exits, state, private},
        name: {:global, {Kalevala.World.Room, room_id}}
      )
    end

    @impl true
    def init({room_id, name, exits, state, private}) do
      {:ok,
       %{
         data: %Kantele.World.Room{
           id: room_id,
           key: String.split(room_id, ":") |> List.last(),
           zone_id: "test",
           name: name,
           exits: exits,
           state: state
         },
         private: Map.merge(%{characters: [], item_instances: []}, private)
       }}
    end
  end

  defp player(room_id) do
    %Kalevala.Character{
      id: "integration:a5i-drive",
      name: "押货玩家",
      pid: self(),
      room_id: room_id,
      inventory: [],
      meta: %PlayerMeta{
        stats: %Stats{
          combat_exp: 100_000,
          score: 5_000,
          skills: %{"driving" => 100},
          mapped: %{},
          performs: MapSet.new()
        },
        vitals: %Vitals{},
        combat: Combat.new(),
        marks: %{"job/gw_stone" => 3000},
        temp: %{"job/gw_cart" => 1}
      }
    }
  end

  setup_all do
    item = Enum.find(Kantele.World.TestWorld.load().items, &(&1.id == "clone_lib:cart"))
    if item, do: Items.put(item.id, item)
    :ok
  end

  test "领活后赶车到工部石厂，工匠收货并落地奖励" do
    # 驾车失败率与成功后的忙乱率各占一次随机；固定为always-success/no-busy。
    Application.put_env(:ex_venture, :drive_rng, fn _ -> 100 end)

    on_exit(fn -> Application.delete_env(:ex_venture, :drive_rng) end)

    tag = System.unique_integer([:positive])
    origin = "test:a5i_drive_origin_#{tag}"
    dest = "test:a5i_drive_dest_#{tag}"

    {:ok, _} =
      FakeRoom.start_link({
        origin,
        "采石场",
        [%{exit_name: "north", end_room_id: dest}],
        %{"product/stone" => 1000},
        %{}
      })

    {:ok, _} = FakeRoom.start_link({dest, "工部石厂", [], %{"product/stone" => 100}, %{}})

    for room <- [origin, dest] do
      case Communication.register("rooms:#{room}", Kantele.RoomChannel, room_id: room) do
        :ok -> :ok
        {:error, :already_registered} -> :ok
      end
    end

    cart = %Instance{
      id: Instance.generate_id(),
      item_id: "clone_lib:cart",
      created_at: DateTime.utc_now(),
      meta: %{
        "goods/id" => "stone",
        "goods/name" => "石料",
        "goods/amount" => 3000,
        "job/info" => "gw_stone",
        "job/owner" => "integration:a5i-drive",
        "owner_id" => "integration:a5i-drive"
      }
    }

    :ok = Room.add_item(origin, cart)

    conn = %Conn{
      character: player(origin),
      private: %Conn.Private{room: %Room{id: origin}, channel_changes: []},
      output: []
    }

    # drive 只提交移动请求；真正的过门由 MoveEvent 完成，车辆随后跟随。
    conn = DriveCommand.run(conn, %{"vehicle" => "大车", "direction" => "n"})
    driving = conn.private.update_character || conn.character

    assert driving.room_id == origin
    assert driving.meta.temp["drive/pending"]["instance_id"] == cart.id

    conn = %{conn | character: driving, private: %{conn.private | update_character: nil}}
    conn = MoveEvent.commit(conn, %{data: %{to: dest, exit_name: "north"}})

    arrived = conn.private.update_character || conn.character
    assert arrived.room_id == dest
    assert arrived.meta.temp["drive/pending"] == nil
    assert Room.item_instances_by_id(origin) == []
    assert [moved] = Room.item_instances_by_id(dest)
    assert moved.id == cart.id

    spec = %{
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

    # 把玩家放进目的房间的角色快照（模拟玩家跟随车辆到达后的房间状态）。
    # 注意：:sys.replace_state/2 的 fun 在目标房间进程内执行，角色必须在
    # 闭包外构造，否则 pid 会变成房间进程而不是测试进程。
    arrived_snapshot = arrived

    :sys.replace_state(:global.whereis_name({Kalevala.World.Room, dest}), fn state ->
      put_in(state.private.characters, [arrived_snapshot])
    end)

    assert {:delivered, _} = TransitDelivery.scan(dest, spec, fn _ -> 1 end)
    assert Room.get_state_by_id(dest, "product/stone") == 3100
    assert Room.item_instances_by_id(dest) == []

    assert_receive %Kalevala.Event{topic: "transit/delivery"} = event
    assert event.data.rewards.coins == 9000
  end
end
