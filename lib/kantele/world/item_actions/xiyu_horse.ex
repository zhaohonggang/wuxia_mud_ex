defmodule Kantele.World.ItemActions.XiyuHorse do
  @moduledoc """
  伊犁马 `do_ride`（`d/xiyu/obj/horse.c`）：

  ```c
  void init() { add_action("do_ride", "ride"); }
  int do_ride(string arg)
  {
      object me = this_player();
      if (!id(arg)) return notify_fail("你要骑什么？\\n");
      if (this_player()->query_temp("marks/骑")) {
          write("你已经骑在马上了。\\n");
          return 1;
      } else {
          message("vision", this_player()->name() + "翻身上马。\\n",
                  environment(me), ({me}));
          write("你战战兢兢爬上马背。还好，别人没看出来。\\n");
          this_player()->set_temp("marks/骑", 1);
          return 1;
      }
  }
  ```

  `id(arg)` 失败 → `:not_handled`。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @mark "marks/骑"
  @already "你已经骑在马上了。\n"
  @self_text "你战战兢兢爬上马背。还好，别人没看出来。\n"

  @impl true
  def run(conn, %{trailing: arg, item: item, room_id: room_id}) do
    arg = String.trim(arg || "")

    if arg == "" or not Item.matches?(item, arg) do
      :not_handled
    else
      character = Helpers.current(conn)
      temp = Map.get(character.meta, :temp) || %{}

      if truthy?(Map.get(temp, @mark)) do
        Helpers.render_to_player(conn, @already)
      else
        meta = PlayerMeta.put_temp(character.meta, @mark, 1)
        character = %{character | meta: meta}
        Records.save(character)

        conn
        |> put_character(character)
        |> Helpers.broadcast_except(room_id, "#{character.name}翻身上马。\n")
        |> Helpers.render_to_player(@self_text)
      end
    end
  end

  def run(_conn, _params), do: :not_handled

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true
end
