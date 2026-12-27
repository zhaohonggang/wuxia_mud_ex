defmodule Kantele.World.TaohuaChuanfu do
  @moduledoc """
  桃花岛老船夫 `d/taohua/npc/chuanfu.c` 的 `accept_object/2` 与 `goto_taohua/1`。

  老船夫生成在 `quanzhou:jiaxinggang`。`accept_object` 严格按 LPC 判定：

  1. `!who->query_temp("出海")` →「老船夫笑着对$N说：无功不受禄，您还是自己留着吧！」，
     `return 0`（不收物品）
  2. `ob->query("money_id") && ob->value() >= 10000` → 收下金子，删玩家 `出海` temp，
     发「老船夫对$N说：好！既然这位<respect>如此看得起我，那我也拼上这条破船，
     舍命陪君子便了！」「一招手，叫来几个年轻船夫。」「年轻船夫和$N上了船……」，
     移动玩家至 `taohua:dahai`，在旧房广播「老船夫看船走了，掂着手里的金子笑了……」，
     私有「你在海上航行了很久很久.......」，`start_busy(5)`，5 秒后 `goto_taohua()`
  3. 其余 →「老船夫皱眉对$N说：您给的也太少了吧？」，`return 0`

  `goto_taohua(ob)` 复刻 LPC 的「必须仍在 `taohua:dahai`」检查，用通用
  `{:force_move_if_in, expected, dest, text}` effect 落地；文案
  「大船终于停在了一个小岛边。你走下船来。」后落 `taohua:haitan`。

  玩家 `出海` temp 由 `give_command.ex` 的 `from_temp_chuhai` 随 `room/give` 事件
  带过来（NPC 进程读不到玩家的 temp，与 #801 侠客岛 renter 同款）。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.Room

  @min_value 10000
  @temp_key "出海"
  @sea_room "taohua:dahai"
  @dest_room "taohua:haitan"
  @delay_ms 5_000

  @no_temp "老船夫笑着对$N说：无功不受禄，您还是自己留着吧！\n"
  @accept_a "老船夫对$N说：好！既然这位%{respect}如此看得起我，\n那我也拼上这条破船，舍命陪君子便了！\n"
  @accept_b "老船夫一招手，叫来几个年轻船夫。\n"
  @accept_c "年轻船夫和$N上了船，一声「起锚」船就开走了，但老船夫却没上船......\n"
  @sailing "你在海上航行了很久很久.......\n"
  @old_room "老船夫看船走了，掂着手里的金子笑了：去桃花岛？送死的事情我可不干。\n只可惜我那几个听话的船夫，要被那帮人给吃掉了。嘿嘿，哈哈！\n"
  @too_little "老船夫皱眉对$N说：您给的也太少了吧？\n"
  @arrived "大船终于停在了一个小岛边。你走下船来。\n"

  def handle(conn, npc, item_instance, data, from_name) do
    room_id = Map.get(data, :npc_room_id) || Map.get(npc, :room_id)
    has_temp? = truthy?(Map.get(data, :from_temp_chuhai))

    cond do
      not has_temp? ->
        tell_room(room_id, format(@no_temp, from_name))
        reply(data, %{ok: false, reason: String.replace(@no_temp, "$N", "你")})
        conn

      currency_value(item_instance) >= @min_value ->
        respect = Map.get(data, :respect) || "侠士"
        tell_room(room_id, format(@accept_a, from_name, respect))
        tell_room(room_id, format(@accept_b, from_name))
        tell_room(room_id, format(@accept_c, from_name))
        tell_room(room_id, @old_room)

        reply(data, %{
          ok: true,
          instance_id: Map.get(item_instance, :id),
          message: @sailing,
          temp_delete: [@temp_key]
        })

        effects_to_player(data, [{:force_move, @sea_room}, {:start_busy_if_idle, 5}])
        :timer.apply_after(@delay_ms, __MODULE__, :goto_taohua, [Map.get(data, :reply_to)])

        conn

      true ->
        tell_room(room_id, format(@too_little, from_name))
        reply(data, %{ok: false, reason: String.replace(@too_little, "$N", "你")})
        conn
    end
  end

  @doc "`goto_taohua(ob)` 延时回调：仍在海上时抵达桃花岛海滩。"
  def goto_taohua(pid) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{
        effects: [
          {:force_move_if_in, @sea_room, @dest_room, @arrived}
        ]
      }
    })

    :ok
  end

  def goto_taohua(_), do: :ok

  defp format(template, from_name),
    do: String.replace(template, "$N", to_string(from_name || "来客"))

  defp format(template, from_name, respect),
    do: format(template, from_name) |> String.replace("%{respect}", to_string(respect))

  defp tell_room(room_id, text) when is_binary(room_id) and is_binary(text) do
    Room.tell_room(%Room{id: room_id}, text)
  end

  defp tell_room(_, _), do: :ok

  defp effects_to_player(%{reply_to: pid}, effects) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: effects}
    })
  end

  defp effects_to_player(_, _), do: :ok

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end

  defp currency_value(%{item_id: item_id}) do
    case Items.get(item_id) do
      {:ok, item} when is_map(item) ->
        if KItem.is_currency?(item), do: KItem.currency_amount(item), else: 0

      _ ->
        0
    end
  end

  defp currency_value(_), do: 0

  defp truthy?(v), do: v not in [nil, false, 0, ""]
end
