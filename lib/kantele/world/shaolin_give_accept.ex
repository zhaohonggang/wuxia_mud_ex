defmodule Kantele.World.ShaolinGiveAccept do
  @moduledoc """
  少林汉水船夫（`npc/chuanfu1.c`、`npc/chuanfu2.c`）与狱卒（`npc/yu-zu.c`）的
  `accept_object/2` 延时回调。

  ## 船夫 `goto_peer(object ob, object *obs)`（10 秒后）

  LPC `accept_object` 要求同房间有 `query_temp("owner") == who` 的货物物件；
  交 >=1000 银后玩家与货物一起移到 `shaolin:hanshuim`，10 秒后 `goto_peer`
  把玩家送到对岸（`chuanfu1` → `hanshui2`，`chuanfu2` → `hanshui1`）并
  播「船终于到了对岸。你走下船来，船上的活计将你的货都拉了下来。」

  ex 未建模地面货物的 `owner` temp，改以赠予者随身携带的非钱币物件数
  （`give_command.ex` 的 `from_cargo_count`）作等价门控；玩家与货物的同船
  位移合并为玩家一次 `character/teleport`，货物跟随逻辑无独立实例可查。

  ## 狱卒 `close_door(object room)`（10 秒后）

  交 >=1000 银后临时打开 `shaolin:jianyu1` 的 `south` → `shaolin:andao1`，
  10 秒后广播「狱卒飞快地站起身，上前一下把小门关了起来。」并删出口。
  `DynamicExit.close_after/5` 已提供 `remove_call_out` + `call_out` 的取消语义。

  ## `chuanfu1/2.c::unconcious()`

  LPC 覆写为 `::die()`（被打昏即死亡），由 UCL 顶层
  `unconcious = "die"` 落位，`Kantele.Feature.Damage.unconcious/1` 消费。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Helpers


  @min_value 1000
  @boat_room "shaolin:hanshuim"
  @delay_ms 10_000

  @no_cargo "船夫哼了一声对$N道：“看清楚了，我这儿只管货运，没有货你添什么乱？”\n"
  @accept_a "船夫掂了掂%{item}，对$N说：好！这就上船吧！\n"
  @accept_b "船夫叫来几个年轻船夫，帮$N将货拖上船，一声「起锚」船就开走了。\n"
  @sailing "你悠闲的站在船头，晃晃悠悠的过了汉水......\n"
  @too_little "船夫白了$N一眼说：“这点钱？算了吧！”\n"
  @arrived "船终于到了对岸。你走下船来，船上的活计将你的货都拉了下来。\n"

  @bribe_text "狱卒说道：下水道里老鼠真多，替我去打几只，可别乘机溜了呵！\n\n"
  @bribe_vision "狱卒左右张望了一下，偷偷替$N打开通往南边的小门。\n"
  @close_vision "狱卒飞快地站起身，上前一下把小门关了起来。\n"

  def handle(conn, npc, item_instance, data, from_name) do
    case Map.get(npc.meta, :accept_kind) || accept_kind(npc.id) do
      :chuanfu -> chuanfu(conn, npc, item_instance, data, from_name)
      :yuzu -> yuzu(conn, npc, item_instance, data, from_name)
      _ -> conn
    end
  end

  # ---- 船夫 ----

  defp chuanfu(conn, npc, item_instance, data, from_name) do
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)
    peer = peer_room(npc.id)
    cargo = Map.get(data, :from_cargo_count, 0) || 0

    cond do
      cargo < 1 ->
        tell_room(room_id, format(@no_cargo, from_name))
        reply(data, %{ok: false, reason: String.replace(@no_cargo, "$N", "你")})
        conn

      currency_value(item_instance) >= @min_value ->
        item_name = Map.get(data, :item_name) || "银子"

        tell_room(room_id, format(@accept_a, from_name, item_name))
        tell_room(room_id, format(@accept_b, from_name))

        reply(data, %{ok: true, instance_id: item_instance.id, message: @sailing})

        send_to_player(data, %Event{
          from_pid: self(),
          topic: "character/teleport",
          data: %{room_id: @boat_room}
        })

        if peer do
          :timer.apply_after(@delay_ms, __MODULE__, :goto_peer, [
            Map.get(data, :reply_to),
            peer
          ])
        end

        conn

      true ->
        tell_room(room_id, format(@too_little, from_name))
        reply(data, %{ok: false, reason: String.replace(@too_little, "$N", "你")})
        conn
    end
  end

  @doc "`goto_peer(ob, obs)` 的 10 秒延时回调：仍在船上时送玩家到对岸。"
  def goto_peer(pid, peer_room) when is_pid(pid) and is_binary(peer_room) do
    send_to_player(%{reply_to: pid}, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{
        effects: [
          {:text_if_in, @boat_room, @arrived},
          {:force_move_if_in, @boat_room, peer_room, nil}
        ]
      }
    })

    :ok
  end

  def goto_peer(_, _), do: :ok

  # ---- 狱卒 ----

  defp yuzu(conn, npc, item_instance, data, _from_name) do
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)

    if currency_value(item_instance) >= @min_value do
      reply(data, %{ok: true, instance_id: item_instance.id, message: @bribe_text})

      conn
      |> Helpers.broadcast_vision(room_id, @bribe_vision)
      |> then(fn c ->
        DynamicExit.open(c, "shaolin:jianyu1", "south", "shaolin:andao1", nil)

        DynamicExit.close_after(@delay_ms, "shaolin:jianyu1", "exit_timer:close_door", [
          {"shaolin:jianyu1", "south", @close_vision}
        ])

        c
      end)
    else
      conn
    end
  end

  defp accept_kind("shaolin:chuanfu1"), do: :chuanfu
  defp accept_kind("shaolin:chuanfu2"), do: :chuanfu
  defp accept_kind("shaolin:yu_zu"), do: :yuzu
  defp accept_kind(_), do: nil

  defp peer_room("shaolin:chuanfu1"), do: "shaolin:hanshui2"
  defp peer_room("shaolin:chuanfu2"), do: "shaolin:hanshui1"
  defp peer_room(_), do: nil

  defp tell_room(room_id, text) when is_binary(room_id) and is_binary(text) do
    Room.tell_room(%Room{id: room_id}, text)
  end

  defp format(template, from_name),
    do: String.replace(template, "$N", to_string(from_name || "你"))

  defp format(template, from_name, item_name),
    do: format(template, from_name) |> String.replace("%{item}", to_string(item_name))

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end

  defp send_to_player(%{reply_to: pid}, event) when is_pid(pid) do
    send(pid, %{event | from_pid: self()})
  end

  defp send_to_player(_, _), do: :ok

  defp currency_value(%{item_id: item_id}) do
    case Items.get(item_id) do
      {:ok, item} when is_map(item) ->
        if KItem.is_currency?(item), do: KItem.currency_amount(item), else: 0

      _ ->
        0
    end
  end

  defp currency_value(_), do: 0
end
