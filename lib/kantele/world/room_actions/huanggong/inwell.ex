defmodule Kantele.World.RoomActions.Huanggong.Inwell do
  @moduledoc """
  d/huanggong/inwell.c: do_climb / do_jump —— 井底状态机。

  LPC 原文：

      int do_climb(string arg)
      {
          if (!arg && (arg != "wall")&& (arg != "string"))
              return notify_fail("你要爬什么？\n");
          if( arg=="wall" ) {
              message_vision(
              "\n$N接连试了好几次，可是井壁太滑，怎么也上不去。\n", me);
          }
          if( arg=="string" ) {
              if(me->query_temp("hasjump")) {
              me->delete_temp("hasjump");
              message_vision(
              "$N顺着长绳往上爬，终于爬出了深井，重见天日。\n", me);
              message_vision(
              "$N仰天长笑道：这世上就没有我做不成的事啊，哈哈哈。。。\n", me);
              me->move("/d/huanggong/houyuan");
              }
              else return notify_fail("\n你够不着。\n");
          }
          return 1;
      }

      int do_jump(string arg)
      {
          if (!arg && (arg != "mutong") && (arg != "string"))
              return notify_fail("你要往那儿跳？\n");
          message_vision(
          "\n$N深吸一口气，向上猛的一跳，一下抓住了木桶。\n", me);
          message_vision(
          "只听骨碌碌一阵乱响，木桶一下拉到了头。$N高兴极了。\n", me);
              me->set_temp("hasjump",1);
          return 1;
      }

  ex 落点：`meta.temp["hasjump"]` 记录是否已抓桶；
  `Helpers.move_to/2`（Teleport.teleport/2）瞬移到 `huanggong:houyuan`。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.Helpers

  @to_room "huanggong:houyuan"

  @climb_empty "你要爬什么？\n"
  @climb_wall "\n$N接连试了好几次，可是井壁太滑，怎么也上不去。\n"
  @climb_string_up "$N顺着长绳往上爬，终于爬出了深井，重见天日。\n"
  @climb_string_laugh "$N仰天长笑道：这世上就没有我做不成的事啊，哈哈哈。。。\n"
  @climb_string_no_reach "\n你够不着。\n"
  @jump_empty "你要往那儿跳？\n"
  @jump_grab1 "\n$N深吸一口气，向上猛的一跳，一下抓住了木桶。\n"
  @jump_grab2 "只听骨碌碌一阵乱响，木桶一下拉到了头。$N高兴极了。\n"

  @impl true
  def run(conn, %{verb: verb, trailing: trailing, room_id: room_id}) do
    cond do
      verb in ["do_climb", "do_jump"] ->
        handle(conn, verb, trailing, room_id)

      true ->
        conn
    end
  end

  defp handle(conn, "do_climb", trailing, room_id) do
    arg = trailing

    cond do
      arg == "" ->
        Helpers.render_to_player(conn, @climb_empty)

      arg == "wall" ->
        Helpers.broadcast_vision(conn, room_id, @climb_wall)

      arg == "string" ->
        cond do
          has_jump?(conn) ->
            conn
            |> delete_jump_temp()
            |> Helpers.broadcast_vision(room_id, @climb_string_up)
            |> Helpers.broadcast_vision(room_id, @climb_string_laugh)
            |> Helpers.move_to(@to_room)

          true ->
            Helpers.render_to_player(conn, @climb_string_no_reach)
        end

      true ->
        # LPC：arg 非 wall/string 且非空时，两个 if 均不匹配，静默返回 1
        conn
    end
  end

  defp handle(conn, "do_jump", trailing, room_id) do
    arg = trailing

    cond do
      arg == "" ->
        Helpers.render_to_player(conn, @jump_empty)

      true ->
        # LPC：任何非空 arg（mutong/string/其他）均抓桶并置 hasjump
        conn
        |> Helpers.broadcast_vision(room_id, @jump_grab1)
        |> Helpers.broadcast_vision(room_id, @jump_grab2)
        |> set_jump_temp()
    end
  end

  # ---- temp 标记：hasjump ----

  defp has_jump?(conn) do
    Map.get(conn.character.meta.temp || %{}, "hasjump") == 1
  end

  defp set_jump_temp(conn) do
    put_temp(conn, "hasjump", 1)
  end

  defp delete_jump_temp(conn) do
    delete_temp(conn, "hasjump")
  end

  defp put_temp(conn, key, value) do
    character = %{
      conn.character
      | meta: PlayerMeta.put_temp(conn.character.meta, key, value)
    }

    %{conn | private: %{conn.private | update_character: character}}
  end

  defp delete_temp(conn, key) do
    character = %{
      conn.character
      | meta: PlayerMeta.delete_temp(conn.character.meta, key)
    }

    %{conn | private: %{conn.private | update_character: character}}
  end
end
