defmodule Kantele.World.RoomActions.Xiakedao.Pubu.Plump do
  @moduledoc """
  侠客岛瀑布（`d/xiakedao/pubu.c`）的 `do_plump`（`add_action("do_plump", "plump")`）。

  LPC 原文：

      int do_plump(string arg)
      {
              object ob;
              ob = this_player();

              if (arg != "down" && arg != "xuanya")
              {
                      write("你要跳什么呀? \\n");
                      return 1;
              }

              tell_object(ob,HIR "你不加思索，纵身跳下了悬崖。\\n" NOR);
              message("vision", "只见" + ob->name() + "纵身跳下了悬崖。\\n",
                      environment(ob), ({ ob }));

              if ((int)ob->query_skill("dodge", 1) < 100)
              {
                      ob->die();
                      return 1;
              }

              ob->move(__DIR__"yadi");
              return 1;
      }

  - 参数只认 `down` / `xuanya`。
  - 轻功 < 100 直接摔死（`Break.die/1`），否则落入崖底 `xiakedao:yadi`。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @self_room "xiakedao:pubu"
  @target_room "xiakedao:yadi"
  @what "你要跳什么呀? \n"
  @jump "你不加思索，纵身跳下了悬崖。\n"
  @others "只见%{name}纵身跳下了悬崖。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    case String.trim(arg || "") do
      dir when dir in ["down", "xuanya"] ->
        plump(conn)

      _ ->
        Helpers.render_to_player(conn, @what)
    end
  end

  defp plump(conn) do
    character = Helpers.current(conn)
    stats = character.meta.stats || %Stats{}
    dodge = Stats.skill(stats, "dodge")

    conn =
      conn
      |> Helpers.render_to_player(@jump)
      |> Helpers.broadcast_vision(
        @self_room,
        String.replace(@others, "%{name}", character.name),
        exclude_actor: true
      )

    if dodge < 100 do
      Break.die(conn)
    else
      Helpers.move_to(conn, @target_room)
    end
  end
end
