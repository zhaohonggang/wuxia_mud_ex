defmodule Kantele.World.ItemDescHandlers.HuashanSLookDoor do
  @moduledoc """
  华山峭壁 `look_door()`（`d/huashan/s.c`，`#64`）：按六室机关已点亮的火炬位渲染石门状态。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.World.RoomActions.Huashan.LockPuzzle

  def run(context, requester, _params) do
    render(context, requester.pid, CommandView, "text", %{
      text: LockPuzzle.torch_description()
    })
  end
end
