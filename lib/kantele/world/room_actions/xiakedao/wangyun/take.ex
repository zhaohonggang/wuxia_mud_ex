defmodule Kantele.World.RoomActions.Xiakedao.Wangyun.Take do
  @moduledoc """
  侠客岛望云台（`d/xiakedao/wangyun.c`）的 `do_take`（`add_action("do_take", "take")`）。

  LPC 原文：

      int do_take(string arg)
      {
              object me = this_player();
              object obn;
              int n;

              n = me->query_skill("dodge", 1);
              if (arg != "cao")
              {
                      write("你要拿什么呀！\\n");
                      return 1;
              }

              message_vision("$N在悬崖前站定，深呼一口气，突然跃起。\\n", me);

              if (n >= 150)
              {
                      if (query("caocount") > 0)
                      {
                              message_vision("只见$N的身子在空中打了几个盘旋，身子轻飘"
                                             "飘落回，手中多了一物。\\n", me);
                              obn = new(__DIR__"obj/cao");
                              obn->move(me, 1);
                              add("caocount", -1);
                      } else
                              message_vision("$N定睛一看，发现草早被人拿走了，只剩一点草根了。\\n",
                                             me);
              } else
              {
                      me->receive_damage("qi", 50);
                      me->receive_wound("qi", 50);
                      message_vision(HIR "只见$N" HIR "的身子在空中打了几个盘旋，呀！不好！！！\\n" NOR,
                                     me);
                      me->move(__DIR__"gudi");
                      tell_object(me,HIR "你从悬崖上摔了下来，浑身疼痛，受了好几处伤。\\n" NOR);
                      message("vision", HIR "只见" + me->name() + HIR "你从悬崖上摔了下来，"
                                        "躺在地上，半天不动。\\n" NOR, environment(me), me);
              }
              return 1;
      }

  - `create()` 里 `set("caocount", 1)`：全房间共享的「可摘次数」记在房间 state
    （`Xiakedao.Init` 进房播种缺省 1），拿到一次即 `add("caocount", -1)`。
  - 轻功 >= 150 才够得着：有草则发一株 `xiakedao:cao` 并扣次数，没草则空手而回。
  - 轻功不足：扣 qi 50 / 伤 qi 50，摔落 `xiakedao:gudi`，只对本人补「摔了下来」，
    并在谷底广播（排除本人）「你从悬崖上摔了下来…」（LPC 原文里混入的「你」字照抄）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Feature.Damage
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @self_room "xiakedao:wangyun"
  @fall_room "xiakedao:gudi"
  @cao_item "xiakedao:cao"
  @count_key "caocount"
  @dodge_gate 150

  @what "你要拿什么呀！\n"
  @leap "$N在悬崖前站定，深呼一口气，突然跃起。\n"
  @got "只见$N的身子在空中打了几个盘旋，身子轻飘飘落回，手中多了一物。\n"
  @empty "$N定睛一看，发现草早被人拿走了，只剩一点草根了。\n"
  @fall_vision "只见$N的身子在空中打了几个盘旋，呀！不好！！！\n"
  @fall_tell "你从悬崖上摔了下来，浑身疼痛，受了好几处伤。\n"
  @fall_others "只见%{name}你从悬崖上摔了下来，躺在地上，半天不动。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg || "") != "cao" do
      Helpers.render_to_player(conn, @what)
    else
      take(conn, room_id || @self_room)
    end
  end

  defp take(conn, room_id) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")

    conn = Helpers.broadcast_vision(conn, room_id, @leap)

    if dodge >= @dodge_gate do
      if caocount(room_id) > 0 do
        Room.put_state_by_id(room_id, @count_key, caocount(room_id) - 1)

        conn
        |> Helpers.broadcast_vision(room_id, @got)
        |> Helpers.give_item(@cao_item)
      else
        Helpers.broadcast_vision(conn, room_id, @empty)
      end
    else
      {:ok, character} = Damage.receive_damage(character, :qi, 50)
      {:ok, character} = Damage.receive_wound(character, :qi, 50)
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(room_id, @fall_vision)
      |> Helpers.move_to(@fall_room)
      |> Helpers.render_to_player(@fall_tell)
      |> Helpers.broadcast_vision(
        @fall_room,
        String.replace(@fall_others, "%{name}", character.name),
        exclude_actor: true
      )
    end
  end

  # LPC `query("caocount")`：房间 state 未播种时按 `create()` 的初值 1 处理。
  defp caocount(room_id) do
    case Room.get_state_by_id(room_id, @count_key) do
      nil -> 1
      n when is_integer(n) -> n
      _ -> 1
    end
  end
end
