defmodule Kantele.World.ItemActions.MingjiaoBag do
  @moduledoc """
  油布包 `do_open`（`d/mingjiao/obj/bag.c::do_open`）：

  ```c
  if (! arg || ! id(arg)) return 0;
  if (query("book_count") < 1) { write("油布包里面什么也没有了。\n"); return 1; }
  message_vision(... 里面原来是一本薄薄的经书 ...);
  book = new("/d/mingjiao/obj/jing");
  book->move(me);
  add("book_count", -1);
  ```

  LPC 在物品 `init()` 里绑定 `open` / `unpack` / `dakai` 三个动词；
  `book_count` 为**每实例**计数（初始 1），放在 `instance.meta["book_count"]`。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers

  @book "mingjiao:jing"
  @count_key "book_count"
  @empty "油布包里面什么也没有了。\n"
  @vision "\n$N轻轻地把油布包来看时，里面原来是一本薄薄的经书，只因油布\n包得紧密，虽长期藏在猿腹之中，书页仍然完好无损。\n"

  @impl true
  def run(conn, %{handler: "do_open_bag", trailing: arg, item: item, instance: instance}) do
    if matches_id?(arg, item) do
      count = book_count(instance)

      if count < 1 do
        Helpers.render_to_player(conn, @empty)
      else
        conn
        |> Helpers.broadcast_vision(character_of(conn).room_id, @vision)
        |> Helpers.give_item(@book)
        |> decrement(instance, count)
      end
    else
      :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp decrement(conn, instance, count) do
    character = Helpers.current(conn)
    updated = count - 1

    inventory =
      Enum.map(character.inventory || [], fn inst ->
        if inst.id == instance.id do
          %{inst | meta: Map.put(inst.meta || %{}, @count_key, updated)}
        else
          inst
        end
      end)

    character = %{character | inventory: inventory}
    Records.save(character)
    put_character(conn, character)
  end

  defp book_count(instance) do
    meta = Map.get(instance, :meta, %{}) || %{}
    Map.get(meta, @count_key) || Map.get(meta, :book_count) || 1
  end

  defp matches_id?(arg, item) do
    arg = String.trim(arg || "")

    if arg == "" do
      false
    else
      aliases =
        List.wrap(Map.get(Map.get(item, :meta, %{}), :aliases) || []) |> Enum.map(&to_string/1)

      names = [to_string(Map.get(item, :name) || "") | aliases]
      arg in names
    end
  end

  defp character_of(conn) do
    case Map.get(conn, :private) do
      %{update_character: c} when not is_nil(c) -> c
      _ -> conn.character
    end
  end
end
