defmodule Kantele.World.InquiryHandlers.GuiyunAskMe do
  @moduledoc """
  归云庄少庄主陆冠英 `ask_me()`（`d/guiyun/npc/xiaolu.c:82-86`）：

  ```c
  string ask_me()
  {
      object me = this_player();
      me->set_temp("guiyun/decide",1);
      return "归云庄就是在下居处，如果"+RANK_D->query_respect(me)+"有意(decide)，我可修书一封代为引荐。\n";
  }
  ```

  问「归云庄」时给提问者落 `guiyun/decide = 1` 临时标记，供
  `Kantele.World.NpcActions.Decide` 的 `decide` 动词消费发 `guiyun:xin`。
  UCL 端用 `inquiries = [{ key = "归云庄" value = { kind = "guiyun_ask_me" } }]`。
  """

  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.World.NpcActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  def run(conn, _config, data) when is_map(data) do
    character = current(conn)

    if Map.get(data, :asker_id) == character.id do
      conn = Helpers.put_temp(conn, "guiyun/decide", 1)
      character_after = current(conn)
      text = "归云庄就是在下居处，如果#{Helpers.respect(character)}有意(decide)，我可修书一封代为引荐。\n"

      Records.save(character_after)

      put_character(conn, character_after)
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
