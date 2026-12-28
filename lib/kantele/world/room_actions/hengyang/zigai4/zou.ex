defmodule Kantele.World.RoomActions.Hengyang.Zigai4.Zou do
  @moduledoc """
  水莲洞内（`d/hengyang/zigai4.c`）的 `do_zou`（`add_action("do_zou", "zou")`）。

  `zou`：须 `temp["marks/点"]`（`use fire` 或入房自带火折），
  非忙/非战斗 → 移到 `hengyang:outzigai`。

  LPC 原文见 `d/hengyang/zigai4.c:36-49`。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Trigger

  @mark_key "marks/点"
  @target "hengyang:outzigai"

  @impl true
  def run(conn, %{trailing: _arg}) do
    combat = Trigger.current(conn).meta.combat || %Combat{}

    cond do
      not Trigger.temp(conn, @mark_key) ->
        Helpers.render_to_player(conn, "\n这里一片漆黑，如果没有火光寸步难行。\n\n")

      Combat.busy?(combat) or Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, "\n你现在正忙着呢。\n\n")

      true ->
        Helpers.move_to(conn, @target)
    end
  end

  def run(conn, _params), do: conn
end
