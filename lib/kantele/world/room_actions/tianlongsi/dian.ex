defmodule Kantele.World.RoomActions.Tianlongsi.Dian do
  @moduledoc """
  天龙寺三无宫 `dian` 动词处理器（LPC d/tianlongsi/obj/xiang.c do_dian/1）。

  LPC 原文：
      int do_dian(string arg)
      {
          object me;
          me = this_player();
          if (!arg || arg != "xiang")
              return notify_fail("你要点燃什么东西？\n");
          else {
              if (me->query_temp("marks/ask_temp3"))
                  me->set_temp("marks/dian_temp", 1);
              return notify_fail("你点燃一柱香拿在手中。\n");
          }
          return 0;
      }

  ex 中：注册为 sanwugong 房间动作（UCL actions = { dian = "do_dian" }），
  由 RoomActionDispatcher 在全局命令之前拦截。handler 检查玩家背包是否持有香，
  若持有且 marks/ask_temp3 已置，则设置 marks/dian_temp=1，始终渲染
  “你点燃一柱香拿在手中。”文案。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2]

  @target_alias "xiang"
  @err_no_arg "你要点燃什么东西？\n"
  @text "你点燃一柱香拿在手中。\n"

  @impl true
  def run(conn, %{verb: _verb, trailing: trailing, room_id: _room_id}) do
    character = conn.character

    cond do
      not xiang_arg?(trailing) ->
        render_error(conn, @err_no_arg)

      not Helpers.carries?(character, @target_alias) ->
        render_error(conn, @err_no_arg)

      true ->
        conn
        |> maybe_set_dian_temp(character)
        |> Helpers.render_to_player(@text)
    end
  end

  defp xiang_arg?(trailing) when is_binary(trailing) do
    String.trim(trailing) == @target_alias
  end

  defp xiang_arg?(_), do: false

  defp maybe_set_dian_temp(conn, character) do
    temp = Map.get(character.meta, :temp) || %{}

    if Map.get(temp, "marks/ask_temp3") do
      temp = Map.put(temp, "marks/dian_temp", 1)
      character = %{character | meta: %{character.meta | temp: temp}}
      Kantele.Character.Records.save(character)
      put_character(conn, character)
    else
      conn
    end
  end

  defp render_error(conn, text) when is_binary(text) do
    Helpers.render_to_player(conn, text)
  end
end
