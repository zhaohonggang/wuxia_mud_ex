defmodule Kantele.World.InquiryHandlers.HerbSeller do
  @moduledoc """
  全真小贩药材问询（`kind = "herb_seller"`），对应
  `d/quanzhen/npc/seller.c:48-64` 的 `ask_me()`。

  LPC 三分支：

  1. `query("count") < 1` → “实在对不住，现在我手里也没货了。”；
  2. `me->query_temp("tmark/药")` → “我走南闯北，没见过你这么罗嗦的人。”；
  3. 否则 `set_temp("tmark/药", 1)` → “我到极北森林中采药，还真遇到了一些好药材，要买得先交钱。”。

  ex 用玩家 `meta.marks["tmark/药"]` 持久化临时标记；`data.remaining`
  对应 NPC 的 `count`，缺省读 `initial_count`（LPC 初始 3）。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4, put_character: 2]

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records

  @mark "tmark/药"

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id ->
        conn

      count(data, config) < 1 ->
        reply(conn, text(config, "exhausted", "实在对不住，现在我手里也没货了。"))

      marked?(character) ->
        reply(conn, text(config, "repeat", "我走南闯北，没见过你这么罗嗦的人。"))

      true ->
        meta = PlayerMeta.put_mark(character.meta, @mark, 1)
        character = %{character | meta: meta}
        Records.save(character)

        conn
        |> put_character(character)
        |> reply(text(config, "ask", "我到极北森林中采药，还真遇到了一些好药材，要买得先交钱。"))
    end
  end

  def run(conn, _config, _data), do: conn

  defp current(%{character: character}), do: character

  defp count(data, config) do
    case Map.get(data, :remaining) do
      n when is_integer(n) -> n
      _ -> Map.get(config, "initial_count", 3)
    end
  end

  defp marked?(%{meta: meta}) do
    Map.get(meta.marks || %{}, @mark)
  end

  defp text(config, key, default) do
    case Map.get(config, key) do
      value when is_binary(value) and byte_size(value) > 0 -> value
      _ -> default
    end
  end

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end
end
