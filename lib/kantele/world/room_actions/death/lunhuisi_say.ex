defmodule Kantele.World.RoomActions.Death.Lunhuisi.Say do
  @moduledoc """
  `d/death/lunhuisi.c` 的 `do_say`（`add_action("do_say", "say")`）。

  - 空参数：return 0 → :not_handled（交回全局 say 命令）
  - arg == "天地崩裂时" 且 poem_said != 1：广播触发文案，置 poem_said=1，重置房间描述
  - arg == "天地崩裂时" 且 poem_said == 1：私发回荡文案
  - 其他参数：return 0 → :not_handled
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @poem "天地崩裂时"
  @poem_said_key "poem_said"

  @first_vision "\n只听$N猛然高声喝道：“天地崩裂时！”\n话音刚落，地面突然「轰隆隆」晃动了几下。青石桌案表层的石屑登时脱落，露出了一个石盘。\n\n"
  @repeat_msg "\n你对着大堂一声猛喝，声音在司内回荡了好一阵才消逝。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    trimmed = String.trim(arg)

    cond do
      trimmed == "" ->
        :not_handled

      trimmed == @poem ->
        if poem_said?(room_id) do
          Helpers.render_to_player(conn, @repeat_msg)
        else
          conn
          |> Helpers.broadcast_vision(room_id, @first_vision)
          |> put_poem_said(room_id)
          |> mark_recreated(room_id)
        end

      true ->
        :not_handled
    end
  end

  defp poem_said?(room_id) do
    case Room.get_state_by_id(room_id, @poem_said_key) do
      1 -> true
      _ -> false
    end
  end

  defp put_poem_said(conn, room_id) do
    Room.put_state_by_id(room_id, @poem_said_key, 1)
    conn
  end

  defp mark_recreated(conn, _room_id) do
    # LPC recreate() 改变房间 long/short/item_desc。UCL 房间描述为静态数据，
    # 此处仅置位状态标记供后续检查；实际描述变更由 UCL 数据层决定。
    conn
  end
end
