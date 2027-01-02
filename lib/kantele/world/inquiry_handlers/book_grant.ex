defmodule Kantele.World.InquiryHandlers.BookGrant do
  @moduledoc """
  门派秘籍发放问询处理器（`kind = "shenlong_secret_book"`）。

  对应 LPC `kungfu/class/shenlong/lu.c:101-119` 陆高轩 `ask_me()`：

  1. 门派门控：非神龙教 → `family_deny`
  2. 库存门：`book_count` 剩余 <= 0 → `exhausted`
  3. 发放：从 `items` 列表随机抽一本（shoufa 或 bufa）放入背包
  4. 广播 `vision`（房间广播）
  5. 回 `success` 文案（`{item_name}` 替换为实书名）
  6. 回执 `npc/inquiry_consume` 扣减 `book_count`

  UCL 配置（`inquiries` 的 map 值）：

      value = {
        kind = "shenlong_secret_book"
        family = "神龙教"
        items = ["clone_lib:shoufa", "clone_lib:bufa"]   # 随机抽一本
        count = "book_count"                             # 库存键
        success = "好吧，这本「{item_name}」你拿回去好好钻研。"
        exhausted = "你来晚了，本教的秘籍不在此处。"
        family_deny = "与本教素无来往，不知此话从何谈起？"
        vision_name = "陆高轩"
        vision = "{npc}从怀中摸出一本秘籍，交给{name}。"
      }

  谷虚道长「道德经」复用 `kind = "give_item"`（已有处理器），无需此模块。

  新 kind 仅需在 `Kantele.World.InquiryHandlers` 的 `@handlers` 注册，
  无需改动 `NpcAskEvent`。
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4]

  alias Kantele.Character.CommandView
  alias Kantele.World.Items
  alias Kantele.World.NpcActions.Helpers

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      item_configured?(config) and Map.get(data, :asker_id) == character.id ->
        run_for(conn, character, config, data)

      true ->
        conn
    end
  end

  def run(conn, _config, _data), do: conn

  defp run_for(conn, character, config, data) do
    cond do
      family_denied?(character, config) ->
        reply(conn, family_deny_text(config))

      exhausted?(data, config) ->
        reply(conn, exhausted_text(config))

      true ->
        grant(conn, character, config, data)
    end
  end

  defp grant(conn, character, config, data) do
    item_id = pick_item(config)

    case Items.get(item_id) do
      {:ok, item} ->
        conn = Helpers.give_item(conn, item_id)
        conn = broadcast_vision(conn, data, config, item)
        conn = reply_success(conn, character, config, item)
        consume(conn, data, config)
        conn

      _ ->
        conn
    end
  end

  defp item_configured?(config) do
    is_list(Map.get(config, "items")) and Map.get(config, "items") != []
  end

  defp pick_item(config) do
    Enum.random(Map.get(config, "items"))
  end

  # === 门控 ===

  defp family_denied?(character, config) do
    case Map.get(config, "family") do
      family when is_binary(family) and family != "" ->
        Helpers.family_name(character) != family

      _ ->
        false
    end
  end

  defp exhausted?(%{remaining: remaining}, %{"count" => count_key})
       when is_integer(remaining) and is_binary(count_key) do
    remaining <= 0
  end

  defp exhausted?(_data, _config), do: false

  # === 广播与文案 ===

  defp broadcast_vision(conn, %{npc_room_id: room_id}, config, _item)
       when is_binary(room_id) do
    case Map.get(config, "vision") do
      template when is_binary(template) and byte_size(template) > 0 ->
        rendered =
          template
          |> String.replace("{npc}", vision_name(config))
          |> String.replace("{name}", "{name}")

        Helpers.broadcast(conn, room_id, rendered <> "\n")

      _ ->
        conn
    end
  end

  defp broadcast_vision(conn, _data, _config, _item), do: conn

  defp reply_success(conn, character, config, item) do
    text =
      Map.get(config, "success") ||
        "拿去吧。"
        |> String.replace("{item_name}", item.name || "")
        |> render_respect(character)

    reply(conn, text)
  end

  defp render_respect(text, character) do
    String.replace(text, "{respect}", Helpers.respect(character))
  end

  defp consume(conn, %{npc_pid: pid}, %{"count" => count_key})
       when is_pid(pid) and is_binary(count_key) do
    send(pid, %Kalevala.Event{
      from_pid: self(),
      topic: "npc/inquiry_consume",
      data: %{count_key: count_key}
    })

    conn
  end

  defp consume(conn, _data, _config), do: conn

  # === 小工具 ===

  defp vision_name(config),
    do: Map.get(config, "vision_name") || "对方"

  defp family_deny_text(config),
    do: Map.get(config, "family_deny") || "与本教素无来往，不知此话从何谈起？"

  defp exhausted_text(config),
    do: Map.get(config, "exhausted") || "你来晚了，这里的秘籍已经发完了。"

  defp reply(conn, text) when is_binary(text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, _text), do: conn

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
