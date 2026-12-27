defmodule Kantele.World.ItemActions.FuzhouJiasha do
  @moduledoc """
  `d/fuzhou/obj/jiasha.c::do_move`（`add_action("do_move", "move")`）。

  LPC 原文：

      int do_move(string arg)
      {
              object book;
              object me = this_player();

              if (! id(arg))
                      return 0;

              if (this_player()->query("passwd"))
              {
                      set("book_got", 1);
                      if (! present("kuihua baodian", me) &&
                          ! query("book_got"))
                      {
                              message_vision("...滚出一本书到$N怀中。\\n", this_player());
                              book = new("/clone/book/kuihua");
                              book->move(me);
                              return 1;
                      }
                      message_vision("$N轻轻地挪动袈裟，抖起一些尘土，呛"
                                     "得$N直打喷嚏。\\n", this_player());
                      return 1;
              } else
              {
                      message_vision("$N轻轻地挪动袈裟，突然从袈裟的窟"
                                     "窿中冒出一股毒气，钻进$N的鼻子中。\\n",
                                     this_player());
                      me->die();
                      return 1;
              }
      }

  ## 与 LPC 的忠实对齐

  - LPC 在 `set("book_got", 1)` **之后**才判 `! query("book_got")`，因此
    「滚出一本书到怀中 / new("/clone/book/kuihua")」分支在原版恒不可达，
    巫师挪动袈裟只会得到「呛得直打喷嚏」。本实现照原版顺序保留该语义，
    不擅自「修好」LPC 的死分支。
  - 非巫师（`query("passwd")` 为空）挪动袈裟冒毒气后 `me->die()`，对应
    `Kantele.Feature.Damage.die/1`；ex 侧 `passwd` 存于 `meta.password`
    （见 `passwd_command.ex`）。
  - `id(arg)` 不匹配对应 LPC `return 0` → `:not_handled`。
  """
  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Feature.Damage
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @poison_vision "$N轻轻地挪动袈裟，突然从袈裟的窟窿中冒出一股毒气，钻进$N的鼻子中。\n"
  @sneeze_vision "$N轻轻地挪动袈裟，抖起一些尘土，呛得$N直打喷嚏。\n"

  @impl true
  def run(conn, %{verb: "move", trailing: arg, room_id: room_id, item: item}) do
    cond do
      not is_binary(arg) or String.trim(arg) == "" or not Item.matches?(item, arg) ->
        :not_handled

      wizard_passwd?(current(conn)) ->
        conn
        |> Helpers.broadcast_vision(room_id, @sneeze_vision)

      true ->
        conn
        |> Helpers.broadcast_vision(room_id, @poison_vision)
        |> die_player()
    end
  end

  def run(conn, _params), do: conn

  defp wizard_passwd?(character) do
    meta = character.meta || %{}
    passwd = Map.get(meta, :password) || Map.get(meta, "password")

    is_binary(passwd) and passwd != ""
  end

  defp die_player(conn) do
    character = current(conn)

    case Damage.die(character) do
      {:ok, dead} -> put_character(conn, dead)
      _ -> conn
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
