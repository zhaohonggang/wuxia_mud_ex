defmodule Kantele.World.RoomActions.Shaolin.Bagua.Enter do
  @moduledoc """
  `d/shaolin/bagua.c` 的 `do_enter`（`add_action("do_enter", "enter")`）。

  LPC 原文：

      if (! arg || arg == "") return 0;
      if (arg == "tan") {
          if (present("pishui zhu", me)) {
              message_vision("$N取出辟水灵珠，含在嘴里，轻轻一纵，跃入寒潭之中。\n", me);
              me->move("/d/shaolin/hantan1");
              message("vision", "只听水面哗啦一声响，似乎有人也潜下水来。\n",
                      environment(me), ({me}) );
          } else {
              tell_object(me, "你一跳入水中，只觉蚀骨寒气从全身无数个毛孔侵入，四肢几乎完全麻木，\n"
                              "你拚着丹田中残余的一股内力，攀住潭边的岩石，急急忙忙地爬了出来！\n");
              message("vision", me->name() + "下半身一浸入水中，立刻大叫一声，落汤鸡似地跳了出来！，\n",
                      environment(me), ({me}) );
          }
          return 1;
      }

  ## 移植要点

  - 非 `tan` 参数一律 `:not_handled`（LPC `return 0`），放行全局 `enter`。
  - `present("pishui zhu", me)` 用 `Helpers.carries?/2` 按别名/名称匹配
    `"pishui zhu"` / `"辟水珠"` / `"pishui"`。LPC 全库无任何 `pishui zhu`
    的产出点，因此「携珠入潭」在原版即不可达分支，此处仍逐字保留。
  - `message("vision", ..., environment(me), ({me}))` 排除行动者，用
    `Room.tell_room/3` 的 `except` 参数；行动者自己看到的文案由
    `Helpers.broadcast_vision` / `Helpers.render_to_player` 单独给出。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @dest "shaolin:hantan1"

  @dive_vision "$N取出辟水灵珠，含在嘴里，轻轻一纵，跃入寒潭之中。\n"
  @splash_vision "只听水面哗啦一声响，似乎有人也潜下水来。\n"
  @cold_text "你一跳入水中，只觉蚀骨寒气从全身无数个毛孔侵入，四肢几乎完全麻木，\n" <>
               "你拚着丹田中残余的一股内力，攀住潭边的岩石，急急忙忙地爬了出来！\n"
  @fail_vision "下半身一浸入水中，立刻大叫一声，落汤鸡似地跳了出来！，\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg) != "tan" do
      :not_handled
    else
      character = Support.current(conn)

      if Enum.any?(["pishui zhu", "辟水珠", "pishui"], &Helpers.carries?(character, &1)) do
        conn
        |> Helpers.broadcast_vision(room_id, @dive_vision)
        |> Helpers.move_to(@dest)
        |> then(fn c ->
          Room.tell_room(%Room{id: room_id}, @splash_vision, [character.pid])
          c
        end)
      else
        Room.tell_room(%Room{id: room_id}, character.name <> @fail_vision, [character.pid])

        Helpers.render_to_player(conn, @cold_text)
      end
    end
  end
end
