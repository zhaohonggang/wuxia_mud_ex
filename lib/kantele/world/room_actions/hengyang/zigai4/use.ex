defmodule Kantele.World.RoomActions.Hengyang.Zigai4.Use do
  @moduledoc """
  水莲洞内（`d/hengyang/zigai4.c`）的 `do_use`（`add_action("do_use", "use")`）。

  `use fire`：须随身带火折（`fire`），置 `temp["marks/点"] = 1`，供 `zou` 使用。
  其它参数 / 无火折 → `:not_handled`（LPC `return 0`）。

  LPC 原文见 `d/hengyang/zigai4.c:52-66`。
  """
  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Trigger

  @fire_name "fire"
  @mark_key "marks/点"

  @impl true
  def run(conn, %{trailing: arg}) do
    cond do
      String.trim(arg || "") != "fire" -> :not_handled
      not Helpers.carries?(Trigger.current(conn), @fire_name) -> :not_handled
      true -> Trigger.render(conn, "\n你将火折点然了。\n\n") |> Trigger.put_temp(@mark_key, 1)
    end
  end

  def run(_conn, _params), do: :not_handled
end
