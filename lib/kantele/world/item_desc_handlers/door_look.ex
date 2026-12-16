defmodule Kantele.World.ItemDescHandlers.DoorLook do
  @moduledoc """
  `look <dir>` 看门（LPC `look_door/1`，§63/§64 二期）。

  对应 LPC inherit/room.c：

      string look_door(string dir)
      {
          if (!mapp(doors) || undefinedp(doors[dir]))
              return "你要看什么？\\n";
          if (doors[dir]["status"] & DOOR_CLOSED)
              return "这个" + doors[dir]["name"] + "是关着的。\\n";
          else
              return "这个" + doors[dir]["name"] + "是开着的。\\n";
      }

  注册面：loader 在装载时为每个有门的房间合成
  `item_desc[dir] = %{"kind" => "door", "dir" => dir}`（LPC
  `set_door` 的 `set("item_desc/" + dir, (: look_door, dir :))` 的 EX 等价），
  本 handler 按全局 kind `"door"` 分发（见 `ItemDescHandlers.lookup/2`
  的全局回落）。

  ## 读路（死锁规避）

  本 handler 在**房间进程内**执行（`Room.LookEvent` 在房进程里
  call 本模块），**绝不能**经 `DoorState.doors/1` 的 snapshot 读路
  （`:sys.get_state(self)` 自调死锁）——直接读
  `context.data.doors`（`context.data` 就是 `Kantele.World.Room`
  结构体，loader 已播种运行态门表）。

  ## 文案

  门名用展示名 `name`（带色码，与 LPC `doors[dir]["name"]` 逐字一致）；
  无门/无 `dir` 配置时回 LPC 的「你要看什么？」。(LPC 原文 `\\n` 在
  EX 侧是真换行。)
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  def run(context, requester, params) do
    dir = params |> Map.get(:config, %{}) |> Map.get("dir")
    text = look_door_text(context, dir)
    render(context, requester.pid, CommandView, "text", %{text: text})
  end

  # 纯判定（无 IO），供测试与房内读路共用。
  def look_door_text(context, dir) when is_binary(dir) do
    doors = context.data |> Map.get(:doors, %{})

    case Map.fetch(doors, dir) do
      {:ok, door} ->
        if Kantele.World.DoorState.closed?(door) do
          "这个" <> door_display_name(door) <> "是关着的。\n"
        else
          "这个" <> door_display_name(door) <> "是开着的。\n"
        end

      :error ->
        "你要看什么？\n"
    end
  rescue
    _ -> "你要看什么？\n"
  end

  def look_door_text(_context, _dir), do: "你要看什么？\n"

  defp door_display_name(door) when is_map(door) do
    case Map.get(door, :name) do
      name when is_binary(name) and name != "" -> name
      _ -> Map.get(door, :plain_name) || ""
    end
  end

  defp door_display_name(_door), do: ""
end
