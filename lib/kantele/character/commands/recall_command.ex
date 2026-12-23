defmodule Kantele.Character.RecallCommand do
  @moduledoc """
  回城命令：`recall`（cmds/usr/recall.c）

  把玩家传送回当前区域（zone）的起始房间。起始房间按 `startroom` flag 识别，
  无则回退到区域房间列表的第一个；已身在该房间时提示无需回城。

  参考实现用 LPC 坐标在地图上定点，Kantele 改用"区域起始房间"映射。
  运行态角色 room_id 形如 `zone:key`，取其 zone 前缀查 ZoneCache。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Teleport
  alias Kantele.World.Area
  alias Kantele.World.MapData
  alias Kantele.World.Room
  alias Kantele.World.VirtualMaze
  alias Kantele.World.ZoneCache

  def run(conn, _params) do
    character = conn.character
    room_id = character.room_id

    cond do
      # LPC cmds/usr/recall.c:6-11：!outdoors 或 outdoors 在 no_recall 名单（gaochang）。
      # Task #9 已回填 outdoors 标记，此处方可安全加门（否则全服禁 recall）。
      outdoor_recall_denied?(room_id) ->
        deny(conn, "你所在环境不能使用recall指令😂\n")

      # LPC cmds/usr/recall.c:12：area 内明确禁用（文案含 emoji，逐字保留）。
      Area.room_id?(room_id) ->
        deny(conn, "你目前不能使用recall指令😅\n")

      # LPC cmds/usr/recall.c:14：`env->query("maze")`。
      # 覆盖两条来源：① UCL `flags = ["maze"]`（高昌 12 房，来自 `set("maze", 1)`）；
      # ② VRM 虚拟迷宫房间本身（`d/death/heisenlin.c`）。
      maze_room?(room_id) ->
        deny(conn, "你目前不能使用recall指令😱\n")

      true ->
        do_recall(conn, room_id)
    end
  end

  defp deny(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp maze_room?(room_id) do
    VirtualMaze.room_id?(room_id) or Room.flag?(room_id, "maze")
  end

  # LPC cmds/usr/recall.c:6-11：
  #   string outdoors = env->query("outdoors");
  #   string *no_recall = ({"gaochang"});
  #   if (!outdoors || member_array(outdoors, no_recall) != -1) → deny
  # EX 侧 outdoors 是布尔 flag（Task #9 已回填）：无 flag 即 !outdoors；
  # zone 为 gaochang 即在 no_recall 名单内。
  # 区域房间是虚拟房间（无注册进程），Room.flag? 恒假，若不排除会误判为
  # 室外拒绝；LPC 中区域房间通常设 query("outdoors")，应走 is_area() 分支，
  # 故对 Area.room_id? 显式返回 false，让后续 Area.room_id? 分支生效。
  defp outdoor_recall_denied?(room_id) when is_binary(room_id) do
    zone_id = room_id |> String.split(":", parts: 2) |> hd()
    not Area.room_id?(room_id) and (not Room.flag?(room_id, "outdoors") or zone_id == "gaochang")
  end

  defp outdoor_recall_denied?(_), do: true

  defp do_recall(conn, room_id) do
    case recall_by_coord(room_id) do
      {:ok, dest} when dest != room_id ->
        conn
        |> Teleport.teleport(dest)
        |> assign(:prompt, false)

      {:ok, _dest} ->
        # 坐标目标等于当前房间，回退到起始房间逻辑
        do_recall_fallback(conn, room_id)

      :error ->
        do_recall_fallback(conn, room_id)
    end
  end

  # LPC cmds/usr/recall.c：根据 outdoors 区域名查表得到世界地图 (x, y) 坐标，
  # 尝试传送到 area:world:<x>:<y>。EX 中暂无 /world/area/world Area 对象，
  # 查不到则回传 :error，由 do_recall_fallback 兜底到区域起始房间。
  defp recall_by_coord(room_id) when is_binary(room_id) do
    case MapData.room_outdoors(room_id) do
      nil ->
        :error

      name ->
        case MapData.query_recall_coord(name) do
          nil ->
            :error

          {x, y} ->
            world_room_id = "area:world:#{x}:#{y}"

            case Area.room_id?(world_room_id) do
              true ->
                {:ok, world_room_id}

              false ->
                :error
            end
        end
    end
  end

  defp recall_by_coord(_), do: :error

  defp do_recall_fallback(conn, room_id) do
    case start_room_id(room_id) do
      nil ->
        conn
        |> render(CommandView, "text", %{text: "当前区域无法使用 recall 指令。\n"})
        |> prompt(CommandView, "prompt", %{})

      dest when dest == room_id ->
        conn
        |> render(CommandView, "text", %{text: "你已经在起始之地了。\n"})
        |> prompt(CommandView, "prompt", %{})

      dest ->
        conn
        |> Teleport.teleport(dest)
        |> assign(:prompt, false)
    end
  end

  # 从 room_id 取 zone_id，再从 ZoneCache 找该区域的起始房间 id
  defp start_room_id(nil), do: nil

  defp start_room_id(room_id) when is_binary(room_id) do
    zone_id = room_id |> String.split(":", parts: 2) |> hd()

    case ZoneCache.get(zone_id) do
      {:ok, zone} ->
        rooms = Map.get(zone, :rooms, [])

        case Enum.find(rooms, fn room -> "startroom" in (room.flags || []) end) do
          nil ->
            case Enum.at(rooms, 0) do
              nil -> nil
              first -> first.id
            end

          start ->
            start.id
        end

      _ ->
        nil
    end
  rescue
    _ -> nil
  end
end
