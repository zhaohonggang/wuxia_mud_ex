defmodule Kantele.World.RoomActions.Jingzhou.Tiesuo.Jump do
  @moduledoc """
  荆州江中铁索（`d/jingzhou/tiesuo.c`）的 `do_jump`（`add_action("jump","do_jump")`）。

  `jump down`：纵身跳江，10% 概率淹死，否则昏厥。
  其它参数 → `:not_handled` 放行全局 jump。

  LPC 原文：

      if (arg == "down") {
          tell_object(me, "你奋不顾身的跳进了江中，一阵江水涌来……\\n");
          if (random(10) == 0) {
              me->die();
              return 1;
          }
          me->unconcious();
          return 1;
      }
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @jump_msg "你奋不顾身的跳进了江中，一阵江水涌来……\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg == "down" ->
        conn = Helpers.render_to_player(conn, @jump_msg)
        conn = Helpers.broadcast_vision(conn, room_id, "$N纵身跳进江中，一阵江水涌来……\n")
        handle_jump_result(conn)

      true ->
        :not_handled
    end
  end

  def run(conn, _params), do: conn

  defp handle_jump_result(conn) do
    if :random.uniform(10) == 1 do
      Break.die(conn)
    else
      Break.unconcious(conn)
    end
  end
end
