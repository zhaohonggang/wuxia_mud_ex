defmodule Kantele.World.RoomActions.Tianlongsi.Pushin do
  @moduledoc """
  天龙寺兜率大士院 `pushin` 动词处理器（LPC d/tianlongsi/obj/xianglu.c do_pushin/1）。

  LPC 原文：
      int do_pushin(string arg)
      {
          object me, ob;
          me = this_player();
          if (!arg && arg != "xiang") return notify_fail("你要插什么东西？\n");
          if (me->query_temp("marks/dian_temp") && random(2) == 1) {
              ob = new("/d/tianlongsi/obj/box");
              ob->move(me);
              tell_object(me, "\n你忽然觉得香在插下时被什么挡住了！\n你扒开香灰，发现了一个盒子。\n");
              return 1;
          } else
              return notify_fail("你把一柱香插进香炉，拜了两拜。\n");
          return 0;
      }

  ex 中：注册为 doushuai 房间动作（UCL actions = { pushin = "do_pushin" }），
  由 RoomActionDispatcher 在全局命令之前拦截。handler 检查玩家背包是否持有香，
  若 marks/dian_temp 已置且 random(2)==1，给玩家发放锦盒并渲染发现盒子文案；
  否则渲染“拜了两拜”文案。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  @target_alias "xiang"
  @box_id "tianlongsi:items.box"
  @err_no_arg "你要插什么东西？\n"
  @text_normal "你把一柱香插进香炉，拜了两拜。\n"
  @text_found "\n你忽然觉得香在插下时被什么挡住了！\n你扒开香灰，发现了一个盒子。\n"

  @impl true
  def run(conn, %{verb: _verb, trailing: trailing, room_id: room_id}) do
    character = conn.character

    cond do
      not xiang_arg?(trailing) ->
        render_error(conn, @err_no_arg)

      not Helpers.carries?(character, @target_alias) ->
        render_error(conn, @err_no_arg)

      true ->
        maybe_give_box(conn, character, room_id)
    end
  end

  defp xiang_arg?(trailing) when is_binary(trailing) do
    String.trim(trailing) == @target_alias
  end

  defp xiang_arg?(_), do: false

  defp maybe_give_box(conn, character, _room_id) do
    temp = Map.get(character.meta, :temp) || %{}
    dian_temp = Map.get(temp, "marks/dian_temp")

    cond do
      truthy?(dian_temp) and :rand.uniform(2) == 1 ->
        conn
        |> Helpers.give_item(@box_id)
        |> Helpers.render_to_player(@text_found)

      true ->
        Helpers.render_to_player(conn, @text_normal)
    end
  end

  defp truthy?(value), do: not (is_nil(value) or value == false or value == 0 or value == "")

  defp render_error(conn, text) when is_binary(text) do
    Helpers.render_to_player(conn, text)
  end
end
