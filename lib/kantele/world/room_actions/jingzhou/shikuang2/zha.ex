defmodule Kantele.World.RoomActions.Jingzhou.ShiKuang2.Zha do
  @moduledoc """
  荆州石矿二（`d/jingzhou/shikuang2.c`）的 `do_zha`（`add_action("zha","do_zha")`）。

  `zha 山`：插雷管炸山，置 `temp["zha/山"] = 1`，随后山体炸开（call_out bao）。
  炸山后 southdown/northeast/northup 出口被 `jingzhou_shikuang2_veto/4` 拦阻，
  提示「你的雷管还插在那里，想留下来害人吗？」。

  其它参数 → `:not_handled` 放行全局 zha。

  LPC 原文（简化）：

      if (arg == "山") {
          if (!present("lei guan", me)) return notify_fail("你需要雷管才能炸山。\\n");
          message_vision("$N笨手笨脚地找了个缝隙把雷管插进去，手忙脚乱地点燃了就溜！\\n", me);
          me->set_temp("zha/山", 1);
          call_out("bao", 5);
          return 1;
      }
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]
  alias Kantele.World.RoomActions.Helpers

  @target_arg "山"
  @already_msg "这里已经插了雷管，再炸也没用了。\n"
  @zha_msg "$N笨手笨脚地找了个缝隙把雷管插进去，手忙脚乱地点燃了就溜！\n"
  @self_msg "你笨手笨脚地找了个缝隙把雷管插进去，手忙脚乱地点燃了就溜！\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    arg = String.trim(arg || "")

    cond do
      arg != @target_arg ->
        :not_handled

      zha_already?(conn) ->
        Helpers.render_to_player(conn, @already_msg)

      true ->
        conn =
          conn
          |> Helpers.render_to_player(@self_msg)
          |> Helpers.broadcast_vision(conn, room_id, @zha_msg, exclude_actor: true)

        set_zha_flag(conn)

        conn
    end
  end

  def run(conn, _params), do: conn

  defp zha_already?(conn) do
    char = Helpers.current(conn)
    temp = Map.get(Map.get(char, :meta, %{}), :temp, %{})
    (Map.get(temp, "zha/山") in [nil, false]) |> Kernel.not()
  end

  defp set_zha_flag(conn) do
    char = Helpers.current(conn)
    temp = Map.put(Map.get(char.meta, :temp, %{}), "zha/山", 1)
    char = %{char | meta: %{char.meta | temp: temp}}
    put_character(conn, char)
  end
end
