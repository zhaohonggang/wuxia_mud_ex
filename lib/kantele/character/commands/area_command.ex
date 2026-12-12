defmodule Kantele.Character.AreaCommand do
  @moduledoc """
  区域全图命令：`area`（LPC `cmds/usr/area.c`）。

  LPC 从 `<area>.ansi` / `<area>_left.ansi` / `<area>_right.ansi` 读预生成地图；
  ex 从 area 的 `map_ansi` 数据读取（可由 UCL `areas "<id>" { map_ansi = "..." }` 提供）。
  没有地图档时按 LPC 原文提示，不伪造 ASCII 地图。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.World.Area

  def run(conn, _params) do
    room_id = conn.character.room_id

    case Area.find_by_room_id(room_id) do
      {:ok, area, _x, _y} ->
        case Area.map_text(area) do
          nil -> reply(conn, "目前這個區域沒有地圖檔。\n")
          text -> reply(conn, text)
        end

      _ ->
        reply(conn, "這個指令只適用在區域環境中。\n")
    end
  end

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
