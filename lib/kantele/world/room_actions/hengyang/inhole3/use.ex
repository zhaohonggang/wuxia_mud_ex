defmodule Kantele.World.RoomActions.Hengyang.Inhole3.Use do
  @moduledoc """
  水帘洞内（`d/hengyang/inhole3.c`）的 `do_use`（`add_action("do_use", "use")`）。

  `use fire`：须随身带火折（`fire`），置 `temp["marks/走1"] = 1`，
  提示可顺着走(zou)下去。UCL 已把点火后的长描述写进 `description`。
  其它参数 / 无火折 → `:not_handled`（LPC `return 0`）。

  LPC 原文见 `d/hengyang/inhole3.c:29-50`。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Trigger

  @fire_name "fire"
  @mark_key "marks/走1"
  @lit "\n你点燃了火折，发现洞中似乎有一条路可以顺着走(zou)下去。\n\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    cond do
      String.trim(arg || "") != "fire" -> :not_handled
      not Helpers.carries?(Trigger.current(conn), @fire_name) -> :not_handled
      true -> Trigger.render(conn, @lit) |> Trigger.put_temp(@mark_key, 1)
    end
  end

  def run(_conn, _params), do: :not_handled
end
