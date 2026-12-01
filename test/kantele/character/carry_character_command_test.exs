defmodule Kantele.Character.CarryCharacterCommandTest do
  @moduledoc """
  GAP #962：`get` / `drop` / `give` 的**角色对象**分支
  （LPC `cmds/std/get.c` / `drop.c` / `give.c`）。

  覆盖：

  - `get <昏迷者>` → 背起来（`meta.carrying` + 反查表 + 「扶了起来背在背上」）；
  - `get all` **不**捡角色（LPC `if (inv[i]->is_character()) continue;`）；
  - `get <活体>` 仍按「你附近没有这样东西」；
  - `drop <昏迷者>` → 放下（「从背上放了下来，躺在地上」）；
  - `give <昏迷者> to <NPC>` → 发 `room/give_carried_character`；
  - `give <昏迷者> to <昏迷 NPC>` → 「你还是得等人家醒了再说吧」。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kantele.Character.Carry
  alias Kantele.Character.ItemCommand
  alias Kantele.Character.GiveCommand
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals

  @room "test:carry_room"

  setup do
    Carry.reset()
    :ok
  end

  describe "get" do
    test "昏迷女子可被背起" do
      conn = conn()
      conn = ItemCommand.get(conn, %{"item_name" => "韦春芳"})

      assert [entry] = Carry.carrying(current(conn))
      assert entry.name == "韦春芳"
      assert Carry.carried?("npc:woman")

      assert Enum.any?(publishes(conn), &(&1 =~ "扶了起来背在背上"))
    end

    test "活体 NPC 不能被捡（你附近没有这样东西）" do
      conn = conn(characters: [woman(%{id: "npc:alive", name: "活人", awake: true})])
      conn = ItemCommand.get(conn, %{"item_name" => "活人"})

      assert Carry.carrying(current(conn)) == []
      assert text(conn) =~ "你附近没有这样东西"
    end

    test "已被人背着的人不能再被捡" do
      Carry.mark(%{id: "npc:woman", name: "韦春芳"}, %{id: "other"})

      conn = conn()
      conn = ItemCommand.get(conn, %{"item_name" => "韦春芳"})

      assert Carry.carrying(current(conn)) == []
      assert text(conn) =~ "你附近没有这样东西"
    end

    test "get all 不捡角色（LPC get.c 的 is_character 跳过）" do
      conn = conn()
      conn = ItemCommand.get(conn, %{"item_name" => "all"})

      assert Carry.carrying(current(conn)) == []
    end

    test "缺名字时不崩" do
      conn = conn()
      conn = ItemCommand.get(conn, %{"item_name" => "不存在的人"})

      assert Carry.carrying(current(conn)) == []
    end
  end

  describe "drop" do
    test "放下背着的昏迷女子" do
      conn = conn()
      conn = ItemCommand.get(conn, %{"item_name" => "韦春芳"})
      assert Carry.carried?("npc:woman")

      conn = ItemCommand.drop(conn, %{"item_name" => "韦春芳"})

      assert Carry.carrying(current(conn)) == []
      refute Carry.carried?("npc:woman")
      assert Enum.any?(publishes(conn), &(&1 =~ "从背上放了下来，躺在地上"))
    end

    test "身上没有这个人 → 你身上没有这样东西" do
      conn = conn()
      conn = ItemCommand.drop(conn, %{"item_name" => "韦春芳"})

      assert text(conn) =~ "你身上没有这样东西"
    end
  end

  describe "give" do
    test "把背着的女子交给活体 NPC → 发 room/give_carried_character" do
      conn =
        conn(
          characters: [
            woman(),
            npc(%{id: "ouyang_ouyangke", name: "欧阳克", gender: "男性"})
          ]
        )

      conn = ItemCommand.get(conn, %{"item_name" => "韦春芳"})
      conn = GiveCommand.run(conn, %{"rest" => "韦春芳 to 欧阳克"})

      topics =
        conn.private.channel_changes
        |> Enum.map(fn
          {:publish, _ch, _msg, _opts, _fun} -> nil
          other -> other
        end)
        |> Enum.reject(&is_nil/1)

      # 事件走 conn.events 队列（`Kalevala.Character.Conn.event/4`）
      assert Enum.any?(events(conn), &(&1.topic == "room/give_carried_character"))
      assert topics == []
    end

    test "目标 NPC 处于昏迷 → 你还是得等人家醒了再说吧" do
      conn =
        conn(
          characters: [
            woman(),
            npc(%{id: "npc:sleeping", name: "睡着的", dead: true})
          ]
        )

      conn = ItemCommand.get(conn, %{"item_name" => "韦春芳"})
      conn = GiveCommand.run(conn, %{"rest" => "韦春芳 to 睡着的"})

      assert text(conn) =~ "你还是得等人家醒了再说吧"
      refute Enum.any?(events(conn), &(&1.topic == "room/give_carried_character"))
    end

    test "自己给自己 → 你自己给自己东西干吗" do
      me = %Character{
        id: "player-1",
        name: "张三",
        pid: self(),
        room_id: @room,
        inventory: [],
        meta: %NonPlayerMeta{vitals: Vitals.new()}
      }

      conn = conn(characters: [woman(), me])
      conn = ItemCommand.get(conn, %{"item_name" => "韦春芳"})
      conn = GiveCommand.run(conn, %{"rest" => "韦春芳 to 张三"})

      assert text(conn) =~ "你自己给自己东西干吗"
    end
  end

  # ---- fixtures ----

  defp conn(opts \\ []) do
    characters = Keyword.get(opts, :characters, [woman()])

    # 两个取数口径并存：
    #   `Room.characters_for_conn/1` 读 `conn.private.room.characters`（顶层）
    #   `GiveCommand.get_room/1` + `find_character_in_room/2` 读 `room.private.characters`
    room = %{
      id: @room,
      items: [],
      characters: characters,
      private: %{characters: characters, item_instances: []}
    }

    %Conn{
      character: player(),
      private: %Conn.Private{room: room, channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp player do
    %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: @room,
      inventory: [],
      meta: %PlayerMeta{vitals: Vitals.new()}
    }
  end

  # 昏迷女子：`temp["block_msg/all"] == 1`（LPC `unconcious()` 同时置位）。
  # `awake: true` 表示活体（没有该标记）。
  defp woman(overrides \\ %{}) do
    %Character{
      id: Map.get(overrides, :id, "npc:woman"),
      name: Map.get(overrides, :name, "韦春芳"),
      pid: self(),
      room_id: @room,
      inventory: [],
      meta: %NonPlayerMeta{
        vitals: Vitals.new(),
        gender: Map.get(overrides, :gender, "女性"),
        age: Map.get(overrides, :age, 20),
        temp: if(Map.get(overrides, :awake, false), do: %{}, else: %{"block_msg/all" => 1}),
        stats: %Kantele.Character.Stats{per: 30}
      }
    }
  end

  defp npc(overrides) do
    dead? = Map.get(overrides, :dead, false)

    %Character{
      id: overrides.id,
      name: overrides.name,
      # 与玩家区分开：`GiveCommand` 用 `pid` 判定「自己给自己」
      pid: :c.pid(0, 2, 0),
      room_id: @room,
      inventory: [],
      meta: %NonPlayerMeta{
        vitals: Vitals.new(),
        gender: Map.get(overrides, :gender, "男性"),
        age: 27,
        temp: if(dead?, do: %{"block_msg/all" => 1}, else: %{}),
        stats: %Kantele.Character.Stats{per: 30}
      }
    }
  end

  defp current(conn), do: conn.private.update_character || conn.character

  defp events(conn), do: conn.events

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _channel, msg, _options, _fun} -> msg.data.text end)
  end

  defp text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
      _ -> []
    end)
    |> Enum.join("")
  end
end
