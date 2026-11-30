defmodule Kantele.World.InquiryHandlers.GaibangQingzhu do
  @moduledoc """
  丐帮简长老「青竹令」问询（`kind = "gaibang_qingzhu"`）。

  移植 `kungfu/class/gaibang/jian.c:100-140` 的 `ask_me()`，逐条门序：

  1. `me->query("family/family_name") != query("family/family_name")` → 素无来往；
  2. `combat_exp < 10000` → 「嘿嘿，你就这点本事也好意思来要青竹令？」；
  3. `family/beggarlvl >= 9` → 「你已经是本帮长老了，又何去跟后辈们计较。」；
  4. `gongxian < gx`（`gx = lvl <= 0 ? 100 : lvl * 100 + 200`）→ 效力不够；
  5. `present("qingzhu ling", me)` → 身上已有；
  6. `time() - temp/have_ling < 100` → 刚给过，稍等；
  7. 成功：发青竹令 + `set_temp("have_ling", time())` + 返回挑战说明。

  UCL 配置：

      { key = "青竹令" value = {
        kind = "gaibang_qingzhu"
        item = "gaibang:qingzhu_ling"
        match = "qingzhu ling"
        family = "丐帮"
        min_exp = 10000
        cooldown_seconds = 100
        ...
      } }
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4, put_character: 2]

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.NpcActions.Helpers
  alias Kantele.World.Item, as: WorldItem
  alias Kantele.World.Items

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id -> conn
      not is_binary(Map.get(config, "item")) -> conn
      true -> ask(conn, character, config)
    end
  end

  def run(conn, _config, _data), do: conn

  defp ask(conn, character, config) do
    required_family = Map.get(config, "family")
    lvl = beggarlvl(character)
    gx = if lvl <= 0, do: 100, else: lvl * 100 + 200
    cooldown = int(config, "cooldown_seconds", 100)

    cond do
      is_binary(required_family) and family_name(character) != required_family ->
        reply(conn, text(config, "family_deny", "阁下与本帮素无来往，不知此话从何谈起？"))

      exp(character) < int(config, "min_exp", 10_000) ->
        reply(conn, text(config, "min_exp_deny", "嘿嘿，你就这点本事也好意思来要青竹令？"))

      lvl >= 9 ->
        reply(conn, text(config, "max_beggarlvl_deny", "你已经是本帮长老了，又何去跟后辈们计较。"))

      gongxian(character) < gx ->
        reply(conn, text(config, "gongxian_deny", "你为本帮效力不够，暂时不能给你升袋。"))

      Helpers.carries?(character, Map.get(config, "match") || "qingzhu ling") ->
        reply(conn, text(config, "already", "你身上不是已经有青竹令了吗？"))

      cooldown?(character, cooldown) ->
        reply(conn, text(config, "cooldown_deny", "我不是刚刚才给了你一面吗？稍微等会吧。"))

      true ->
        grant(conn, character, config)
    end
  end

  defp grant(conn, character, config) do
    item_id = Map.get(config, "item")

    case Items.get(item_id) do
      {:ok, _item} ->
        meta = PlayerMeta.put_temp(character.meta, "have_ling", System.system_time(:second))
        character = %{character | meta: meta}
        Records.save(character)

        conn
        |> put_character(character)
        |> Helpers.give_item(item_id)
        |> reply(text(config, "success", "凭这面青竹令，你可自由向你的同门大师兄挑战。"))

      _ ->
        conn
    end
  end

  # === 门控读取 ===

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defp family_name(character) do
    case Map.get(character.meta, :family) do
      family when is_map(family) -> Map.get(family, :name) || Map.get(family, "name")
      name when is_binary(name) -> name
      _ -> nil
    end
  end

  defp beggarlvl(character) do
    case Map.get(character.meta, :family) do
      family when is_map(family) ->
        case Map.get(family, :beggarlvl) || Map.get(family, "beggarlvl") do
          lvl when is_integer(lvl) -> lvl
          _ -> 0
        end

      _ ->
        0
    end
  end

  defp exp(character), do: Map.get(character.meta.stats || %{}, :combat_exp) || 0
  defp gongxian(character), do: Map.get(character.meta.stats || %{}, :gongxian) || 0

  defp cooldown?(character, seconds) do
    case PlayerMeta.get_temp(character.meta, "have_ling") do
      last when is_integer(last) -> System.system_time(:second) - last < seconds
      _ -> false
    end
  end

  defp int(config, key, default) do
    case Map.get(config, key) do
      n when is_integer(n) -> n
      _ -> default
    end
  end

  defp text(config, key, default) do
    case Map.get(config, key) do
      t when is_binary(t) and byte_size(t) > 0 -> t
      _ -> default
    end
  end

  defp reply(conn, text) when is_binary(text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp reply(conn, _text), do: conn

  # 保留别名以便未来按 id 匹配（与 WorldItem 的 matches? 同源）。
  @doc false
  def matches?(item, name), do: WorldItem.matches?(item, name)
end
