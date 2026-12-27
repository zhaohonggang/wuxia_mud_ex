defmodule Kantele.World.RoomActions.Shenfeng.Shanjiao.Climb do
  @moduledoc """
  `d/shenfeng/shanjiao.c` 的 `do_climb`（`add_action("do_climb", "climb")`）。

  `climb up`：旧房广播（排除行动者）「只见<name>战战兢兢地往神峰上爬去。」→
  移到 `shenfeng:shenfeng` → 私发「\\n你费了好大劲，终于爬上了神峰，累得你直喘粗气。\\n\\n」→
  新房广播（排除行动者）「只见<name>气喘嘘嘘地爬了上来。\\n」。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @dest_room "shenfeng:shenfeng"
  @what "你要往哪个方向爬？\n"
  @leave_tail "战战兢兢地往神峰上爬去。\n"
  @self_text "\n你费了好大劲，终于爬上了神峰，累得你直喘粗气。\n\n"
  @arrive_tail "气喘嘘嘘地爬了上来。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg || "") != "up" do
      Helpers.render_to_player(conn, @what)
    else
      name = current(conn).name

      conn
      |> Helpers.broadcast_vision(room_id, "只见" <> name <> @leave_tail, exclude_actor: true)
      |> Helpers.move_to(@dest_room)
      |> Helpers.render_to_player(@self_text)
      |> Helpers.broadcast_vision(@dest_room, "只见" <> name <> @arrive_tail, exclude_actor: true)
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
