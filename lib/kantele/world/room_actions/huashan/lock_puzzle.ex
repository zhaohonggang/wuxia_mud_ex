defmodule Kantele.World.RoomActions.Huashan.LockPuzzle do
  @moduledoc """
  独孤九剑六室石门机关（`#64`：`d/huashan/s.c`、
  `tsr_room_dugu-jiujian.c`、`tsr_dugu-jiujian.c`）。

  - `lockroom1..6` 各随机分配一个字母 `A`..`F`（房间 state `lock_assignment`，
    重启后重新洗牌，对应 LPC 常驻管理对象 `tsr_dugu-jiujian` 的 `init_data`）；
  - 每个字母对应一组火炬位：`A=1345`、`B=236`、`C=1456`、`D=136`、`E=256`、`F=246`；
  - `move desk` 将当前房间的字母位按 `get_result/2`（对称差）并入 `lock_opened`；
    当六把火炬全部点亮（长度 6）时置 `lock_unlocked = 1`，开 `huashan:s` 的
    `enter → huashan:x` 并播报，180 + random(10) 秒后自动重排复位；
  - `huashan:s` 的 `look door` 由 `Kantele.World.ItemDescHandlers.HuashanSLookDoor`
    按当前火炬状态渲染「第几把火炬燃烧着」。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @s_room "huashan:s"
  @target "huashan:x"
  @assignment_key "lock_assignment"
  @opened_key "lock_opened"
  @unlocked_key "lock_unlocked"
  @reset_timer_key "exit_timer:lock_puzzle_reset"

  @room_ids ~w(
    huashan:lockroom1
    huashan:lockroom2
    huashan:lockroom3
    huashan:lockroom4
    huashan:lockroom5
    huashan:lockroom6
  )

  @unlock ~w(
    A:1345
    B:236
    C:1456
    D:136
    E:256
    F:246
  )
          |> Map.new(fn entry ->
            [letter, bits] = String.split(entry, ":")
            {letter, bits}
          end)

  @cn_digit %{"1" => "一", "2" => "二", "3" => "三", "4" => "四", "5" => "五", "6" => "六"}

  @busy "等你忙完了再说吧！\n"
  @what_move "你想移动什么？\n"
  @already_open "机关已经被打开了，这样是多此一举。\n"
  @rotated "$N将石桌用力的旋转，只听得不远处传来一阵轰隆隆的像是触动机关的声音。\n"
  @unlocked_msg "只听得轰隆隆几声，石门已陷入地下，露出了山洞的入口。\n"
  @closed_msg "只听得轰隆隆几声，石门升起将山洞封住了。\n"

  @impl true
  def run(conn, %{verb: "do_move", trailing: arg, room_id: room_id})
      when room_id in @room_ids do
    cond do
      String.trim(to_string(arg || "")) != "desk" ->
        Helpers.render_to_player(conn, @what_move)

      Common.busy_or_fighting?(Common.current(conn)) ->
        Helpers.render_to_player(conn, @busy)

      unlocked?() ->
        Helpers.render_to_player(conn, @already_open)

      true ->
        ensure_initialized()
        result = openlock(room_id)

        if result == "UNLOCKED" do
          conn
          |> Common.start_busy(1 + :rand.uniform(2))
          |> Common.vision(room_id, @rotated)
        else
          Common.start_busy(conn, 1 + :rand.uniform(2))
          Common.vision(conn, room_id, @rotated)
        end
    end
  end

  def run(_conn, _params), do: :not_handled

  @doc "确保房间分配与机关状态已初始化（幂等，等价 `init_data/1`）。"
  def ensure_initialized do
    if is_map(Common.get_room_state(@s_room, @assignment_key)) do
      :ok
    else
      reset()
    end
  end

  @doc "随机重排 A..F 到 lockroom1..6 并清空已开火炬（LPC `init_data/1`）。"
  def reset(announce? \\ false) do
    cancel_reset_timer()
    Common.put_room_state(@s_room, @assignment_key, random_assignment())
    Common.put_room_state(@s_room, @opened_key, "")
    Common.put_room_state(@s_room, @unlocked_key, 0)
    Room.delete_exit(@s_room, "enter")

    if announce? do
      Room.tell_room(%Room{id: @s_room}, @closed_msg)
    end

    :ok
  end

  @doc "当前已点亮的火炬数字串（未初始化时为空）。"
  def opened do
    case Common.get_room_state(@s_room, @opened_key) do
      str when is_binary(str) -> str
      _ -> ""
    end
  end

  def unlocked?, do: Common.truthy?(Common.get_room_state(@s_room, @unlocked_key))

  def assignment(room_id),
    do: get_in(Common.get_room_state(@s_room, @assignment_key) || %{}, [room_id])

  @doc "将中文数字串格式化为「第几把火炬燃烧着」（LPC `look_door/1`）。"
  def torch_description do
    cond do
      not is_map(Common.get_room_state(@s_room, @assignment_key)) ->
        "只见石门紧闭，上面插着六把火炬（huoju），但都熄灭了！\n"

      unlocked?() and String.length(opened()) == 6 ->
        "\n只见石门陷入地下，六把火炬烧得正旺！一个入口露了出来。\n"

      opened() == "" ->
        "只见石门紧闭，上面插着六把火炬（huoju），但都熄灭了！\n"

      true ->
        numbers =
          opened()
          |> String.graphemes()
          |> Enum.map(&Map.get(@cn_digit, &1, &1))
          |> Enum.join("、")

        "只见石门紧闭，第" <> numbers <> "把火炬燃烧着！\n"
    end
  end

  @doc "LPC `openlock(lock)`：并入当前房间字母对应的火炬位；满六位即解锁。"
  def openlock(room_id) do
    ensure_initialized()
    letter = assignment(room_id)

    case Map.get(@unlock, letter) do
      nil ->
        nil

      want ->
        current = opened()

        if current == "" do
          Common.put_room_state(@s_room, @opened_key, want)
          want
        else
          result = get_result(current, want)

          if String.length(result) == 6 do
            Common.put_room_state(@s_room, @unlocked_key, 1)
            Common.put_room_state(@s_room, @opened_key, result)
            Room.set_exit(@s_room, "enter", @target)
            Room.tell_room(%Room{id: @s_room}, @unlocked_msg)
            schedule_reset()
            "UNLOCKED"
          else
            Common.put_room_state(@s_room, @opened_key, result)
            cancel_reset_timer()
            result
          end
        end
    end
  end

  @doc "LPC `get_result(str1, str2)`：求两组火炬位按字符的对称差。"
  def get_result(str1, str2) do
    if str1 == str2 do
      ""
    else
      temp =
        for(
          c1 <- String.graphemes(str1),
          c2 <- String.graphemes(str2),
          c1 == c2,
          do: c1
        )
        |> Enum.join()

      if temp == "" do
        str1 <> str2
      else
        chars = String.graphemes(temp) |> Enum.uniq()

        Enum.reduce(chars, {str1, str2}, fn char, {s1, s2} ->
          {String.replace(s1, char, ""), String.replace(s2, char, "")}
        end)
        |> then(fn {s1, s2} -> s1 <> s2 end)
      end
    end
  end

  defp random_assignment do
    letters = ["A", "B", "C", "D", "E", "F"] |> Enum.shuffle()

    @room_ids
    |> Enum.zip(letters)
    |> Map.new()
  end

  defp schedule_reset do
    cancel_reset_timer()
    delay = (180 + :rand.uniform(10)) * 1_000

    case :timer.apply_after(delay, __MODULE__, :reset, [true]) do
      {:ok, tref} ->
        Room.put_state_by_id(@s_room, @reset_timer_key, tref)
        :ok

      _ ->
        :ok
    end
  end

  defp cancel_reset_timer do
    case Room.get_state_by_id(@s_room, @reset_timer_key) do
      nil ->
        :ok

      tref ->
        :timer.cancel(tref)
        Room.delete_state_by_id(@s_room, @reset_timer_key)
        :ok
    end
  end
end
