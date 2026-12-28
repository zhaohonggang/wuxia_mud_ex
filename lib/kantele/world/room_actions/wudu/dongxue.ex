defmodule Kantele.World.RoomActions.Wudu.Dongxue do
  @moduledoc """
  #65 `d/wudu/dongxue.c` 洞穴：点火把、插铜牌、爬岩壁、点起火折。

  LPC 四个 `add_action` 与 `call_out("precreate", 20)`：

  - `use fire` → 火折不够亮，需找火把；
  - `fire|dian "huo ba"` → 点起火把，置 `temp fire_huoba = 1`、房间 `lit = 1`、
    销毁火把，20 秒后 `precreate` 熄灭；
  - `insert "tong pai"` → 需 `fire_huoba >= 1`，销毁铜牌、广播到 `wudu:mishi`、
    清火把标记并移入密室；
  - `climb "岩壁" / "wall"` → 移至 `wudu:wandu3` 并广播。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Wudu.Common

  @room_id "wudu:dongxue"
  @lit_key "lit"
  @fire_flag "fire_huoba"
  @torch_seconds 20

  @lit_description "这是一个狭窄的洞穴，四周石壁湿漉漉的，长满了青苔。你仔细\n" <>
                     "观察一下四周的情况，发现洞内深处有一块石壁非常平整，象是有人\n" <>
                     "力的痕迹，正中间有一个扁扁的小孔，好象可以插入(insert)什么东\n" <>
                     "西试试。\n"

  @impl true
  def run(conn, %{verb: verb, trailing: arg, room_id: @room_id}) do
    arg = String.trim(arg)

    case verb do
      "use" -> do_use(conn, arg)
      "fire" -> do_fire(conn, arg)
      "insert" -> do_insert(conn, arg)
      "climb" -> do_climb(conn, arg)
      _ -> :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp do_use(conn, "fire") do
    if Common.carries?(Common.current(conn), "fire") do
      Common.render(conn, "你点燃了火折，可是洞穴里实在太黑了，一支火折远不够，看来要找支火把才行。\n\n")
    else
      :not_handled
    end
  end

  defp do_use(_conn, _arg), do: :not_handled

  defp do_fire(conn, "huo ba") do
    character = Common.current(conn)

    if Common.carried_instance(character, "huo ba") do
      conn =
        conn
        |> Common.vision(@room_id, "$N“嚓”的一声点亮一支火把！\n\n")
        |> Common.vision(@room_id, "刹那间四周被照得清清楚楚！\n")
        |> Common.put_temp(@fire_flag, 1)
        |> then(fn c ->
          Room.put_state_by_id(@room_id, @lit_key, 1)
          c
        end)
        |> consume_torch()

      schedule_precreate(conn)
    else
      Common.render(conn, "你身上没有这样东西。\n")
    end
  end

  defp do_fire(conn, _arg), do: Common.render(conn, "你想点燃什么？\n")

  defp do_insert(conn, arg) do
    character = Common.current(conn)

    cond do
      not Common.truthy?(Map.get(Common.temp(character), @fire_flag)) ->
        Common.render(conn, "四周黑漆漆的，什么也看不见啊……\n")

      arg != "tong pai" ->
        Common.render(conn, "你要插入什么？\n")

      not Common.carries?(character, "tong pai") ->
        Common.render(conn, "你身上没有这样东西啊！\n")

      true ->
        name = to_string(character.name)

        conn
        |> Common.vision(@room_id, "$N试着将铜牌插入石壁上的小孔中！\n\n")
        |> Common.vision(@room_id, "忽然一阵隆隆的剧烈震动，$N只觉得一阵天旋地转！\n\n")
        |> Common.consume_items(["tong pai"])
        |> then(fn c ->
          Room.tell_room(%Room{id: "wudu:mishi"}, "#{name}忽然从室顶缝隙中滑了进来。\n")
          c
        end)
        |> Common.vision(@room_id, "$N忽然觉得脚下一空，竟掉了下去！\n\n")
        |> Common.delete_temp(@fire_flag)
        |> then(fn c ->
          Room.put_state_by_id(@room_id, @lit_key, nil)
          c
        end)
        |> Helpers.move_to("wudu:mishi")
    end
  end

  defp do_climb(conn, arg) when arg in ["岩壁", "wall"] do
    character = Common.current(conn)
    name = to_string(character.name)

    conn
    |> Common.vision(@room_id, "$N小心翼翼的攀着岩壁上突出的石笋爬了下去。\n\n")
    |> then(fn c ->
      Room.tell_room(%Room{id: "wudu:wandu3"}, "#{name}从岩壁上爬了下来。\n")
      c
    end)
    |> Helpers.move_to("wudu:wandu3")
  end

  defp do_climb(conn, _arg), do: Common.render(conn, "你要爬什么？\n")

  defp consume_torch(conn) do
    character = Common.current(conn)

    case Common.carried_instance(character, "huo ba") do
      nil ->
        conn

      instance ->
        put_character(conn, %{
          character
          | inventory: Enum.reject(character.inventory || [], &(&1.id == instance.id))
        })
    end
  end

  defp schedule_precreate(conn) do
    :timer.apply_after(@torch_seconds * 1000, __MODULE__, :precreate, [])
    conn
  end

  @doc "LPC `precreate(ob)`：20 秒后火把熄灭、恢复黑暗描述。"
  def precreate do
    Room.tell_room(%Room{id: @room_id}, "光线忽的一暗，火把熄灭了，四周又变得一片漆黑！\n\n")
    Room.put_state_by_id(@room_id, @lit_key, nil)
    :ok
  end

  @doc "当前洞穴描述（供 `Room.dynamic_long/3` 取用）。"
  def lit_description, do: @lit_description
end
