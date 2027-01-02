defmodule Kantele.World.RoomActions.Gaochang.Entrance.Turn do
  @moduledoc """
  d/gaochang/entrance.c: do_turn() — 高昌大门铁门环扭动谜题。

  LPC 逻辑：
    1. dir == "right"：若 exits/down 已开 → notify_fail("铁门已经被扭开了。")
       否则 → message_vision("将门环往右扭……铁门又移回原位"), add("right_trigger", 1), check_trigger()
    2. dir == "left"：同 right，但 add("left_trigger", 1)
    3. arg == "huan"：若 max_neili < 300 → write("门环纹丝不动")
       否则 → write("门环似乎可以左右滑动"), delete("left_trigger"), delete("right_trigger")
    4. check_trigger()：left_trigger == 2 && right_trigger == 5 && !exits/down
       → 打开 down 出口通向 dadian，给予经验/潜能/阅历奖励，广播成功文案

  UCL：`gaochang:entrance` `actions = { turn = "do_turn" }`。
  触发计数存于房间 running state（`Room.put_state_by_id/3`）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Records

  @right_need 2
  @left_need 5
  @min_neili 300

  @twist_right "$N将门环往右扭，忽然「喀」一声铁门又移回原位。\n"
  @twist_left "$N将门环往左扭，忽然「喀」一声铁门又移回原位。\n"
  @no_direction "你要将门环往哪边扭？\n"
  @weak_neili "\n你使足劲扭动门环，可是门环还是纹丝不动。\n"
  @strong_neili "\n你试着扭动门环，发现门环似乎可以左右滑动。\n"
  @already_open "铁门已经被扭开了。\n"

  @hiw "\e[1;37m"
  @nor "\e[0m"
  @hic "\e[1;36m"

  @impl true
  def run(conn, %{room_id: room_id, trailing: trailing}) do
    arg = String.trim(trailing || "")

    cond do
      arg == "right" ->
        do_twist(conn, room_id, "right")

      arg == "left" ->
        do_twist(conn, room_id, "left")

      arg == "huan" ->
        do_huan(conn, room_id)

      String.starts_with?(arg, "huan ") ->
        dir = String.trim(String.trim_leading(arg, "huan"))

        cond do
          dir == "right" ->
            do_twist(conn, room_id, "right")

          dir == "left" ->
            do_twist(conn, room_id, "left")

          true ->
            Helpers.render_to_player(conn, @no_direction)
            conn
        end

      true ->
        Helpers.render_to_player(conn, @no_direction)
        conn
    end
  end

  # ---- do_twist ----

  defp do_twist(conn, room_id, dir) do
    # 门已开则拦截
    if Room.has_exit_by_id?(room_id, "down") do
      Helpers.render_to_player(conn, @already_open)
      conn
    end

    # 广播扭门环文案（排除行动者自己，$N→{npc}，VisionView 渲染）
    vision = if dir == "right", do: @twist_right, else: @twist_left
    conn1 = Helpers.broadcast_vision(conn, room_id, vision, exclude_actor: true)

    # 计数 +1
    key = if dir == "right", do: "right_trigger", else: "left_trigger"
    current = Room.get_state_by_id(room_id, key) || 0
    Room.put_state_by_id(room_id, key, current + 1)

    # check_trigger()
    check_trigger(conn1, room_id)
  end

  # ---- do_huan ----

  defp do_huan(conn, room_id) do
    character = current_char(conn)
    max_neili = max_neili(character)

    cond do
      max_neili < @min_neili ->
        Helpers.render_to_player(conn, @weak_neili)
        conn

      true ->
        # 重置触发计数
        Room.delete_state_by_id(room_id, "left_trigger")
        Room.delete_state_by_id(room_id, "right_trigger")

        Helpers.render_to_player(conn, @strong_neili)
        conn
    end
  end

  # ---- check_trigger ----

  defp check_trigger(conn, room_id) do
    left = Room.get_state_by_id(room_id, "left_trigger") || 0
    right = Room.get_state_by_id(room_id, "right_trigger") || 0

    cond do
      left == @left_need and right == @right_need and
          not Room.has_exit_by_id?(room_id, "down") ->
        do_open_passage(conn, room_id)

      true ->
        conn
    end
  end

  defp do_open_passage(conn, room_id) do
    # 1. 打开 down → gaochang:dadian
    Room.set_exit(room_id, "down", "gaochang:dadian")

    # 2. 房间广播成功文案（LPC message_vision，$N → {npc}）
    conn1 =
      Helpers.broadcast_vision(
        conn,
        room_id,
        @hiw <> "\n你成功的开启了高昌迷宫入口！\n" <> @nor
      )

    # 3. 经验/潜能/阅历奖励（LPC tell_object，仅行动者）
    character = current_char(conn1)
    exp = 500 + :rand.uniform(300)
    pot = 200 + :rand.uniform(150)
    sc = 50 + :rand.uniform(50)

    stats = Map.get(character.meta, :stats) || %{}

    new_stats = %{
      stats
      | combat_exp: (stats.combat_exp || 0) + exp,
        potential: (stats.potential || 0) + pot,
        score: (stats.score || 0) + sc
    }

    character = %{character | meta: %{character.meta | stats: new_stats}}
    Records.save(character)

    conn2 =
      conn1
      |> put_character(character)
      |> Helpers.render_to_player(
        @hic <>
          "通过这次的历练，你获得了" <>
          @nor <>
          number_to_chinese(exp) <>
          "点经验、" <>
          number_to_chinese(pot) <>
          "点潜能以及" <>
          number_to_chinese(sc) <> "点江湖阅历。\n\n"
      )

    # 4. 10 秒后自动关闭 down 出口（LPC call_out/remove_call_out）
    Kantele.World.RoomActions.DynamicExit.close_after(
      10_000,
      room_id,
      "gaochang_entrance_close",
      [{room_id, "down", "铁门缓缓移回原位，封住了通向大殿的通道。\n"}]
    )

    conn2
  end

  # ---- helpers ----

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c

  defp max_neili(%{meta: %{stats: stats}}) when is_map(stats),
    do: stats.max_neili || 0

  defp max_neili(_), do: 0

  defp number_to_chinese(n) when is_integer(n) do
    # 简单中文数字，用于奖励文案（LPC chinese_number/1）
    case n do
      0 -> "零"
      1 -> "一"
      2 -> "二"
      3 -> "三"
      4 -> "四"
      5 -> "五"
      6 -> "六"
      7 -> "七"
      8 -> "八"
      9 -> "九"
      10 -> "十"
      _ -> Integer.to_string(n)
    end
  end
end
