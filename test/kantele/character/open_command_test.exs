defmodule Kantele.Character.OpenCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.OpenCommand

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

    %{
      conn
      | private:
          Map.merge(conn.private, %{
            close_no_door_state: true,
            close_doors: doors,
            open_no_item_open: true
          })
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

  describe "open 命令（夹具门表路径）" do
    test "打开已关的门：房间广播「$N将<name>打开。」" do
      conn =
        OpenCommand.run(
          conn_with_doors(player(), %{"north" => door("木门", closed: true)}),
          %{"target" => "north"}
        )

      assert vision_texts(conn) == ["{npc}将木门打开。\n"]
      assert output_text(conn) == ""
    end

    test "无此门：你要打开什么？" do
      conn = OpenCommand.run(conn_with_doors(player(), %{}), %{"target" => "north"})

      assert output_text(conn) == "你要打开什么？\n"
      assert vision_texts(conn) == []
    end

    test "已开的门：LPC 文案「<name>已经是开着的了。」" do
      conn =
        OpenCommand.run(conn_with_doors(player(), %{"north" => door("木门")}), %{
          "target" => "north"
        })

      assert output_text(conn) == "木门已经是开着的了。\n"
      assert vision_texts(conn) == []
    end

    test "按中文名/id 别名匹配（非方向键）" do
      doors = %{"north" => door("铜门", closed: true)}

      conn_name = OpenCommand.run(conn_with_doors(player(), doors), %{"target" => "铜门"})
      assert vision_texts(conn_name) == ["{npc}将铜门打开。\n"]

      conn_id = OpenCommand.run(conn_with_doors(player(), doors), %{"target" => "door"})
      assert vision_texts(conn_id) == ["{npc}将铜门打开。\n"]
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("open north")
      assert parsed.module == OpenCommand
    end
  end

  describe "open 命令（真实路径：无门房间）" do
    test "未注册房间恒「你要打开什么？」（与 LPC 无门房一致）" do
      base = build_conn(player())
      conn = %{base | private: Map.put(base.private, :open_no_item_open, true)}
      conn = OpenCommand.run(conn, %{"target" => "north"})

      assert output_text(conn) == "你要打开什么？\n"
    end
  end
end
