defmodule Kantele.World.RoomActions.Huashan.Jinshedong do
  @moduledoc """
  金蛇洞 `do_climb` / `do_ba` / `do_wa`（`#64`：`d/huashan/jinshedong.c`）。

  LPC 里 `SWORD` = `/d/jinshe/obj/jinshe-jian`（全服唯一，初始处于「虚空」即插在
  石壁中）、`MIJI` = `/clone/book/jinshe1`（全服唯一，初始埋于地下）。这里用房间
  state `had_sword` / `had_miji` 表达 `environment(ob)` 非空（已被取走）：

  - `climb`：拉青藤上悬崖 → `huashan:chaoyang`，`start_busy(2)`；
  - `ba sword`：需 `str >= 35`，拔出 `jinshe.items.jinshe_jian` 并置 `had_sword = 1`；
  - `wa`：挖出 `clone_lib:jinshe1` 并置 `had_miji = 1`，`start_busy(2)`。

  UCL 中原来被转换器误填的 `sword` 静态 `item_desc`（一大段无关的外域神兵文案）
  改为 `room_state_tiers` 动态分支，对应 LPC `look_sword()`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:jinshedong"
  @target "huashan:chaoyang"
  @sword_item "jinshe.items.jinshe_jian"
  @miji_item "clone_lib:jinshe1"

  @busy "等你忙完了再说吧！\n"
  @what_ba "你要拔什么？\n"
  @too_weak "你臂力不足，无法将剑拔起。\n"
  @pulled "$N用力将剑从地上拔出。\n"

  @impl true
  def run(conn, %{verb: "do_climb", room_id: @room_id}) do
    if Common.busy_or_fighting?(Common.current(conn)) do
      Common.render(conn, @busy)
    else
      conn
      |> Common.vision(@room_id, "$N拉着青藤爬上悬崖……\n")
      |> Helpers.move_to(@target)
      |> Common.start_busy(2)
    end
  end

  def run(conn, %{verb: "do_ba", trailing: arg, room_id: @room_id}) do
    if String.trim(to_string(arg || "")) != "sword" do
      Common.render(conn, @what_ba)
    else
      character = Common.current(conn)

      if Common.busy_or_fighting?(character) do
        Common.render(conn, @busy)
      else
        conn = Common.start_busy(conn, 2)

        cond do
          Common.truthy?(Common.get_room_state(@room_id, "had_sword")) ->
            Common.render(conn, @what_ba)

          Common.str(character) < 35 ->
            Common.render(conn, @too_weak)

          true ->
            Common.put_room_state(@room_id, "had_sword", 1)

            conn
            |> Common.vision(@room_id, @pulled)
            |> Helpers.give_item(@sword_item)
        end
      end
    end
  end

  def run(conn, %{verb: "do_wa", room_id: @room_id}) do
    if Common.busy_or_fighting?(Common.current(conn)) do
      Common.render(conn, @busy)
    else
      conn =
        conn
        |> Common.vision(@room_id, "$N使劲地在地上挖，不一会儿挖出一个洞来。\n")
        |> Common.start_busy(2)

      if Common.truthy?(Common.get_room_state(@room_id, "had_miji")) do
        conn
      else
        Common.put_room_state(@room_id, "had_miji", 1)

        conn
        |> Common.render("你猛然发现下面有一本书，你将它拿了起来。\n")
        |> Helpers.give_item(@miji_item)
      end
    end
  end

  def run(_conn, _params), do: :not_handled
end
