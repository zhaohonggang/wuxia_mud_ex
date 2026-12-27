defmodule Kantele.World.ItemActions.TiezhangHaigu do
  @moduledoc """
  铁掌帮骸骨物品的 `do_move`（`add_action("do_move", "move")`）。

  ## `tiezhang:haigu`（`d/tiezhang/obj/haigu.c`）

      if (!id(arg)) return 0;
      if (this_player()->query_temp("wumu_shanshui")) {
          if (!present("wumu yishu", me)) {
              message_vision(HIY "$N轻轻地挪动骸骨，发现下面有一本书，$N急忙拣起揣到怀中。\\n" NOR
                  RED "那骸骨突然迎头向$N扑将下来，摔在地上，四下散开，吓了$N一跳！\\n" NOR,
                  this_player());
              book = new(__DIR__ "wumu-yishu");
              book->move(me);
              destruct(this_object());
              return 1;
          }
          message_vision(HIM "骸骨急道：书都拿到了还不快滚，没事把老子挪来挪去的干什么？？？\\n" NOR, this_player());
          return 1;
      } else {
          message_vision(HIR "$N轻轻地挪动骸骨，突然从骸骨的下面冒出一股毒气，钻进$N的鼻子中。\\n" NOR, this_player());
          me->set_temp("last_damage_from", "中毒");
          me->die();
          return 1;
      }

  ## `tiezhang:haigu_1`（`d/tiezhang/obj/haigu-1.c`）

      if (!id(arg)) return 0;
      message_vision(HIR "$N轻轻地挪动骸骨，突然从骸骨的身后射出一枚钢针，刺入$N的体内。\\n" NOR, this_player());
      me->unconcious();
      me->move("/u/zqb/tiezhang/shanlu-6");
      return 1;

  ## 移植要点

  - 两个物品共用 `move` 动词，UCL handler 名区分（`do_move_haigu` /
    `do_move_haigu_1`），避免与其它房间/物品的 `do_move` 冲突。
  - `present("wumu yishu", me)` → `Helpers.carries?/2`。
  - `new(wumu-yishu)->move(me)` → `Helpers.give_item/2`（`tiezhang:wumu_yishu`）。
  - `destruct(this_object())` → `Room.remove_item(room_id, instance.id)`。
  - `me->set_temp("last_damage_from", "中毒"); me->die()` → 写 temp 后
    `RoomActions.Break.die/1`。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @book_id "tiezhang:wumu_yishu"
  @shanlu_6 "tiezhang:shanlu_6"

  @reveal_vision "$N轻轻地挪动骸骨，发现下面有一本书，$N急忙拣起揣到怀中。\n" <>
                   "那骸骨突然迎头向$N扑将下来，摔在地上，四下散开，吓了$N一跳！\n"
  @book_already_vision "骸骨急道：书都拿到了还不快滚，没事把老子挪来挪去的干什么？？？\n"
  @poison_vision "$N轻轻地挪动骸骨，突然从骸骨的下面冒出一股毒气，钻进$N的鼻子中。\n"
  @needle_vision "$N轻轻地挪动骸骨，突然从骸骨的身后射出一枚钢针，刺入$N的体内。\n"
  @poison_source "中毒"

  @impl true
  def run(conn, %{handler: "do_move_haigu"} = params), do: move_haigu(conn, params)

  def run(conn, %{handler: "do_move_haigu_1"} = params), do: move_haigu_1(conn, params)

  def run(_conn, _params), do: :not_handled

  defp move_haigu(conn, %{trailing: arg, item: item, instance: instance, room_id: room_id}) do
    if not id_arg?(item, arg) do
      :not_handled
    else
      char = Helpers.current(conn)
      meta = char.meta || %{}

      if truthy?(PlayerMeta.get_temp(meta, "wumu_shanshui")) do
        if Helpers.carries?(char, "wumu yishu") do
          Helpers.broadcast_vision(conn, room_id, @book_already_vision)
        else
          conn
          |> Helpers.broadcast_vision(room_id, @reveal_vision)
          |> Helpers.give_item(@book_id)
          |> then(fn conn ->
            Room.remove_item(room_id, instance.id)
            conn
          end)
        end
      else
        meta = PlayerMeta.put_temp(meta, "last_damage_from", @poison_source)
        char = %{char | meta: meta}
        Records.save(char)

        conn
        |> put_character(char)
        |> Helpers.broadcast_vision(room_id, @poison_vision)
        |> Break.die()
      end
    end
  end

  defp move_haigu_1(conn, %{trailing: arg, item: item, room_id: room_id}) do
    if not id_arg?(item, arg) do
      :not_handled
    else
      conn
      |> Helpers.broadcast_vision(room_id, @needle_vision)
      |> Break.unconcious()
      |> Helpers.move_to(@shanlu_6)
    end
  end

  defp id_arg?(item, arg) when is_binary(arg) and arg != "" do
    Item.matches?(item, arg)
  end

  defp id_arg?(_item, _arg), do: false

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
