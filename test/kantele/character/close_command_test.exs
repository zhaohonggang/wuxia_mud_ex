defmodule Kantele.Character.CloseCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.CloseCommand
  alias Kantele.World.DoorState

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:room"),
      inventory: [],
      meta: %Kantele.Character.PlayerMeta{
        vitals: %Kantele.Character.Vitals{},
        stats: %Kantele.Character.Stats{},
        combat: Kantele.Character.Combat.new()
      }
    }
  end

  # LPC 门条目形状（room.c set_door 字符串形态）：id = [dir, name, "door"]
  defp door(name, opts \\ []) do
    dir = Keyword.get(opts, :dir, "north")
    # LPC 位值：1=DOOR_CLOSED，0=开着的
    status = if Keyword.get(opts, :closed, false), do: 1, else: 0

    %{
      name: name,
      id: Keyword.get(opts, :id, [dir, name, "door"]),
      other_side_dir: Keyword.get(opts, :other_side_dir, "south"),
      status: status
    }
  end

  defp conn_with_doors(p, doors) do
    conn = build_conn(p)
    %{conn | private: Map.merge(conn.private, %{close_no_door_state: true, close_doors: doors})}
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  # §61 同款：从 channel_changes 取本房 vision publish 文本（$N 已归一为 {npc}）
  defp vision_texts(conn, room_id \\ "test:room") do
    Enum.flat_map(conn.private.channel_changes || [], fn
      {:publish, channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun}
      when channel == "rooms:" <> room_id ->
        [text]

      {:publish, channel, text, _opts, _fun}
      when is_binary(text) and channel == "rooms:" <> room_id ->
        [text]

      _ ->
        []
    end)
  end

  describe "close 命令（夹具门表路径）" do
    test "关已开的门：房间广播「$N将<name>关上。」" do
      conn =
        CloseCommand.run(conn_with_doors(player(), %{"north" => door("木门")}), %{
          "target" => "north"
        })

      assert vision_texts(conn) == ["{npc}将木门关上。\n"]
      assert output_text(conn) == ""
    end

    test "无此门：你要关闭什么？" do
      conn = CloseCommand.run(conn_with_doors(player(), %{}), %{"target" => "north"})

      assert output_text(conn) == "你要关闭什么？\n"
      assert vision_texts(conn) == []
    end

    test "已关的门：LPC 文案「<name>已经是关着的了。」" do
      conn =
        CloseCommand.run(
          conn_with_doors(player(), %{"north" => door("木门", closed: true)}),
          %{"target" => "north"}
        )

      assert output_text(conn) == "木门已经是关着的了。\n"
      assert vision_texts(conn) == []
    end

    test "按中文名/id 别名匹配（非方向键）" do
      doors = %{"north" => door("木门")}

      conn_name = CloseCommand.run(conn_with_doors(player(), doors), %{"target" => "木门"})
      assert vision_texts(conn_name) == ["{npc}将木门关上。\n"]

      conn_id = CloseCommand.run(conn_with_doors(player(), doors), %{"target" => "door"})
      assert vision_texts(conn_id) == ["{npc}将木门关上。\n"]
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("close north")
      assert parsed.module == CloseCommand
    end
  end

  describe "close 命令（真实路径：无门房间）" do
    test "未注册房间恒「你要关闭什么？」（与 LPC 无门房一致）" do
      conn = CloseCommand.run(build_conn(player()), %{"target" => "north"})

      assert output_text(conn) == "你要关闭什么？\n"
    end
  end

  describe "DoorState.resolve/2" do
    test "无此房时 resolve 恒 :not_found（命令层夹具路径另测）" do
      assert DoorState.resolve("test:door-no-room", "north") == :not_found
    end
  end

  describe "DoorState 真实房间路径（双侧同步）" do
    # 轻量假房间：state.data 带 exits/doors，Room.update_data/2 走 :sys.replace_state
    defmodule DoorRoom do
      use GenServer

      def start_link({room_id, data}) do
        GenServer.start_link(__MODULE__, data, name: {:global, {Kalevala.World.Room, room_id}})
      end

      def init(data),
        do: {:ok, %{data: data, private: %{characters: [], item_instances: []}}}
    end

    setup do
      room_a = "test:door-a-#{System.unique_integer([:positive])}"
      room_b = "test:door-b-#{System.unique_integer([:positive])}"

      data_a = %{
        exits: [%{exit_name: "north", end_room_id: room_b}],
        doors: %{
          "north" => door("木门", dir: "north", other_side_dir: "south")
        }
      }

      data_b = %{
        exits: [%{exit_name: "south", end_room_id: room_a}],
        doors: %{
          "south" => door("木门", dir: "south", other_side_dir: "north")
        }
      }

      {:ok, _} = DoorRoom.start_link({room_a, data_a})
      {:ok, _} = DoorRoom.start_link({room_b, data_b})

      on_exit(fn ->
        for id <- [room_a, room_b] do
          case :global.whereis_name({Kalevala.World.Room, id}) do
            pid when is_pid(pid) -> GenServer.stop(pid)
            _ -> :ok
          end
        end
      end)

      {:ok, room_a: room_a, room_b: room_b}
    end

    test "resolve 精确方向与别名（真实房间）", ctx do
      assert {:ok, "north", _} = DoorState.resolve(ctx.room_a, "north")
      assert {:ok, "north", _} = DoorState.resolve(ctx.room_a, "木门")
      assert {:ok, "north", _} = DoorState.resolve(ctx.room_a, "door")
      assert DoorState.resolve(ctx.room_a, "south") == :not_found
    end

    test "close 双侧同步：本侧与对岸同关；重关报「已经是关着的了」", ctx do
      assert {:ok, "north", %{name: "木门"}} = DoorState.close(ctx.room_a, "north")

      # LPC DOOR_CLOSED 位
      assert DoorState.doors(ctx.room_a)["north"].status == 1
      assert DoorState.doors(ctx.room_b)["south"].status == 1

      assert {:error, "木门已经是关着的了。\n"} = DoorState.close(ctx.room_a, "north")
    end

    test "open 双侧同步回去；重开报「已经是开着的了」", ctx do
      assert {:ok, "north", _} = DoorState.close(ctx.room_a, "north")
      assert {:ok, "north", _} = DoorState.open(ctx.room_a, "north")

      # 开着的：status 清 CLOSED 位
      assert DoorState.doors(ctx.room_a)["north"].status == 0
      assert DoorState.doors(ctx.room_b)["south"].status == 0

      assert {:error, "木门已经是开着的了。\n"} = DoorState.open(ctx.room_a, "north")
    end

    test "无门方向的 open/close 报「这个方向没有门。」", ctx do
      assert {:error, "这个方向没有门。\n"} = DoorState.close(ctx.room_a, "east")
      assert {:error, "这个方向没有门。\n"} = DoorState.open(ctx.room_a, "east")
    end
  end
end
