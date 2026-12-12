defmodule Kantele.Character.SaCommand do
  @moduledoc """
  区域坐标设定命令：`sa`（LPC `cmds/arch/sa.c`）。

  已实现 LPC 的格数据读写主干：`sa`（当前格信息）、`sa loads`（载入坐标表）、
  `sa loads FILE AMOUNT`、`sa detail TITLE DETAIL`、`sa area_exit FILE X Y`、
  `sa TYPE VALUE` 与 `sa TYPE delete`。写入经 `Area.update_area/2` 落到 ZoneCache，
  并由 `Area.refresh_room/3` 同步运行中的格 Room。

  A6 已接入 `sa pattern`（列表）、`sa pattern <编号>`（内容）与
  `sa pattern <编号> -s`（套用到当前格），等价 LPC `areapatternd.c`。

  明确差异（非静默简化）：LPC `sa save`/`save_ansi`/`save_html`
  依赖 EFUN 对象存档与即时地图档，按 `docs/area-子系统移植计划.zh-CN.md` §6
  持续收口；本命令对尚未落盘的路径给出明确提示。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.CommandView
  alias Kantele.World.Area
  alias Kantele.World.AreaPattern
  alias Kantele.World.AreaStore
  alias Kantele.World.ZoneCache

  def run(conn, %{"arg" => arg}) do
    case authorize(conn) do
      {:halt, halted_conn} ->
        halted_conn

      {:ok, _character, area, x, y} ->
        case String.trim(arg) do
          "" ->
            reply(conn, show_info(area, x, y))

          "loads" ->
            reply(conn, show_loads(area))

          "save" ->
            reply(conn, save_area_data(area))

          "save_ansi" ->
            reply(conn, save_area_map(:ansi, area))

          "save_html" ->
            reply(conn, save_area_map(:html, area))

          "pattern" <> rest ->
            dispatch_pattern(conn, area, x, y, String.trim(rest))

          raw ->
            dispatch_set(conn, area, x, y, raw)
        end
    end
  end

  def run(conn, _params) do
    case authorize(conn) do
      {:halt, halted_conn} -> halted_conn
      {:ok, _character, area, x, y} -> reply(conn, show_info(area, x, y))
    end
  end

  # ---- 权限与定位 ----

  defp authorize(conn) do
    character = conn.character

    cond do
      not Access.archwizp(character) ->
        {:halt, reply(conn, "這指令只能在區域中使用。\n")}

      Area.room_id?(character.room_id) == false ->
        {:halt, reply(conn, "這指令只能在區域中使用。\n")}

      true ->
        case Area.find_by_room_id(character.room_id) do
          {:ok, area, x, y} ->
            # LPC `cmds/arch/sa.c:110`：`/world/` 下的地区需 wiz_level >= 4。
            if world_area?(area) and Access.wiz_level(character) < 4 do
              {:halt, reply(conn, "你沒有權利編輯這個地區。\n")}
            else
              {:ok, character, area, x, y}
            end

          _ ->
            {:halt, reply(conn, "這指令只能在區域中使用。\n")}
        end
    end
  end

  defp world_area?(%Area{id: id}), do: String.starts_with?(id, "world:")

  # ---- 写入分派 ----

  defp dispatch_set(conn, area, x, y, raw) do
    {type, value} = split_arg(raw)

    cond do
      is_nil(type) or is_nil(value) ->
        reply(conn, "指令參數不正確。\n")

      value == "delete" ->
        apply_update(
          conn,
          area,
          x,
          y,
          fn a -> Area.delete_data(a, x, y, type) end,
          "你將座標 (#{x},#{y}) 的 #{type} 資料刪除。\n"
        )

      type == "detail" ->
        case split_arg(value) do
          {title, detail} when is_binary(title) and is_binary(detail) ->
            apply_update(
              conn,
              area,
              x,
              y,
              fn a -> Area.set_detail(a, x, y, title, detail) end,
              "設定細節描述成功。\n"
            )

          _ ->
            reply(conn, "設定細節描述失敗。\n")
        end

      type == "loads" ->
        case split_arg(value) do
          {file, amount_str} when is_binary(file) and is_binary(amount_str) ->
            case Integer.parse(amount_str) do
              {amount, ""} when amount > 0 ->
                apply_update(
                  conn,
                  area,
                  x,
                  y,
                  fn a -> Area.set_loads(a, x, y, file, amount) end,
                  "區域載入对象設定成功。\n"
                )

              _ ->
                reply(conn, "區域載入对象設定錯誤。 (指令格式：sa loads FILE_NAME AMOUNT)\n")
            end

          _ ->
            reply(conn, "區域載入对象設定錯誤。 (指令格式：sa loads FILE_NAME AMOUNT)\n")
        end

      type == "area_exit" ->
        case String.split(value, " ", parts: 3) do
          [file, xs, ys] ->
            with {ex, ""} <- Integer.parse(xs),
                 {ey, ""} <- Integer.parse(ys) do
              apply_update(
                conn,
                area,
                x,
                y,
                fn a -> Area.set_area_exit(a, x, y, file, ex, ey) end,
                "區域形式出口設定成功。\n"
              )
            else
              _ -> reply(conn, "區域形式出口設定錯誤。 (指令格式：sa area_exit FILE_NAME X_AXIS Y_AXIS)\n")
            end

          _ ->
            reply(conn, "區域形式出口設定錯誤。 (指令格式：sa area_exit FILE_NAME X_AXIS Y_AXIS)\n")
        end

      true ->
        apply_update(
          conn,
          area,
          x,
          y,
          fn a -> Area.set_data(a, x, y, type, value) end,
          "你將座標 (#{x},#{y}) 的 #{type} 資料設定為 #{value} 。\n"
        )
    end
  end

  # ---- A6：区域存档与地图档（area.c::save / map.c::*_save） ----

  defp save_area_data(area) do
    zone_id = area.id |> String.split(":") |> hd()

    areas =
      case ZoneCache.get(zone_id) do
        {:ok, zone} ->
          Map.get(zone, :areas, [])
          |> Enum.map(fn candidate -> if candidate.id == area.id, do: area, else: candidate end)

        _ ->
          [area]
      end

    case AreaStore.save_zone(zone_id, areas) do
      {:ok, _path} -> "區域儲存成功。\n"
      _ -> "區域儲存失敗。\n"
    end
  end

  defp save_area_map(:ansi, area) do
    case Area.map_ansi_save(area) do
      {:ok, [path]} ->
        "儲存ANSI檔成功(#{path})。\n"

      {:ok, [left, right]} ->
        "因為此area寬度超過五十個字大小，故分成左右二個圖檔儲存。\n" <>
          "儲存左半邊ANSI檔成功(#{left})。\n" <> "儲存右半邊ANSI檔成功(#{right})。\n"

      _ ->
        "儲存ANSI檔失敗。\n"
    end
  end

  defp save_area_map(:html, area) do
    case Area.map_html_save(area) do
      {:ok, _path} -> "儲存HTML檔成功。\n"
      _ -> "儲存HTML檔失敗。\n"
    end
  end

  # ---- A6：Area Pattern（areapatternd.c） ----

  defp dispatch_pattern(conn, _area, _x, _y, "") do
    reply(conn, AreaPattern.list_text())
  end

  defp dispatch_pattern(conn, area, x, y, raw) do
    case parse_pattern_arg(raw) do
      {:info, index} ->
        reply(conn, AreaPattern.info_text(index))

      {:apply, index} ->
        case AreaPattern.apply_to_area(area, index, x, y) do
          {:ok, updated, lines, style} ->
            case Area.update_area(area.id, fn _ -> {:ok, updated} end) do
              {:ok, persisted} ->
                refresh_pattern_cells(persisted, x, y, style)
                reply(conn, lines <> "ok.\n")

              _ ->
                reply(conn, "設定失敗。\n")
            end

          _ ->
            reply(conn, "設定失敗。\n")
        end

      :invalid ->
        reply(conn, "指令參數不正確。\n")
    end
  end

  defp parse_pattern_arg(raw) when is_binary(raw) do
    cond do
      match = Regex.run(~r/^(\d+)\s+-s$/i, raw) ->
        {:apply, match |> Enum.at(1) |> String.to_integer()}

      match = Regex.run(~r/^(\d+)$/, raw) ->
        {:info, match |> Enum.at(1) |> String.to_integer()}

      true ->
        :invalid
    end
  end

  defp parse_pattern_arg(_), do: :invalid

  defp refresh_pattern_cells(area, x, y, style) do
    style
    |> Enum.flat_map(fn {_key, rows} ->
      for {row, dy} <- Enum.with_index(rows),
          {_cell, dx} <- Enum.with_index(row),
          do: {x + dx, y + dy}
    end)
    |> MapSet.new()
    |> Enum.each(fn {px, py} -> Area.refresh_room(area, px, py) end)
  end

  defp apply_update(conn, area, x, y, fun, success_text) do
    case Area.update_area(area.id, fun) do
      {:ok, updated} ->
        Area.refresh_room(updated, x, y)
        reply(conn, success_text)

      {:error, :out_of_scope} ->
        reply(conn, "設定失敗。\n")

      _ ->
        reply(conn, "設定失敗。\n")
    end
  end

  # ---- 展示 ----

  defp show_info(area, x, y) do
    loads = Area.query_loads(area, x, y)
    detail = Area.query_detail(area, x, y)
    exit = Area.query_area_exit(area, x, y)
    no_fight = if area.no_fight, do: "1", else: "0"

    [
      "====================================================================\n",
      "區域：#{area.name} (#{area.id})  坐標：(#{x},#{y})  尺寸：#{area.x_size}x#{area.y_size}\n",
      "no_fight：#{no_fight}\n",
      "loads：#{format_map(loads)}\n",
      "detail：#{format_map(detail)}\n",
      "area_exit：#{format_exit(exit)}\n",
      "====================================================================\n"
    ]
    |> Enum.join()
  end

  defp show_loads(area) do
    cells =
      area.cells
      |> Enum.filter(fn {_coord, cell} -> map_size(cell.loads) > 0 end)
      |> Enum.sort_by(fn {{x, y}, _cell} -> {y, x} end)

    if cells == [] do
      "這個區域目前都還沒有要載入的对象。\n"
    else
      lines =
        Enum.map(cells, fn {{x, y}, cell} ->
          "(#{x},#{y}) #{format_map(cell.loads)}\n"
        end)

      [
        "==================== 目前這個區域有載入对象的座標 ====================\n"
        | lines
      ]
      |> Enum.concat(["======================================================================\n"])
      |> Enum.join()
    end
  end

  defp format_map(map) when map_size(map) == 0, do: "無"

  defp format_map(map),
    do: map |> Enum.map(fn {k, v} -> "#{k}=#{inspect(v)}" end) |> Enum.join(" ")

  defp format_exit(nil), do: "無"
  defp format_exit(exit), do: "#{exit.filename} (#{exit.x_axis},#{exit.y_axis})"

  defp split_arg(raw) do
    raw
    |> String.trim()
    |> String.split(" ", parts: 2)
    |> case do
      [type] -> {type, nil}
      [type, value] -> {type, String.trim(value)}
      _ -> {nil, nil}
    end
  end

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
