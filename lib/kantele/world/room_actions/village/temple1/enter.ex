defmodule Kantele.World.RoomActions.Village.Temple1.Enter do
  @moduledoc """
  d/village/temple1.c: do_enter("hole")。

  LPC 逻辑：
    1. arg != "hole" → return 0（放行全局 enter/look）
    2. arg == "hole" 且 marks/王 已置 → 玩家移动到 temple2，广播 vision 文案
    3. arg == "hole" 且 marks/王 未置 → write("你没事那麽爱钻洞啊?!\n")
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @no_mark "你没事那麽爱钻洞啊?!\n"
  @enter_vision "$N一弯腰往洞里走了进去。\n"
  @arrive_vision "$N从洞里走了进来。\n"

  @impl true
  def run(conn, %{room_id: room_id, trailing: trailing}) do
    arg = String.trim(trailing || "")

    cond do
      arg != "hole" ->
        # LPC `return 0`：不拦截，放行全局 enter/look
        :not_handled

      Helpers.flag?(current_char(conn), "marks/王") ->
        do_enter_hole(conn, room_id)

      true ->
        Helpers.render_to_player(conn, @no_mark)
        conn
    end
  end

  defp do_enter_hole(conn, room_id) do
    name = current_char(conn) |> Map.get(:name, "这位")

    # 1. 在 temple1 广播「一弯腰往洞里走了进去」，行动者自己不收（LPC message 语义）
    conn1 =
      Helpers.broadcast_vision(
        conn,
        room_id,
        String.replace(@enter_vision, "$N", name),
        exclude_actor: true
      )

    # 2. 瞬移到 temple2
    conn2 = Helpers.move_to(conn1, "village:temple2")

    # 3. 在 temple2 广播「从洞里走了进来」，行动者自己不收
    Helpers.broadcast_vision(
      conn2,
      "village:temple2",
      String.replace(@arrive_vision, "$N", name),
      exclude_actor: true
    )
  end

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c
end
