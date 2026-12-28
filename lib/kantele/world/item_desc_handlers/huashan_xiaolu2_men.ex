defmodule Kantele.World.ItemDescHandlers.HuashanXiaolu2Men do
  @moduledoc """
  华山小山路 `look_men()`（`d/huashan/xiaolu2.c`，`#64`）：

  - 门已开（`huashan:xiaolu2` 的 `east` 出口存在）→ 「门上挂了个牌子：华山小筑\n」
  - 小筑 `person_inside > 0` → 「门上挂了个牌子：打扰一次、罚跪三天!\n」
  - 否则 → 「门上挂了个牌子：华山派休息室\n」
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView
  alias Kantele.World.RoomActions.DynamicExit
  alias Kantele.World.RoomActions.Huashan.DoorTimer

  @open "门上挂了个牌子：华山小筑\n"
  @occupied "门上挂了个牌子：打扰一次、罚跪三天!\n"
  @idle "门上挂了个牌子：华山派休息室\n"

  def run(context, requester, _params) do
    text =
      cond do
        DynamicExit.open?("huashan:xiaolu2", "east") -> @open
        DoorTimer.person_inside() > 0 -> @occupied
        true -> @idle
      end

    render(context, requester.pid, CommandView, "text", %{text: text})
  end
end
