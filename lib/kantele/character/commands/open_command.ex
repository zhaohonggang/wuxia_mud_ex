defmodule Kantele.Character.OpenCommand do
  @moduledoc """
  开门命令：`open <门|方向>` / `开 <门|方向>`（另有 `unpack`/`dakai` 别名）

  对应 LPC cmds/std/open.c（52 行），与 close.c 完全对称：

      int main(object me, string arg)
      {
          if (!arg) return notify_fail("你要打开什么？\n");
          doors = environment(me)->query_doors();
          if (mapp(doors)) {
              dirs = keys(doors);
              if (member_array(arg, dirs) != -1) dir = arg;      // 方向精确命中
              else for (...) // 遍历 name / id 数组别名匹配
              if (!dir) return notify_fail("你要打开什么？\n");
              if (environment(me)->open_door(dir)) {
                  message_vision("$N将" + doors[dir]["name"] + "打开。\n", me);
                  return 1;
              }
          }
          return 0;
      }

  ## EX 落点

  - 先查逐物品自定义 open（LPC 房间 `init()` 里 `add_action` 的移植，
    如明教油布包，经 `Kantele.World.ItemOpen.open/3`）；未处理才走门。
  - 门的参数匹配、状态读写与双侧同步走 `Kantele.World.DoorState`
    （对应 LPC 房间层 `open_door/2`；notify_fail 文案
    「已经是开着的了。」由其返回）。
  - 成功广播 `message_vision`：`broadcast_vision`（不排除行动者）。
  - 门数据来源：`Room.state.data[:doors]`（回填未落地，见 DoorState
    文档与 IMPLEMENTATION_GAP §64）；无门时恒「你要打开什么？」。

  ## 测试注入

  `conn.private[:close_no_door_state]` 为真时改读
  `conn.private[:close_doors]` 夹具门表（与 CloseCommand 共用私键，
  不经真实房间进程）；`conn.private[:open_no_item_open]` 为真时
  跳过 ItemOpen 前置。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.World.DoorState
  alias Kantele.World.RoomActions.Helpers

  def run(conn, %{"target" => target}) do
    # 先查逐物品自定义 open（LPC `init()` 里 add_action 的移植，如明教油布包）
    case item_open(conn, target) do
      {:done, conn} ->
        conn

      :fallback ->
        run_door(conn, target)
    end
  end

  defp item_open(conn, target) do
    if Map.get(conn.private, :open_no_item_open) do
      :fallback
    else
      Kantele.World.ItemOpen.open(conn, target, conn.character)
    end
  end

  defp run_door(conn, target) do
    if door_state_disabled?(conn) do
      run_with_fixture(conn, target)
    else
      run_real(conn, target)
    end
  end

  defp run_real(conn, target) do
    room_id = conn.character.room_id

    case DoorState.resolve(room_id, target) do
      {:ok, dir, door} -> open_resolved(conn, room_id, dir, door)
      :not_found -> render_error(conn, "你要打开什么？\n")
    end
  end

  defp open_resolved(conn, room_id, dir, door) do
    case DoorState.open(room_id, dir) do
      {:ok, _dir, _door} ->
        conn
        |> Helpers.broadcast_vision(room_id, "$N将" <> door_name(door) <> "打开。\n")
        |> render_prompt()

      {:error, message} ->
        render_error(conn, message)
    end
  end

  # 夹具路径（仅测试）：门表取 conn.private[:close_doors]，语义同上但不落房间进程。
  defp run_with_fixture(conn, target) do
    doors = Map.get(conn.private, :close_doors, %{})

    case resolve_fixture(doors, target) do
      {:ok, _dir, door} -> open_fixture(conn, door)
      :not_found -> render_error(conn, "你要打开什么？\n")
    end
  end

  defp open_fixture(conn, door) do
    if DoorState.closed?(door) do
      conn
      |> Helpers.broadcast_vision(
        conn.character.room_id,
        "$N将" <> door_name(door) <> "打开。\n"
      )
      |> render_prompt()
    else
      render_error(conn, door_name(door) <> "已经是开着的了。\n")
    end
  end

  defp resolve_fixture(doors, target) when is_map(doors) do
    case Map.fetch(doors, target) do
      {:ok, door} -> {:ok, target, door}
      :error -> find_alias(doors, target)
    end
  end

  defp resolve_fixture(_doors, _target), do: :not_found

  defp find_alias(doors, target) do
    Enum.find_value(doors, :not_found, fn {dir, door} ->
      if DoorState.matches?(door, target), do: {:ok, dir, door}, else: nil
    end)
  end

  defp door_state_disabled?(conn), do: Map.get(conn.private, :close_no_door_state) == true

  defp door_name(door) when is_map(door) do
    case Map.get(door, :name) do
      name when is_binary(name) -> name
      _ -> ""
    end
  end

  defp door_name(_door), do: ""

  defp render_error(conn, message) do
    conn
    |> render(CommandView, "text", %{text: message})
    |> prompt(CommandView, "prompt", %{})
  end

  defp render_prompt(conn), do: prompt(conn, CommandView, "prompt", %{})
end
