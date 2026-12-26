defmodule Kantele.World.InquiryHandlers.TianlongsiAskMe do
  @moduledoc """
  天龙寺老年僧人 ask_me 处理器（LPC d/tianlongsi/npc/laoniansengren.c ask_me/0）。

  LPC 原文：
      string ask_me()
      {
          object me = this_player();
          if (me->query_temp("marks/ask_temp2")) {
              me->set_temp("marks/ask_temp3", 1);
              return "“失窃的那天晚上我看见一个黑影往后面跑了。\n";
          } else {
              return "“你胡说八道什么？”\n";
          }
      }

  ex UCL inquiries 值改为 `{ kind = "tianlongsi_ask_me" }`（不再是 `(:ask_me():)` 闭包字面量，
  后者被 NpcAskEvent.handle_text_answer 静默忽略）。

  玩家侧：读 meta.temp["marks/ask_temp2"]；若已置，设置 marks/ask_temp3=1 并渲染黑影文案；
  否则渲染“胡说八道”文案。仅向提问者本人回话。
  """

  import Kalevala.Character.Conn, only: [prompt: 4, put_character: 2, render: 4]

  alias Kantele.Character.CommandView

  @text_shadow "“失窃的那天晚上我看见一个黑影往后面跑了。\n"
  @text_nonsense "“你胡说八道什么？”\n"

  def run(conn, _config, data) when is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id ->
        conn

      temp_set?(character, "marks/ask_temp2") ->
        conn
        |> put_ask_temp3(character)
        |> render_reply(@text_shadow)

      true ->
        render_reply(conn, @text_nonsense)
    end
  end

  def run(conn, _config, _data), do: conn

  defp temp_set?(%{meta: %{temp: temp}}, key) when is_binary(key) do
    truthy?(Map.get(temp || %{}, key))
  end

  defp temp_set?(_character, _key), do: false

  defp truthy?(value), do: not (is_nil(value) or value == false or value == 0 or value == "")

  defp put_ask_temp3(conn, character) do
    temp = Map.get(character.meta, :temp) || %{}
    temp = Map.put(temp, "marks/ask_temp3", 1)
    put_character(conn, %{character | meta: %{character.meta | temp: temp}})
  end

  defp render_reply(conn, text) when is_binary(text) do
    conn
    |> render(CommandView, "text", %{text: String.replace(text, "{nl}", "\n") <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp render_reply(conn, _text), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
