defmodule Kantele.World.RoomActions.Hengyang.Xuanya.Tiao do
  @moduledoc """
  悬崖边（`d/hengyang/xuanya.c`）的 `do_tiao`（`add_action("do_tiao", ({"tiao","jump"}))`）。

  `tiao/jump ya|xuanya|悬崖`：往悬崖下跳，落到 `hengyang:xuanyadi`、
  昏厥并重创 `max_qi / 2`；62/99 概率发江湖谣言「不幸坠下衡山悬崖，生死不明」。

  LPC 原文见 `d/hengyang/xuanya.c:32-71`。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @target "hengyang:xuanyadi"
  @msg "\n你鼓起勇气往悬崖下一跳，耳边的风“呼呼”作响，你感觉越落越快，一颗心都要掉了出来，猛然间你看见下面有一棵大树，\n你伸手抓住树枝，但是树枝却“啪”的一声断了，你重重地摔在地上，顿时昏了过去。\n\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    arg = String.trim(arg || "")

    cond do
      arg not in ["ya", "xuanya", "悬崖"] ->
        :not_handled

      true ->
        combat = Helpers.current(conn).meta.combat || %Combat{}

        if Combat.busy?(combat) or Combat.fighting?(combat) do
          Helpers.render_to_player(conn, "你现在正忙着呢。\n")
        else
          conn
          |> Helpers.render_to_player(@msg)
          |> Helpers.move_to(@target)
          |> Break.unconcious()
          |> wound_half_qi()
        end
    end
  end

  def run(_conn, _params), do: :not_handled

  defp wound_half_qi(conn) do
    c = Helpers.current(conn)
    max_qi = (c.meta.vitals || %{max_qi: 0}).max_qi || 0

    case Damage.receive_damage(c, :qi, div(max_qi, 2)) do
      {:ok, c2} -> %{conn | private: %{conn.private | update_character: c2}}
      _ -> conn
    end
  end
end
