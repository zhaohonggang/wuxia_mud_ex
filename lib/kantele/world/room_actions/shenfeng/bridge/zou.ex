defmodule Kantele.World.RoomActions.Shenfeng.Bridge.Zou do
  @moduledoc """
  `d/shenfeng/bridge1.c` / `bridge2.c` 的 `do_zou`（`add_action("do_zou", "zou")`）。

  两间独木桥房间逻辑对称：`zou bridge` 要求基本轻功 `query_skill("dodge", 1) >= 100`，
  播两段 vision 后从 `bridge1` 到 `bridge2`（或反向）。LPC 原文：

      if (! arg || arg != "bridge") return notify_fail("你要走什么？\\n");
      if (me->query_skill("dodge", 1) < 100)
          return notify_fail("\\n你战战兢兢地向前迈出两步，可突然间谷风刮过，危桥一"
                             "阵狂\\n颤，吓得你赶忙收回了脚步。\\n");
      if (! (room = find_object(__DIR__"bridge2"))) room = load_object(__DIR__"bridge2");
      if (! objectp(room)) return notify_fail("你大叫道：BUG！BUG！\\n");
      message_vision("\\n只见$N轻轻跃上独木桥，飘然而去。\\n", me);
      me->move(room);
      message_vision("$N从独木桥上飘然而下，来到了山峰的对面。\\n", me);

  `find_object`/`load_object`/`objectp` 的三段判空在本引擎无对应失败路径
  （两间桥房恒在 UCL 中加载），故不产生「BUG！BUG！」分支。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @dodge_min 100
  @what "你要走什么？\n"
  @too_low "\n你战战兢兢地向前迈出两步，可突然间谷风刮过，危桥一阵狂\n颤，吓得你赶忙收回了脚步。\n"
  @leave_vision "\n只见$N轻轻跃上独木桥，飘然而去。\n"
  @arrive_vision "$N从独木桥上飘然而下，来到了山峰的对面。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    cond do
      String.trim(arg || "") != "bridge" ->
        Helpers.render_to_player(conn, @what)

      Stats.skill(Map.get(current(conn).meta, :stats) || %{}, "dodge") < @dodge_min ->
        Helpers.render_to_player(conn, @too_low)

      true ->
        dest = destination(room_id)

        conn
        |> Helpers.broadcast_vision(room_id, @leave_vision)
        |> Helpers.move_to(dest)
        |> Helpers.broadcast_vision(dest, @arrive_vision)
    end
  end

  defp destination("shenfeng:bridge1"), do: "shenfeng:bridge2"
  defp destination("shenfeng:bridge2"), do: "shenfeng:bridge1"

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
