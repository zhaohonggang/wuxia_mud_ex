defmodule Kantele.World.InquiryHandlers.XiangyangAskRong do
  @moduledoc """
  郭靖 `ask_rong()`（`d/xiangyang/npc/guo.c`）：

  ```c
  if (ob->query_int()>=30)
      command('say ' + ob->query('name') + '，你帮我带个口信去桃花岛吧！\\\\\n');
  else
      command('say ' + ob->query('name') + '，你打听这干嘛？\\\\\n');
  ```

  问「容」（黄蓉）时：
  - `query_int >= 30` → 置 `xiangyang/guo_letter = 1` 临时标记，回「帮我带个口信去桃花岛吧！」
  - 否则 → 「你打听这干嘛？」

  UCL 端用 `characters.guo.inquiries` 中 `"容"` 绑定 `{ kind = "ask_rong" }`。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4]

  alias Kalevala.Character.CommandView
  alias Kalevala.Character.Records
  alias Kalevala.Character.Stats
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers

  @text_letter "郭靖说道：过儿确实有出息。蓉儿在桃花岛，你若愿意，可帮我带封口信去。\n"
  @text_deny "郭靖摆摆手：你打听这干嘛？\n"

  def run(conn, _config, %{asker_id: asker_id}) do
    character = current(conn)

    cond do
      asker_id != character.id ->
        conn

      effective_int(character) >= 30 ->
        conn
        |> NpcHelpers.put_temp("xiangyang/guo_letter", 1)
        |> then(fn c ->
          Records.save(current(c))
          c
        end)
        |> render(CommandView, "text", %{text: @text_letter})
        |> prompt(CommandView, "prompt", %{})

      true ->
        NpcHelpers.render(conn, @text_deny)
    end
  end

  def run(conn, _config, _data), do: conn

  defp effective_int(%{meta: %{stats: stats}}) when not is_nil(stats),
    do: Stats.query_int(stats)

  defp effective_int(_), do: 0

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
