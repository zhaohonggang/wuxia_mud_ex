defmodule Kantele.Character.DriveCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kalevala.World.Item.Instance
  alias Kantele.Character.Combat
  alias Kantele.Character.DriveCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.{Items, Loader, Room}

  defmodule FakeRoom do
    use GenServer

    def start_link({room_id, characters}) do
      GenServer.start_link(__MODULE__, {room_id, characters},
        name: {:global, {Kalevala.World.Room, room_id}}
      )
    end

    @impl true
    def init({room_id, characters}) do
      {:ok,
       %{
         data: %Kantele.World.Room{id: room_id, key: "drive_test"},
         private: %{characters: characters, item_instances: []}
       }}
    end
  end

  setup_all do
    item = Enum.find(Kantele.World.TestWorld.load().items, &(&1.id == "clone_lib:cart"))
    if item, do: Items.put(item.id, item)
    :ok
  end

  defp player() do
    vitals = %Vitals{
      jing: 2000,
      jingli: 2000,
      neili: 9000,
      max_neili: 10000,
      max_jingli: 2000,
      qi: 5000,
      max_qi: 5000
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      mapped: %{},
      performs: MapSet.new(),
      combat_exp: 1000,
      score: 0,
      potential: 100,
      weiwang: 0
    }

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat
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

  describe "drive 命令" do
    test "缺少参数提示" do
      p = player()
      conn = DriveCommand.run(build_conn(p), %{})
      text = output_text(conn)

      assert text =~ "你要赶什么"
    end

    test "缺少方向参数按 LPC 提示" do
      p = player()

      conn = DriveCommand.run(build_conn(p), %{"vehicle" => "马车"})
      assert output_text(conn) =~ "你要往哪个方向赶？\n"

      conn = DriveCommand.run(build_conn(p), %{"vehicle" => "马车", "direction" => ""})
      assert output_text(conn) =~ "你要往哪个方向赶？\n"
    end

    test "空车辆按 LPC 提示" do
      p = player()
      conn = DriveCommand.run(build_conn(p), %{"vehicle" => "", "direction" => "n"})
      assert output_text(conn) =~ "你要赶什么？\n"
    end

    test "身上没有载具报错" do
      p = player()
      conn = DriveCommand.run(build_conn(p), %{"vehicle" => "马车", "direction" => "n"})
      text = output_text(conn)

      assert text =~ "这里没有这样东西让你赶"
    end

    test "LPC 驾车失败率命中时只广播并设置 busy" do
      room_id = "test:drive_fail_#{System.unique_integer([:positive])}"
      {:ok, _} = FakeRoom.start_link({room_id, []})

      Application.put_env(:ex_venture, :drive_rng, fn _ -> 1 end)
      on_exit(fn -> Application.delete_env(:ex_venture, :drive_rng) end)

      p = %{player() | room_id: room_id}

      cart = %Instance{
        id: Instance.generate_id(),
        item_id: "clone_lib:cart",
        created_at: DateTime.utc_now(),
        meta: %{"owner_id" => p.id}
      }

      :ok = Room.add_item(room_id, cart)

      conn = DriveCommand.run(build_conn(p), %{"vehicle" => "大车", "direction" => "n"})
      updated = conn.private.update_character || conn.character

      assert Combat.busy?(updated.meta.combat)
      assert conn.events == []
      assert Room.item_instances_by_id(room_id) == [cart]
    end

    test "车主同房间时按 LPC 给出带姓名的拒绝语" do
      room_id = "test:drive_owner_#{System.unique_integer([:positive])}"
      {:ok, _} = FakeRoom.start_link({room_id, [%{id: "other-1", name: "李四"}]})

      p = %{player() | room_id: room_id}

      cart = %Instance{
        id: Instance.generate_id(),
        item_id: "clone_lib:cart",
        created_at: DateTime.utc_now(),
        meta: %{"owner_id" => "other-1"}
      }

      :ok = Room.add_item(room_id, cart)

      conn = DriveCommand.run(build_conn(p), %{"vehicle" => "大车", "direction" => "n"})

      assert output_text(conn) =~ "这是李四的车，你乱动什么？\n"
      assert Room.item_instances_by_id(room_id) == [cart]
    end

    test "drive 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("drive 马车 west")
      assert parsed.module == DriveCommand
      assert parsed.params["vehicle"] == "马车"
      assert parsed.params["direction"] == "west"
    end

    test "赶车 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("赶车 马车 west")
      assert parsed.module == DriveCommand
      assert parsed.params["vehicle"] == "马车"
    end
  end
end
