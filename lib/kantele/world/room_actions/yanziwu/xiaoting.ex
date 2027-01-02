defmodule Kantele.World.RoomActions.Yanziwu.Xiaoting do
  @moduledoc """
  `d/yanziwu/xiaoting.c` 的 `do_sit` / `do_tap` / `delete_served` 与
  `d/yanziwu/npc/susu.c::serve_tea` —— 晓寒厅落座、敲桌唤茶、素素上茶。

  LPC 原文要点：

  - `do_sit("chair")`：已坐 →「你已经有了个座位了。」；否则 `set_temp("marks/sit", 1)`
    并写「你找了个空位座下，等着上茶。」
  - `do_tap("desk"|"table")`：
    1. 不在场 `present("su su", environment(me))` →「你敲了敲桌子，却还是没人理你…」；
    2. 未 `marks/sit` →「你敲了敲桌子，却发现素素看着你直笑…」；
    3. `susu->query_temp("marks/served")` →「素素不耐烦地对$N说道：我这里忙着呢！」；
    4. 否则广播招呼 → `susu->serve_tea(me)` → `susu->set_temp("marks/served", 1)` →
       `call_out("delete_served", 5, susu)`。
  - `serve_tea(who)`：`can_supply < 1` → 抱歉文案；否则 `can_supply - 1`，
    向房间地上放 `yanziwu/obj/cha` 与 `yanziwu/obj/gao` 各一件，各播一句 vision。
  - `valid_leave`：任何方向离开都 `delete_temp("marks/sit")` / `delete_temp("tea_cup")`
    （由 `Kantele.World.RoomLeaveHandlers` 承担）。

  ## 端口映射

  素素是晓寒厅唯一常驻 NPC，其 `marks/served` 与 `can_supply` 落在房间 state
  （`Room.get_state_by_id/2` / `put_state_by_id/3`），初值 `can_supply = 15`
  由 `yanziwu.ucl` `rooms.xiaoting.state` 承载；`reset()` 时的补满等价为房间 state
  缺省回到 15。`delete_served` 由 `:timer.apply_after/4` 5 秒后清 `marks/served`。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @susu_names ["素素", "su su", "su"]
  @sit_key "marks/sit"
  @served_key "marks/served"
  @supply_key "can_supply"
  @default_supply 15
  @served_ms 5_000

  @impl true
  def run(conn, %{verb: verb, trailing: arg, room_id: room_id}) do
    arg = arg |> to_string() |> String.trim()

    case {verb, arg} do
      {"do_sit", "chair"} -> do_sit(conn)
      {"do_tap", arg} when arg in ["desk", "table"] -> do_tap(conn, room_id)
      _ -> :not_handled
    end
  end

  defp do_sit(conn) do
    character = current(conn)

    if PlayerMeta.get_temp(character.meta, @sit_key) do
      Helpers.render_to_player(conn, "你已经有了个座位了。\n")
    else
      character = %{character | meta: PlayerMeta.put_temp(character.meta, @sit_key, 1)}

      conn
      |> put_character(character)
      |> Helpers.render_to_player("你找了个空位座下，等着上茶。\n")
    end
  end

  defp do_tap(conn, room_id) do
    cond do
      not susu_present?(conn) ->
        Helpers.render_to_player(
          conn,
          "你敲了敲桌子，却还是没人理你。你突然感觉自己很无聊。\n"
        )

      !PlayerMeta.get_temp(current(conn).meta, @sit_key) ->
        Helpers.render_to_player(
          conn,
          "你敲了敲桌子，却发现素素看着你直笑，你突然感觉自己很愚蠢。\n"
        )

      served?(conn, room_id) ->
        Helpers.broadcast_vision(conn, room_id, "素素不耐烦地对$N说道：我这里忙着呢！\n")

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, "$N端坐在桌前，轻轻扣了下桌面，素素一笑，过来招呼。\n")
        |> serve_tea(room_id)
        |> set_served(room_id)
        |> schedule_delete_served(room_id)
    end
  end

  @doc "`d/yanziwu/npc/susu.c::serve_tea/1` 的玩家侧等价实现。"
  def serve_tea(conn, room_id) do
    supply = supply_of(conn, room_id)

    if supply < 1 do
      Helpers.broadcast_vision(
        conn,
        room_id,
        "素素抱歉的对$N道：现在暂时没有了，过会儿再来吧。\n"
      )
    else
      conn = put_supply(conn, room_id, supply - 1)

      conn
      |> drop_room_item(room_id, "yanziwu:cha")
      |> Helpers.broadcast_vision(room_id, "素素拿出一个小茶壶，沏上一杯香浓的碧螺春．\n")
      |> drop_room_item(room_id, "yanziwu:gao")
      |> Helpers.broadcast_vision(room_id, "素素拿出一碟精致的四色点心，放在桌上．\n")
    end
  end

  @doc "`call_out(\"delete_served\", 5, susu)` 的定时清理。"
  def fire_delete_served(room_id) when is_binary(room_id) do
    if Room.get_state_by_id(room_id, @served_key) do
      Room.delete_state_by_id(room_id, @served_key)
    end

    :ok
  end

  # 生产走房间 state；单测可注入 conn.private[:yanziwu_xiaoting_can_supply] /
  # conn.private[:yanziwu_xiaoting_served]（无房间进程时 Room state 不可用）。
  defp supply_of(conn, room_id) do
    case Map.get(conn.private || %{}, :yanziwu_xiaoting_can_supply) do
      value when is_integer(value) ->
        value

      _ ->
        case Room.get_state_by_id(room_id, @supply_key) do
          value when is_integer(value) -> value
          _ -> @default_supply
        end
    end
  end

  defp put_supply(conn, room_id, value) do
    Room.put_state_by_id(room_id, @supply_key, value)
    %{conn | private: Map.put(conn.private, :yanziwu_xiaoting_can_supply, value)}
  end

  defp served?(conn, room_id) do
    case Map.get(conn.private || %{}, :yanziwu_xiaoting_served) do
      value when not is_nil(value) -> value
      _ -> Room.get_state_by_id(room_id, @served_key)
    end
  end

  defp set_served(conn, room_id) do
    Room.put_state_by_id(room_id, @served_key, 1)
    %{conn | private: Map.put(conn.private, :yanziwu_xiaoting_served, 1)}
  end

  defp drop_room_item(conn, room_id, item_id) do
    case ItemDef.fetch(item_id) do
      {:ok, _item} ->
        instance = %Kalevala.World.Item.Instance{
          id: Kalevala.World.Item.Instance.generate_id(),
          item_id: item_id,
          created_at: DateTime.utc_now()
        }

        Room.add_item(room_id, instance)
        conn

      _ ->
        conn
    end
  end

  defp schedule_delete_served(conn, room_id) do
    :timer.apply_after(@served_ms, __MODULE__, :fire_delete_served, [room_id])
    conn
  end

  defp susu_present?(conn) do
    Enum.any?(Room.characters_for_conn(conn), fn c ->
      c.name in @susu_names or
        Enum.any?(Map.get(c.meta || %{}, :aliases) || [], &(&1 in @susu_names))
    end)
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
