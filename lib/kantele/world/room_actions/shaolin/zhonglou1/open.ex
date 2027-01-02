defmodule Kantele.World.RoomActions.Shaolin.Zhonglou1.Open do
  @moduledoc """
  `d/shaolin/zhonglou1.c` 的 `do_open`（`open brick` 撬开钟楼一层暗道）。

  LPC 原文要点：

  - `!arg || arg == ""` 或 `arg != "brick"` → `return 0`（`:not_handled`，
    放行全局 `open`，本房没有 doors 配置）
  - `arg == "brick"` 且身上无 `blade` → `notify_fail("空手挖？ 恐怕不行吧！\n")`
  - `query("exits/down")` 已存在 → `return 0`
  - 否则广播撬砖三行文案、开 `down` → `shaolin:andao3`、向邻房写
    `up` → `shaolin:zhonglou1` 并广播、安排 3 秒后 `close_passage`

  定时回调由 `Kantele.World.RoomActions.Shaolin.Zhonglou1.ClosePassage` 落地
  （4 名僧兵落位开战 + 封洞）。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support
  alias Kantele.World.RoomActions.Shaolin.Zhonglou1.ClosePassage

  @neighbor "shaolin:andao3"
  @brick_vision "$N走到楼梯下，趴在地上，试着用戒刀伸进青砖缝里，慢慢的撬着……\n" <>
                  "等到青砖一块块地起了出来，地上露出一个大洞，几排石阶往下伸去，\n" <>
                  "从这里分明通向一个暗道。\n"
  @neighbor_vision "天花板忽然发出轧轧的声音，露出一个向上的阶梯。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg)

    cond do
      arg != "brick" ->
        :not_handled

      not Helpers.carries?(Support.current(conn), "blade") ->
        Helpers.render_to_player(conn, "空手挖？ 恐怕不行吧！\n")

      DynamicExit.open?(room_id, "down") ->
        :not_handled

      true ->
        conn
        |> DynamicExit.open(room_id, "down", @neighbor, @brick_vision)
        |> open_neighbor()
        |> then(fn c ->
          ClosePassage.schedule()
          c
        end)
    end
  end

  defp open_neighbor(conn) do
    Room.set_exit(@neighbor, "up", "shaolin:zhonglou1")
    Room.tell_room(%Room{id: @neighbor}, @neighbor_vision)
    conn
  end
end
