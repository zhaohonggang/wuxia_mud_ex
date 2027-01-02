defmodule Kantele.World.RoomActions.Guanwai.Jingxiu.Kick do
  @moduledoc """
  `d/guanwai/jingxiu.c` 的 `do_kick`（`add_action("do_kick", "kick")`）。

  踢静修室南门（men/door）：

  - 参数非 `door`/`men` → 「你要踢什么？\n」
  - 门已开（south 出口存在） → 「大门开着，你踢它干吗？。\n」
  - `qi < 40` → 踢门不动、脚趾几乎断了、`unconcious()`
  - `qi < 100` → 门晃一下、脚非常痛、`set("qi", 20)` + `receive_wound("qi", 20)`
  - 否则 → 踹开大门、扣气 100、清 `person_inside`、双向开门并 10 秒后自关

  与 `d/huashan/xiaolu2.c` 的 `do_kick` 语义逐字对齐，但方向为 `south`、邻居为
  `guanwai:xiuxishi`，开门后的邻居文案包含行动者姓名（LPC 字符串拼接）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Feature.Damage
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.{Break, DynamicExit, Helpers, Push}

  @self_room "guanwai:jingxiu"
  @inside "guanwai:xiuxishi"
  @dir "south"
  @neighbor_dir "north"
  @args ["door", "men"]

  @already_open "大门开着，你踢它干吗？。\n"
  @wrong "你要踢什么？\n"
  @vision_self "$N飞起一脚，狠狠的踢中大门，然而大门纹丝不动。\n"
  @vision_shake "$N飞起一脚，狠狠的踢中大门，然而大门只是晃了一下。\n"
  @vision_open "$N飞起一脚，狠狠将大门踹开。\n"
  @toe_break "你觉得脚趾几乎都要断了！\n"
  @foot_pain "你觉得脚非常的痛！\n"
  @neighbor_heard "就听“砰”的一声巨响，外面似乎有人发火踢门了。\n"
  @neighbor_open "就听“砰”的一声巨响，门忽的一下子就开了，吓了你一跳。仔细一看，原来是%{name}气势汹汹的站在门口。\n"
  @close_self "门咿咿呀呀地自己合上了。\n"
  @close_neighbor "门咿咿呀呀地自己合上了。\n"

  @impl true
  def run(conn, %{verb: "kick", trailing: arg, room_id: room_id}) do
    arg = String.trim(to_string(arg || ""))

    cond do
      arg not in @args ->
        Helpers.render_to_player(conn, @wrong)

      Push.open?(@self_room, @dir) ->
        Helpers.render_to_player(conn, @already_open)

      true ->
        kick(conn, room_id)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp kick(conn, room_id) do
    character = Helpers.current(conn)
    qi = Map.get(character.meta.vitals, :qi, 0) || 0
    name = Map.get(character, :name) || "某人"

    cond do
      qi < 40 ->
        conn
        |> Helpers.broadcast_vision(room_id, @vision_self)
        |> then(fn c ->
          Room.tell_room(%Room{id: @inside}, @neighbor_heard)
          c
        end)
        |> Helpers.render_to_player(@toe_break)
        |> Break.unconcious()

      qi < 100 ->
        conn
        |> Helpers.broadcast_vision(room_id, @vision_shake)
        |> then(fn c ->
          Room.tell_room(%Room{id: @inside}, @neighbor_heard)
          c
        end)
        |> Helpers.render_to_player(@foot_pain)
        |> set_qi(20)
        |> wound_qi(20)

      true ->
        conn =
          conn
          |> Helpers.broadcast_vision(room_id, @vision_open)
          |> then(fn c ->
            Room.tell_room(
              %Room{id: @inside},
              String.replace(@neighbor_open, "%{name}", name)
            )

            c
          end)
          |> damage_qi(100)

        DynamicExit.cancel_close(@self_room, "exit_timer:push")
        Room.delete_state_by_id(@inside, "person_inside")

        conn =
          Push.reveal(
            conn,
            @self_room,
            @dir,
            @inside,
            @vision_open,
            [{@self_room, @dir, @close_self}, {@inside, @neighbor_dir, @close_neighbor}],
            10
          )

        Push.set_neighbor_exit(@inside, @neighbor_dir, @self_room, @neighbor_open)
        conn
    end
  end

  defp set_qi(conn, value) when is_integer(value) do
    character = Helpers.current(conn)
    vitals = %{character.meta.vitals | qi: value}
    put_character(conn, %{character | meta: %{character.meta | vitals: vitals}})
  end

  defp wound_qi(conn, amount) when is_integer(amount) do
    character = Helpers.current(conn)
    {:ok, character} = Damage.receive_wound(character, :qi, amount)
    put_character(conn, character)
  end

  defp damage_qi(conn, amount) when is_integer(amount) do
    character = Helpers.current(conn)
    {:ok, character} = Damage.receive_damage(character, :qi, amount)
    put_character(conn, character)
  end
end
