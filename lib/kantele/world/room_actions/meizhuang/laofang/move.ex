defmodule Kantele.World.RoomActions.Meizhuang.Laofang.Move do
  @moduledoc """
  `d/meizhuang/laofang.c` 的 `do_move`（`add_action("do_move", "move")` / `"ban"`）。

  LPC 原文：

      int do_move(string arg)
      {
              object me;
              object ob;

              if (arg != "man")
                      return notify_fail("你要搬什么？\\n");

              me = this_player();
              if (me->query_temp("get_xxbook"))
                      return notify_fail("你没兴趣理这个半死不活的人，现在只想快点离开这里。\\n");

              if (query("get_book"))
              {
                      write("你走上前去，却发现锁人的铁镣上面有一个细细的缺口，而且看上\n"
                            "去前不久有人曾经扭开过，你不禁有些迷惑，不知道有什么机关，\n"
                            "索性就不再理床上那人。\\n");
                      return 1;
              }

              write("你仔细看了看铁镣，发现它虽然是精钢制成，却有一个细细的缺口，\n"
                    "这种东西也能锁住人？你不禁哑然失笑，随即把那个奄奄一息的人\n"
                    "搬了下来，这是你突然发现原来床上刻着一些字，你不禁有些疑惑。\n"
                    "于是将它抄了下来，准备慢慢研究，随即想了想，用力将上面刻的\n"
                    "字抹去，然后把那个人重新放到床上，不再理会。\\n");
              me->set_temp("get_xxbook", 1);
              set("get_book", 1);

              ob = new("/clone/book/xx-book");
              ob->move(me, 1);

              return 1;
      }

  ## 移植要点

  - `me->set_temp("get_xxbook", 1)` → `PlayerMeta.put_temp/3`；LPC 的「已经抄过」
    门控因此跨房间有效。
  - `set("get_book", 1)` → `Room.put_state_by_id/3`（房间级一次性标记，供同房间重复
    `move/ban man` 走「铁镣缺口」分支）；单测无活房间进程时可用
    `conn.private[:meizhuang_laofang_get_book]` 覆盖。
  - `new("/clone/book/xx-book")` → `Helpers.give_item(conn, "clone_lib:xx_book")`
    （测试须先 `Kantele.World.Items.put/2` 灌定义）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @xx_book "clone_lib:xx_book"
  @temp_key "get_xxbook"
  @room_key "get_book"

  @ask_what "你要搬什么？\n"
  @no_interest "你没兴趣理这个半死不活的人，现在只想快点离开这里。\n"
  @get_book "你走上前去，却发现锁人的铁镣上面有一个细细的缺口，而且看上\n去前不久有人曾经扭开过，你不禁有些迷惑，不知道有什么机关，\n索性就不再理床上那人。\n"
  @first_time "你仔细看了看铁镣，发现它虽然是精钢制成，却有一个细细的缺口，\n这种东西也能锁住人？你不禁哑然失笑，随即把那个奄奄一息的人\n搬了下来，这是你突然发现原来床上刻着一些字，你不禁有些疑惑。\n于是将它抄了下来，准备慢慢研究，随即想了想，用力将上面刻的\n字抹去，然后把那个人重新放到床上，不再理会。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    cond do
      String.trim(arg) != "man" ->
        Helpers.render_to_player(conn, @ask_what)

      PlayerMeta.get_temp(current(conn).meta, @temp_key) ->
        Helpers.render_to_player(conn, @no_interest)

      get_book?(conn, room_id) ->
        Helpers.render_to_player(conn, @get_book)

      true ->
        conn
        |> Helpers.render_to_player(@first_time)
        |> mark_get_xxbook()
        |> set_get_book(room_id)
        |> Helpers.give_item(@xx_book)
    end
  end

  defp get_book?(conn, room_id) do
    case Map.get(conn.private || %{}, :meizhuang_laofang_get_book) do
      value when not is_nil(value) -> value
      _ -> Room.get_state_by_id(room_id, @room_key)
    end
  end

  defp mark_get_xxbook(conn) do
    character = current(conn)
    meta = PlayerMeta.put_temp(character.meta, @temp_key, 1)
    character = %{character | meta: meta}
    Records.save(character)
    put_character(conn, character)
  end

  defp set_get_book(conn, room_id) do
    Room.put_state_by_id(room_id, @room_key, 1)
    conn
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
