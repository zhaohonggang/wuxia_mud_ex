defmodule Kantele.World.RoomActions.Tulong.Haigang.Accept do
  @moduledoc """
  `d/tulong/tulong/haigang.c` 的 `do_accept()` + `moveto()` / `arrive1()` / `arrive2()`。

  LPC 流程：

      if (!me->query_temp("to_wang")) return notify_fail("什么？\n");
      if (bai->query_temp("go")) return notify_fail("真是可惜，已经有人比你早一步参加了。\n");
      tell_object(me, "你决定去参加扬刀立威大会。\n\n");
      bai->set_temp("go", 1);
      me->start_busy(15);
      call_out("moveto", 10, me);      # 广播开船 → move(tulong:boat) → call_out("arrive1", 10)
      call_out("arrive1", 10, me);     # 广播睡意朦胧 → call_out("arrive2", 10)
      call_out("arrive2", 10, me);     # 广播下船 → move(tulong:boat2) + tell_object

  ## 进程边界

  - 白龟寿的 `go` temp 以房间 `tulong:daobian` 的 state `"bai_go"` 表达
    （NPC 进程状态无法由玩家进程直接写，房间 state 是等价的共享位）。
  - 三段 `call_out` 用 `Process.send_after` + `trap/effect` 投递到玩家进程，
    传送带 `{:force_move_if_in, expected, dest, text}` 守卫；`:vision`
    按当时所在房间广播。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Tulong.Schedule

  @haigang "tulong:haigang"
  @daobian "tulong:daobian"
  @boat "tulong:boat"
  @boat2 "tulong:boat2"
  @bai_go "bai_go"
  @to_wang "to_wang"

  @decide "你决定去参加扬刀立威大会。\n\n"
  @board "\n$N坐上了天鹰教的大船，听到舵子手喊道：“开船了！”大船慢慢的向大海驶进。\n\n"
  @drift "\n天鹰教的大船在大海上慢慢的漂着……$N不禁感到睡意朦胧。\n"
  @land "\n$N突然听到一声惊喝：“到了，下船吧！”$N顿时提起精神跟着天鹰教教众下了船。\n\n"
  @arrive "\n你跟随天鹰教到达了王盘山岛边。\n\n"

  @impl true
  def run(conn, %{room_id: @haigang}) do
    char = Helpers.current(conn)

    cond do
      not truthy?(PlayerMeta.get_temp(char.meta, @to_wang)) ->
        Helpers.render_to_player(conn, "什么？\n")

      Room.get_state_by_id(@daobian, @bai_go) ->
        Helpers.render_to_player(conn, "真是可惜，已经有人比你早一步参加了。\n")

      true ->
        accept(conn, char)
    end
  end

  def run(conn, _params), do: conn

  defp accept(conn, char) do
    Room.put_state_by_id(@daobian, @bai_go, 1)

    combat = Combat.start_busy(char.meta.combat || %Combat{}, 15)
    char = %{char | meta: PlayerMeta.delete_temp(%{char.meta | combat: combat}, @to_wang)}
    Records.save(char)

    conn = put_character(conn, char) |> Helpers.render_to_player(@decide)

    pid = char.pid

    Schedule.send_effects(
      pid,
      [
        {:vision, @board},
        {:force_move_if_in, @haigang, @boat, ""}
      ],
      10_000
    )

    Schedule.send_effects(pid, [{:vision, @drift}], 20_000)

    Schedule.send_effects(
      pid,
      [
        {:vision, @land},
        {:force_move_if_in, @boat, @boat2, @arrive}
      ],
      30_000
    )

    conn
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
