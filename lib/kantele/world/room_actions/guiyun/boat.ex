defmodule Kantele.World.RoomActions.Guiyun.Boat do
  @moduledoc """
  归云庄码头 / 太湖的 `do_yell` / `do_cross` / `do_shang` / `rjinbing`
  （`d/guiyun/matou.c`、`d/guiyun/taihu.c`）。

  ## LPC 原文要点

  - `do_yell(arg)`：空参 `return 0`；`arg == "boat"` 归一为 `"船家"`；
    按 `age < 16` / `neili > 500` / 其它三条分支广播喊话；
    `arg == "船家"` 调 `check_trigger()`（交给 `Vehicle.check_trigger/3`，
    配置见 `Vehicle.Trigger.config/1`），否则广播回声「“<arg>~~~~~~”」。
  - `do_cross()`：`dodge < 100` 随机两句拒绝；`neili < 100` 内力不足；
    否则扣 50 内力，广播「$N身形一晃，已然跃进太湖，只见$P脚踏清波，渐渐远去。」，
    私有「你顺利的到达了彼岸！」，移动到对岸（matou ↔ taihu）。
    注：LPC `$P` 在 `message_vision` 中等价 `$N`，此处归一为 `{npc}`。
  - `do_shang(arg)`（仅 matou）：`arg != "ship"` →「你要 enter 哪儿？」；
    否则两句群盗广播、移到 `guiyun:ship`、私有「你率船在湖上破浪前行，战旗猎猎.......」，
    10 秒后 `rjinbing()`：私有「战船在一阵阵喊杀声中撞上了另一艘大船。」并接通
    `ship.out = guiyun:jinship` 与 `jinship.out = guiyun:ship`。
  - `check_trigger` / `on_board` / `arrive` / `close_passage` / `reset` 由
    `Kantele.World.RoomActions.Vehicle` + `Vehicle.Trigger` 完整实现。
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.Character.Age
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.MoveStone
  alias Kantele.World.RoomActions.Vehicle
  alias Kantele.World.RoomActions.Vehicle.Trigger

  @wrong_ship "你要 enter 哪儿？\n"
  @neili_low "你的内力不够，还是休息一下再说吧。\n"
  @cross_vision "{npc}身形一晃，已然跃进太湖，只见{npc}脚踏清波，渐渐远去。\n"
  @cross_tell "你顺利的到达了彼岸！\n"
  @cross_fail_a "你觉得湖面太宽，没有十足的把握跃过去。\n"
  @cross_fail_b "你看着浩瀚的太湖，心里不禁打了个突，没敢乱来。\n"
  @shang_vision_a "船上群盗一见{npc}上船，忙叫了一声：首领来了，开船喽！杀金狗去！\n"
  @shang_vision_b "船上升起帆，船就向湖中航行。\n"
  @shang_tell "你率船在湖上破浪前行，战旗猎猎.......\n"
  @rjinbing_tell "战船在一阵阵喊杀声中撞上了另一艘大船。\n"
  @delay_ms 10_000

  @impl true
  def run(conn, %{verb: "yell", trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    if arg == "" do
      :not_handled
    else
      arg = if arg == "boat", do: "船家", else: arg
      character = current(conn)

      conn
      |> Helpers.broadcast_vision(room_id, yell_vision(character, arg))
      |> maybe_trigger(room_id, arg)
    end
  end

  def run(conn, %{verb: "cross", room_id: "guiyun:matou"}) do
    cross(conn, "guiyun:matou", "guiyun:taihu")
  end

  def run(conn, %{verb: "cross", room_id: "guiyun:taihu"}) do
    cross(conn, "guiyun:taihu", "guiyun:matou")
  end

  def run(conn, %{verb: "shang", trailing: arg, room_id: "guiyun:matou"}) do
    if String.trim(arg || "") != "ship" do
      Helpers.render_to_player(conn, @wrong_ship)
    else
      conn
      |> Helpers.broadcast_vision("guiyun:matou", @shang_vision_a)
      |> Helpers.broadcast_vision("guiyun:matou", @shang_vision_b)
      |> Helpers.move_to("guiyun:ship")
      |> Helpers.render_to_player(@shang_tell)
      |> schedule_rjinbing(current(conn).pid)
    end
  end

  def run(conn, _params), do: conn

  defp maybe_trigger(conn, room_id, "船家") do
    case Trigger.config(room_id) do
      nil -> conn
      cfg -> Vehicle.check_trigger(conn, room_id, cfg)
    end
  end

  defp maybe_trigger(conn, room_id, arg) do
    Helpers.broadcast_vision(conn, room_id, "湖面上远远传来一阵回声：“#{arg}~~~~~~”\n")
  end

  defp yell_vision(character, arg) do
    cond do
      Age.age(character) < 16 ->
        "{npc}使出吃奶的力气喊了一声：“#{arg}”\n"

      neili_value(character) > 500 ->
        "{npc}吸了口气，一声“#{arg}”，声音中正平和地远远传了出去。\n"

      true ->
        "{npc}鼓足中气，长啸一声：“#{arg}！”\n"
    end
  end

  defp neili_value(character) do
    case Map.get(character.meta || %{}, :vitals) do
      %{neili: n} when is_integer(n) -> n
      _ -> 0
    end
  end

  defp cross(conn, room_id, dest) do
    character = current(conn)

    cond do
      MoveStone.skill(character, "dodge") < 100 ->
        text = if :rand.uniform(2) == 1, do: @cross_fail_a, else: @cross_fail_b
        Helpers.render_to_player(conn, text)

      neili_value(character) < 100 ->
        Helpers.render_to_player(conn, @neili_low)

      true ->
        conn
        |> MoveStone.deduct_neili(50)
        |> Helpers.broadcast_vision(room_id, @cross_vision)
        |> Helpers.render_to_player(@cross_tell)
        |> Helpers.move_to(dest)
    end
  end

  defp schedule_rjinbing(conn, pid) when is_pid(pid) do
    :timer.apply_after(@delay_ms, __MODULE__, :fire_rjinbing, [pid])
    conn
  end

  defp schedule_rjinbing(conn, _pid), do: conn

  @doc "`rjinbing(ob)` 延时回调：接通战船与金国战船的 out 出口。"
  def fire_rjinbing(pid) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:text, @rjinbing_tell}]}
    })

    Room.set_exit("guiyun:ship", "out", "guiyun:jinship")
    Room.set_exit("guiyun:jinship", "out", "guiyun:ship")
    :ok
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
