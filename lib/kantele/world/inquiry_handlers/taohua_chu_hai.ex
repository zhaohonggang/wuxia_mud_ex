defmodule Kantele.World.InquiryHandlers.TaohuaChuHai do
  @moduledoc """
  桃花岛老船夫 `d/taohua/npc/chuanfu.c::chu_hai`（问「出海」）：

  ```c
  int chu_hai() {
      object ob = this_player();
      if (ob->query("family/family_name") == "桃花岛") {
              message_vision("老船夫一招手，叫来几个年轻船夫。\\n", ob);
              message_vision("年轻船夫和$N上了船，一声「起锚」船就开走了，但老船夫却没上船......\\n", ob);
              ob->move("/d/taohua/dahai");
              tell_object(ob, BLU "你在海上航行了很久很久.......\\n" NOR);
              call_out("goto_taohua",5,ob);
              ob->start_busy(5);
              return 1;
      } else
              message_vision("老船夫上上下下打量了$N一下：什么！"
                             "出海？你不要命了？！\\n老船夫又想了"
                             "一下：不过... 如果给我一两金子，或"
                             "许可以考虑。\\n" ,ob);
      ob->set_temp("出海", 1);
      return 1;
  }
  ```

  桃花岛弟子直接登船；其余玩家被索要一两金子并置 `出海 = 1` temp，
  随后给老船夫金子走 `Kantele.World.TaohuaChuanfu.handle/5`。
  5 秒后 `TaohuaChuanfu.goto_taohua/1` 落 `taohua:haitan`。

  UCL 配置：`characters.chuanfu.inquiries` 中 `"出海"` 绑定
  `{ kind = "taohua_chu_hai" }`。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.MoveStone
  alias Kantele.World.TaohuaChuanfu

  @family "桃花岛"
  @temp_key "出海"
  @sea_room "taohua:dahai"
  @board_a "老船夫一招手，叫来几个年轻船夫。\n"
  @board_b "年轻船夫和$N上了船，一声「起锚」船就开走了，但老船夫却没上船......\n"
  @sailing "你在海上航行了很久很久.......\n"
  @refuse "老船夫上上下下打量了$N一下：什么！出海？你不要命了？！\n老船夫又想了一下：不过... 如果给我一两金子，或许可以考虑。\n"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) != character.id do
      conn
    else
      room_id = Map.get(data, :npc_room_id) || character.room_id

      if MoveStone.family_name(character) == @family do
        conn
        |> Helpers.broadcast_vision(room_id, @board_a)
        |> Helpers.broadcast_vision(room_id, @board_b)
        |> Helpers.move_to(@sea_room)
        |> Helpers.render_to_player(@sailing)
        |> busy()
        |> then(fn c ->
          TaohuaChuanfu.goto_taohua(current(c).pid)
          c
        end)
      else
        conn
        |> Helpers.broadcast_vision(room_id, @refuse)
        |> then(fn c ->
          mark_sail(c, current(c))
        end)
      end
    end
  end

  def run(conn, _config, _data), do: conn

  defp busy(conn) do
    character = current(conn)
    combat = character.meta.combat || %Combat{}
    combat = Combat.start_busy(combat, 5)
    character = %{character | meta: %{character.meta | combat: combat}}
    Records.save(character)
    put_character(conn, character)
  end

  defp mark_sail(conn, character) do
    meta = PlayerMeta.put_temp(character.meta, @temp_key, 1)
    character = %{character | meta: meta}
    Records.save(character)
    put_character(conn, character)
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
