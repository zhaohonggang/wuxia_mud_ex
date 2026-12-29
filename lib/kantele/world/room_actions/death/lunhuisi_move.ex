defmodule Kantele.World.RoomActions.Death.Lunhuisi.Move do
  @moduledoc """
  `d/death/lunhuisi.c` 的 `do_move`（`add_action("do_move", "move/push/pull")`）。

  - 空参数：return 0 → :not_handled（交回全局 move 命令）
  - arg == "table"：提示石桌纹丝不动，return 1 → 已处理
  - 其他参数：return 0 → :not_handled
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @table_msg "你用尽了全身力气想移动石桌，可是它犹如在地面生根一般，纹丝不动。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    trimmed = String.trim(arg)

    cond do
      trimmed == "" ->
        :not_handled

      trimmed == "table" ->
        Helpers.render_to_player(conn, @table_msg)

      true ->
        :not_handled
    end
  end
end
