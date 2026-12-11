defmodule Kantele.World.RoomActions.BackPassage do
  @moduledoc """
  房间密道捷径 `back`（对应 LPC `d/city/ma_chufang.c` 与
  `d/chengdu/qingyanggong.c` 的 `do_back()`）。

  - 柴房（`city:ma_chufang`）：五毒教弟子进入后得到密信（置 `want_back_wudu`），
    输入 `back` 经水缸下密道直通五毒教密道（`wudu:midao5`）。
  - 青羊宫（`chengdu:qingyanggong`）：峨嵋派弟子进入后得到密信（置 `want_leave`），
    输入 `back` 经树林密道直通峨嵋华藏庵密道（`emei:midao5`）。

  进房触发（发密信 + 置 temp）见 `Kantele.World.RoomItemInit.on_enter/3`；
  本模块只负责 `back` 动词的「有 temp 才传送」判定（LPC `if (me->query_temp(...))`）。

  LPC 原文：

      int do_back()
      {
          object me = this_player();
          if (me->query_temp("want_back_wudu"))
          {
              message("vision", HIC "忽然间只见" + me->name() + HIC
                                "身形一晃，竟没了踪影。\\n" NOR,
                                environment(me), ({me}));
              me->move("/d/wudu/midao5");
              tell_object(me, HIC "\\n你钻进了柴房水缸下的密道。\\n\\n" NOR);
          }
          return 1;
      }
  """

  @behaviour Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  # room_id => %{flag, to, vanish, tell}
  @rooms %{
    "city:ma_chufang" => %{
      flag: "want_back_wudu",
      to: "wudu:midao5",
      vanish: "忽然间只见$N身形一晃，竟没了踪影。\n",
      tell: "\n你钻进了柴房水缸下的密道。\n\n"
    },
    "chengdu:qingyanggong" => %{
      flag: "want_leave",
      to: "emei:midao5",
      vanish: "忽然间只见$N身形一晃，竟没了踪影。\n",
      tell: "\n你钻进了青羊观树林内的密道。\n\n"
    }
  }

  @impl true
  def run(%{character: nil}, _params), do: :not_handled

  def run(conn, %{room_id: room_id, verb: "do_back"}) do
    case Map.get(@rooms, room_id) do
      nil ->
        :not_handled

      %{flag: flag, to: to, vanish: vanish, tell: tell} ->
        character = current(conn)
        temp = (character.meta && character.meta.temp) || %{}

        if Map.get(temp, flag) do
          conn
          |> Helpers.broadcast_vision(room_id, vanish, exclude_actor: true)
          |> Helpers.render_to_player(tell)
          |> Helpers.move_to(to)
        else
          # LPC do_back 在 temp 未置时什么都不做（仍 return 1），这里同样静默
          conn
        end
    end
  end

  def run(_conn, _params), do: :not_handled

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
