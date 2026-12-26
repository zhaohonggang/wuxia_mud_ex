defmodule Kantele.World.ItemDescHandlers.TianlongsiZhuoziLook do
  @moduledoc """
  天龙寺塔顶供桌(zhuozi) look 处理器（LPC d/tianlongsi/tading.c look/0）。

  LPC 原文：
      string look()
      {
          object me = this_player();
          me->set_temp("marks/ask_temp0", 1);
          return "那是原来供奉舍利子的地方，如今空空如也，看来江湖中传言不虚。\n";
      }

  ex 中：始终渲染文本，并把 `marks/ask_temp0` 写入玩家 meta.temp（等效 set_temp）。
  无 gate_temp 前置（LPC look 无条件显示），故不复用 PlayerTempBranch。
  """

  import Kalevala.World.Room.Context

  alias Kantele.Character.CommandView

  @text "那是原来供奉舍利子的地方，如今空空如也，看来江湖中传言不虚。\n"

  def run(context, requester, _config) do
    context
    |> maybe_set_temp(requester, "marks/ask_temp0")
    |> render_text(requester, @text)
  end

  defp render_text(context, requester, text) do
    render(context, requester.pid, CommandView, "text", %{text: ensure_newline(text)})
  end

  defp maybe_set_temp(context, requester, key) when is_binary(key) and key != "" do
    event(context, requester.pid, self(), "character/effects", %{
      effects: [{:set_temp, key, 1}]
    })
  end

  defp maybe_set_temp(context, _requester, _key), do: context

  defp ensure_newline(text) when is_binary(text), do: String.trim_trailing(text) <> "\n"
  defp ensure_newline(_text), do: @text
end
