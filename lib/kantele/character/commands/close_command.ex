defmodule Kantele.Character.CloseCommand do
  @moduledoc """
  关门命令：`close <门|方向>` / `关 <门|方向>`

  对应 LPC cmds/std/close.c（52 行）：

      int main(object me, string arg)
      {
          if (!arg) return notify_fail("你要关闭什么？\n");
          doors = environment(me)->query_doors();
          if (mapp(doors)) {
              dirs = keys(doors);
              if (member_array(arg, dirs) != -1) dir = arg;      // 方向精确命中
              else for (...) // 遍历 name / id 数组别名匹配
              if (!dir) return notify_fail("你要关闭什么？\n");
              if (environment(me)->close_door(dir)) {
                  message_vision("$N将" + doors[dir]["name"] + "关上。\n", me);
                  return 1;
              }
          }
          return 0;
      }

  ## EX 落点

  - 参数匹配（方向精确 → name/id 别名）、门状态读写与双侧同步不在
    命令层，统一走 `Kantele.World.DoorState`（对应 LPC 房间层
    `close_door/2`；notify_fail 文案「已经是关着的了。」由其返回）。
  - 成功广播 `message_vision`：`broadcast_vision`（不排除行动者，
    行动者 echo「你将<name>关上。」，旁观者见「<行动者名>将<name>关上。」）。
  - 门数据来源：`Room.state.data[:doors]`（回填未落地，见 DoorState
    文档与 IMPLEMENTATION_GAP §63）；无门时恒「你要关闭什么？」，
    与 LPC 无门房行为一致。

  ## 测试注入

  `conn.private[:close_no_door_state]` 为真时改读 `conn.private[:close_doors]`
  夹具门表（与 §62 `:closed_room_flags` 私键惯例一致），不经真实房间进程。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.World.DoorState
  alias Kantele.World.RoomActions.Helpers

  def run(conn, %{"target" => target}) do
    if door_state_disabled?(conn) do
      run_with_fixture(conn, target)
    else
      run_real(conn, target)
    end
  end

  defp run_real(conn, target) do
    room_id = conn.character.room_id

    case DoorState.resolve(room_id, target) do
      {:ok, dir, door} -> close_resolved(conn, room_id, dir, door)
      :not_found -> render_error(conn, "你要关闭什么？\n")
    end
  end

  defp close_resolved(conn, room_id, dir, door) do
    case DoorState.close(room_id, dir) do
      {:ok, _dir, _door} ->
        conn
        |> Helpers.broadcast_vision(room_id, "$N将" <> door_name(door) <> "关上。\n")
        |> render_prompt()

      {:error, message} ->
        render_error(conn, message)
    end
  end

  # 夹具路径（仅测试）：门表取 conn.private[:close_doors]，语义同上但不落房间进程。
  defp run_with_fixture(conn, target) do
    doors = Map.get(conn.private, :close_doors, %{})

    case resolve_fixture(doors, target) do
      {:ok, _dir, door} -> close_fixture(conn, door)
      :not_found -> render_error(conn, "你要关闭什么？\n")
    end
  end

  defp close_fixture(conn, door) do
    if DoorState.closed?(door) do
      render_error(conn, door_name(door) <> "已经是关着的了。\n")
    else
      conn
      |> Helpers.broadcast_vision(
        conn.character.room_id,
        "$N将" <> door_name(door) <> "关上。\n"
      )
      |> render_prompt()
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
