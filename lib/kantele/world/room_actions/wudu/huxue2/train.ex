defmodule Kantele.World.RoomActions.Wudu.Huxue2.Train do
  @moduledoc """
  R15 `d/wudu/huxue2.c::do_train`（verb `rain`，虎穴深处练功）。

  LPC 源：`add_action("do_train", "rain")`，但 `do_train` 函数在 LPC 原版中
  未定义（仅注册动词，无函数体）。ex 侧按动词注册落地 handler，给出
  练功文案并返回 conn，忠实复现 LPC 注册的动作入口。

  LPC 依据：`d/wudu/huxue2.c` init() 中 `add_action("do_train", "rain")`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Wudu.Common

  @room_id "wudu:huxue2"

  @impl true
  def run(conn, %{verb: "rain", room_id: @room_id}) do
    Common.render(conn, "你在虎穴深处之中，对着一堆白骨默默练功，心中默念武道心法。\n")
  end

  def run(_conn, _params), do: :not_handled
end
