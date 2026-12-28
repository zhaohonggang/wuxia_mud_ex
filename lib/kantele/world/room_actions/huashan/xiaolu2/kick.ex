defmodule Kantele.World.RoomActions.Huashan.Xiaolu2.Kick do
  @moduledoc """
  `d/huashan/xiaolu2.c` 的 `do_kick`（`#64`）：踢开华山小筑竹门。
  
  - 参数非 `men`/`door` → 「你要踢什么？\n」
  - 门已开 → 「大门开着，你踢它干吗？。\n」
  - `qi < 40` → 踢门不动、脚趾几乎断了、`unconcious()`
  - `qi < 100` → 门晃一下、脚非常痛、`set("qi", 20)` + `receive_wound("qi", 20)`
  - 否则 → 踹开大门、扣气 100、清 `person_inside`、双向开门并 10 秒后自关
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.{Break, DynamicExit, Helpers}
  alias Kantele.World.RoomActions.Huashan.{Common, DoorTimer}

  @room_id "huashan:xiaolu2"
  @inside "huashan:xiuxishi"
  @args ["door", "men"]

  @impl true
  def run(conn, %{verb: "do_kick", trailing: arg, room_id: @room_id}) do
    arg = String.trim(to_string(arg || ""))

    cond do
      arg not in @args ->
        Helpers.render_to_player(conn, "你要踢什么？\n")

      DynamicExit.open?(@room_id, "east") ->
        Helpers.render_to_player(conn, "大门开着，你踢它干吗？。\n")

      true ->
        kick(conn)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp kick(conn) do
    character = Common.current(conn)
    qi = Common.qi(character)
    name = Map.get(character, :name) || "某人"

    cond do
      qi < 40 ->
        conn
        |> Common.vision(@room_id, "$N飞起一脚，狠狠的踢中大门，然而大门纹丝不动。\n")
        |> then(fn c ->
          Room.tell_room(%Room{id: @inside}, "就听“砰”的一声巨响，外面似乎有人发火踢门了。\n")
          c
        end)
        |> Common.render("你觉得脚趾几乎都要断了！\n")
        |> Break.unconcious()

      qi < 100 ->
        conn
        |> Common.vision(@room_id, "$N飞起一脚，狠狠的踢中大门，然而大门只是晃了一下。\n")
        |> then(fn c ->
          Room.tell_room(%Room{id: @inside}, "就听“砰”的一声巨响，外面似乎有人发火踢门了。\n")
          c
        end)
        |> Common.render("你觉得脚非常的痛！\n")
        |> Common.set_vital(:qi, 20)
        |> Common.wound_vital(:qi, 20)

      true ->
        conn =
          conn
          |> Common.vision(@room_id, "$N飞起一脚，狠狠将大门踹开。\n")
          |> then(fn c ->
            Room.tell_room(
              %Room{id: @inside},
              "就听“砰”的一声巨响，门忽的一下子就开了，吓了你一跳。仔细一看，原来是" <>
                name <> "气势汹汹的站在门口。\n"
            )

            c
          end)
          |> Common.damage_vital(:qi, 100)

        DynamicExit.cancel_close(@room_id, "exit_timer:push")
        Room.delete_state_by_id(@inside, "person_inside")
        DynamicExit.open(conn, @room_id, "east", @inside, "")
        Room.set_exit(@inside, "west", @room_id)
        DoorTimer.schedule_close_men()
        conn
    end
  end
end
