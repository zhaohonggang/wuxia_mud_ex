defmodule Kantele.World.RoomActions.Xiyu.Houdong do
  @moduledoc """
  星宿派日月后洞（`d/xiyu/houdong.c`）的 `do_move` / `do_pick`，以及
  `look_desk` / `look_pet` 的辅助判定。

  LPC `do_move("desk")`：

  ```c
  if (! arg || arg != "desk") return notify_fail("你想移动什么？\\n");
  if (me->query_temp("move")) return notify_fail("你已经将石桌移开了！\\n");
  ob = me->query_temp("armor/hands");
  if (!ob || ob->query("id") != "jinsi shoutao") {
      me->delete_temp("move");
      message_sort(HIC "\\n$N试图将石桌移开，但是$P手刚碰到石桌，却听到一声惨叫，$N倒在地上，连挣也没有挣扎便一命呜呼了！\\n", me);
      me->die();
      return 1;
  }
  me->set_temp("move", 1);
  message_vision(HIG "$N轻轻地将石桌移开！\\n" NOR, me);
  ```

  `do_pick("mu ding from desk")` 同样要求手上戴 `jinsi shoutao` 并从石桌下
  取走全服唯一 `clone/misc/swmuding`（ex 对应 `clone_lib:swmuding`，由
  `Kantele.World.SingletonItems` 追踪 `environment(ob)`）。

  `look_pet` 已由 UCL `item_desc.pet` 的 `player_skill` handler 实现；
  `look_desk` 见 `Kantele.World.ItemDescHandlers.XiyuHoudongDesk`。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.SingletonItems

  @muding "clone_lib:swmuding"
  @gloves "xiyu:shoutao"
  @gloves_cn "金丝手套"

  @move_arg "你想移动什么？\n"
  @moved_already "你已经将石桌移开了！\n"
  @move_death "\n{npc}试图将石桌移开，但是{npc}手刚碰到石桌，却听到一声惨叫，" <>
                "{npc}倒在地上，连挣也没有挣扎便一命呜呼了！\n"
  @move_ok "{npc}轻轻地将石桌移开！\n"

  @pick_arg "你要拿什么？\n"
  @pick_not_moved "你要拿什么？桌子上没什么好拿的！\n"
  @pick_taken "神木王鼎已经被人拿走了！看来你来晚了！\n"
  @pick_death "\n{npc}将手伸进石桌试图拿取神木王鼎，但是突然一只赤蝎跳了出来一口" <>
                "咬在{npc}的手上，{npc}怪叫一声，顿时毙命！\n"
  @pick_ok "\n{npc}将手伸进石桌试图拿取神木王鼎，突然一只赤蝎跳了出来一口" <>
             "咬在{npc}的" <>
             @gloves_cn <>
             "上，但是{npc}却丝毫无伤地将" <>
             "神木王鼎取了出来！\n"

  @impl true
  def run_move(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg != "desk" ->
        Helpers.render_to_player(conn, @move_arg)

      moved?(Helpers.current(conn)) ->
        Helpers.render_to_player(conn, @moved_already)

      true ->
        character = Helpers.current(conn)

        if jinsi_gloves?(character) do
          meta = PlayerMeta.put_temp(character.meta, "move", 1)
          character = %{character | meta: meta}
          Records.save(character)

          conn
          |> put_character(character)
          |> Helpers.broadcast_vision(room_id, @move_ok)
        else
          meta = PlayerMeta.delete_temp(character.meta, "move")
          character = %{character | meta: meta}
          conn = put_character(conn, character)

          conn
          |> Helpers.broadcast_vision(room_id, @move_death)
          |> Break.die()
        end
    end
  end

  @impl true
  def run_pick(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg != "mu ding from desk" ->
        Helpers.render_to_player(conn, @pick_arg)

      not moved?(Helpers.current(conn)) ->
        Helpers.render_to_player(conn, @pick_not_moved)

      SingletonItems.taken?(@muding) ->
        Helpers.render_to_player(conn, @pick_taken)

      true ->
        character = Helpers.current(conn)

        if jinsi_gloves?(character) do
          :ok = SingletonItems.register(@muding, %{id: character.id, name: character.name})

          meta = PlayerMeta.delete_temp(character.meta, "move")
          character = %{character | meta: meta}
          conn = put_character(conn, character)

          conn
          |> Helpers.broadcast_vision(room_id, @pick_ok)
          |> Helpers.give_item(@muding)
        else
          meta = PlayerMeta.delete_temp(character.meta, "move")
          character = %{character | meta: meta}
          conn = put_character(conn, character)

          conn
          |> Helpers.broadcast_vision(room_id, @pick_death)
          |> Break.die()
        end
    end
  end

  @doc "LPC `me->query_temp(\"move\")`"
  def moved?(%{meta: %{temp: temp}}) when is_map(temp) do
    case Map.get(temp, "move") do
      nil -> false
      0 -> false
      false -> false
      _ -> true
    end
  end

  def moved?(_), do: false

  @doc "LPC `ob = me->query_temp(\"armor/hands\"); ob->query(\"id\") == \"jinsi shoutao\"`"
  def jinsi_gloves?(%{meta: %{combat: %{equipped: equipped}}}) when is_map(equipped) do
    case Map.get(equipped, :hands) do
      %{item_id: @gloves} -> true
      %{name: @gloves_cn} -> true
      _ -> false
    end
  end

  def jinsi_gloves?(_), do: false
end
