defmodule Kantele.Character.MapCommand do
  @moduledoc """
  地图册命令（对应 LPC `cmds/std/map.c` + `adm/daemons/mapd.c`）。

  支持 `here` / `rumor` / `list` / `view` / `all` / `<地点>` / `<珍闻>`。
  裸 `map` 保留 EX 原有的区域小地图扩展（LPC 无参仅提示格式）。
  """

  use Kalevala.Character.Command

  alias Kantele.Admin.Access
  alias Kantele.Character.{CommandView, Combat, PlayerMeta, Records, Stats}
  alias Kantele.Feature.Damage
  alias Kantele.Util.ChineseNumber
  alias Kantele.World.{MapData, Room}

  @hic "\e[1;36m"
  @hiy "\e[1;33m"
  @wht "\e[37m"
  @nor "\e[0m"

  @no_break_graphemes [
    "’",
    "”",
    "、",
    "。",
    "！",
    "）",
    "，",
    "：",
    "；",
    "？",
    " ",
    "!",
    "\"",
    "'",
    ")",
    ",",
    ".",
    ":",
    ";",
    "?"
  ]

  def run(conn, %{"arg" => arg}) when is_binary(arg) do
    case String.trim(arg) do
      "" -> event(conn, "zone-map/look")
      "rumor" -> map_rumor(conn)
      "list" -> map_list(conn)
      "here" -> map_here(conn)
      other -> map_view(conn, other)
    end
  end

  def run(conn, _params), do: event(conn, "zone-map/look")

  # LPC map_view/2：busy → 翻书广播 → start_busy(1) → rumor → view/map_all → mapped zone → all
  defp map_view(conn, arg) do
    character = current(conn)

    if busy?(character) do
      text(conn, "你现在正忙，没法查看地图。\n")
    else
      conn = broadcast_book(conn)
      wizard = wizard?(character)
      character = if wizard, do: character, else: start_busy(character, 1)
      conn = put_character(conn, character)

      cond do
        rumor_detail(character, arg) ->
          detail = rumor_detail(character, arg)
          text(conn, "你翻到地图册的后面，仔细阅读有关『" <> arg <> "』的记载。\n" <> @wht <> detail <> @nor)

        arg == "view" or map_all?(character) ->
          map_result = MapData.marked_map(room(conn), map_opts(conn))
          character = if wizard, do: character, else: start_busy(character, 2)
          text(put_character(conn, character), map_result)

        zone = mapped_zone(character, arg) ->
          shorts = mapped_names(character, zone)

          if is_list(shorts) do
            result =
              zone
              |> MapData.query_maps(map_opts(conn))
              |> then(fn raw -> Enum.reduce(shorts, raw, &MapData.mark_map(&2, &1)) end)
              |> MapData.to_query_colors()

            character = if wizard, do: character, else: start_busy(character, 2)

            text(
              put_character(conn, character),
              MapData.query_map_short(zone) <> "的地图信息：\n" <> result
            )
          else
            text(conn, "你的地图册中并没有有关 " <> arg <> " 的信息啊！\n")
          end

        arg == "all" ->
          lines =
            Enum.map(mapped_zones(character), fn zone ->
              MapData.query_map_short(zone) <> "(" <> @hiy <> zone <> @nor <> ")\n"
            end)

          text(conn, Enum.join(["目前你已经绘制了以下这些地区的地图：\n" | lines]))

        true ->
          text(conn, "你的地图册中并没有有关 " <> arg <> " 的信息啊！\n")
      end
    end
  end

  # LPC map_list/2
  defp map_list(conn) do
    character = current(conn)

    cond do
      not out_family?(character) ->
        text(conn, "你还没有出门历练，开始绘制地图呢。\n")

      not map_all?(character) and mapped(character) == %{} ->
        text(conn, "你还没有绘制任何一个地方的地图。\n")

      true ->
        conn = broadcast_book(conn)

        lines =
          mapped_zones(character)
          |> Enum.map(fn zone ->
            names = mapped_names(character, zone) || []

            MapData.query_map_short(zone) <>
              "(" <> @hiy <> zone <> @nor <> ")\n" <> Enum.join(names, "|") <> "\n"
          end)

        text(conn, "目前你已经绘制了以下这些地点的地图：\n" <> Enum.join(lines))
    end
  end

  # LPC map_rumor/2
  defp map_rumor(conn) do
    character = current(conn)

    case rumor_map(character) do
      rumor when is_map(rumor) and map_size(rumor) > 0 ->
        topics = Map.keys(rumor) |> Enum.map(&to_string/1) |> Enum.join("、")
        text(conn, sort_string("你目前记载了有关" <> topics <> "的传闻。\n", 60))

      _ ->
        text(conn, "你现在并没有记录任何传闻趣事。\n")
    end
  end

  # LPC map.c::main 的 here 分支：校验顺序与扣精时机严格一致
  defp map_here(conn) do
    character = current(conn)

    cond do
      not out_family?(character) ->
        text(conn, "你现在还没有从师傅那里领到地图册。\n")

      true ->
        room = room(conn)
        name = room_short(room)
        outdoors = MapData.room_outdoors(room, map_opts(conn))

        cond do
          not is_binary(outdoors) ->
            text(conn, "只有在户外才有必要绘制地图。\n")

          not is_binary(name) or virtual_room?(room) ->
            text(conn, "这里是一处神秘的地方，你无法判断它的方位。\n")

          map_all?(character) ->
            text(conn, "你已经获得了地图全集，没有必要再绘制地图了。\n")

          busy?(character) ->
            text(conn, "你现在正忙，没有时间绘制地图。\n")

          name in (mapped_names(character, outdoors) || []) ->
            text(conn, "你已经绘制过这附近的地图了，没有必要再重复了。\n")

          not MapData.been_known(outdoors) ->
            text(conn, "你觉得这里没什么好画的。\n")

          is_binary(no_map(room, conn)) ->
            text(conn, no_map(room, conn))

          vitals_jing(character) < 50 ->
            text(conn, "你的精神不佳，无法集中全神贯注的绘制地图。\n")

          true ->
            draw_map(conn, character, room, name, outdoors)
        end
    end
  end

  defp draw_map(conn, character, _room, name, outdoors) do
    # LPC 先扣精，再判定 drawing；失败也必须落盘。
    damage = 20 + random_below(30, conn)
    {:ok, character} = Damage.receive_damage(character, :jing, damage)

    skill = Stats.skill(character.meta.stats, "drawing")

    if skill < 30 do
      conn
      |> put_character(character)
      |> text("你在纸上涂抹了一会儿，连自己都看不出是什么东西。\n")
      |> persist()
    else
      broadcast(conn, name <> "抬头看了看四周，埋头仔仔细细的绘制着什么。\n", [character.pid])

      names = (mapped_names(character, outdoors) || []) ++ [name]
      character = put_env(character, [:map, outdoors], names)

      character =
        if wizard?(character),
          do: character,
          else: start_busy(character, 1 + random_below(3, conn))

      lvl =
        cond do
          skill > 200 -> div(skill - 200, 4) + 150
          skill > 100 -> div(skill - 100, 2) + 100
          true -> skill
        end

      exp = 20 + random_below(20, conn)
      pot_raw = 10 + random_below(div(lvl - 20, 2), conn)
      score = random_below(4, conn)

      stats = character.meta.stats
      stats_with_pot = Stats.improve_potential(stats, pot_raw, character)
      pot = Stats.potential(stats_with_pot) - Stats.potential(stats)

      stats = %{
        stats_with_pot
        | combat_exp: (stats_with_pot.combat_exp || 0) + exp,
          score: (stats_with_pot.score || 0) + score
      }

      character = %{character | meta: %{character.meta | stats: stats}}

      msg = "你获得了" <> ChineseNumber.to_chinese(exp) <> "点经验"

      msg =
        if pot > 0 do
          msg <> "和" <> ChineseNumber.to_chinese(pot) <> "点潜能"
        else
          msg
        end

      msg =
        if score > 0 do
          msg <> "，通过体验，你累积了" <> ChineseNumber.to_chinese(score) <> "点江湖阅历"
        else
          msg
        end

      text =
        "你精心的绘制了" <>
          name <>
          "附近的地形。\n" <>
          @hic <> msg <> "。\n" <> @nor

      conn
      |> put_character(character)
      |> text(text)
      |> persist()
      |> maybe_noop()
    end
  end

  defp maybe_noop(conn), do: conn

  # ---- 状态读取 ----

  defp current(conn), do: conn.private.update_character || conn.character

  defp text(conn, value) do
    conn
    |> render(CommandView, "text", %{text: value})
    |> prompt(CommandView, "prompt", %{})
  end

  defp env_get(character, key) do
    env = character.meta.env || %{}
    Map.get(env, key) || Map.get(env, to_string(key))
  end

  defp out_family?(character) do
    env = character.meta.env || %{}

    truthy(Map.get(env, :out_family)) or truthy(Map.get(env, "out_family")) or
      truthy(PlayerMeta.mark(character.meta, :out_family)) or
      truthy(PlayerMeta.mark(character.meta, "out_family"))
  end

  defp map_all?(character), do: truthy(env_get(character, :map_all))

  defp mapped(character) do
    case env_get(character, :map) do
      map when is_map(map) -> map
      _ -> %{}
    end
  end

  defp mapped_zones(character) do
    map = mapped(character)
    MapData.query_all_map_zone() |> Enum.filter(&Map.has_key?(map, &1))
  end

  defp mapped_names(character, zone) do
    map = mapped(character)
    value = Map.get(map, zone) || Map.get(map, to_string(zone))

    case value do
      list when is_list(list) -> list
      _ -> nil
    end
  end

  defp mapped_zone(character, arg) do
    cond do
      Map.has_key?(mapped(character), arg) ->
        arg

      true ->
        zone = MapData.zone_by_short(arg)
        if zone && Map.has_key?(mapped(character), zone), do: zone, else: nil
    end
  end

  defp rumor_map(character) do
    case env_get(character, :rumor) do
      map when is_map(map) -> map
      _ -> nil
    end
  end

  defp rumor_detail(character, topic) do
    case rumor_map(character) do
      nil ->
        nil

      rumor ->
        case Map.get(rumor, topic) || Map.get(rumor, to_string(topic)) do
          detail when is_binary(detail) -> detail
          _ -> nil
        end
    end
  end

  defp put_env(character, path, value) do
    env = character.meta.env || %{}
    meta = character.meta
    new_env = put_in(env, path, value)
    %{character | meta: %{meta | env: new_env}}
  end

  defp truthy(nil), do: false
  defp truthy(false), do: false
  defp truthy(0), do: false
  defp truthy(""), do: false
  defp truthy(_), do: true

  # ---- 房间 / 广播 / busy / 随机数 ----

  defp room(conn) do
    case Map.get(conn.private || %{}, :map_room) do
      value when is_map(value) or is_binary(value) ->
        value

      _ ->
        try do
          Room.snapshot(conn.character.room_id)
        rescue
          _ -> nil
        end
    end
  end

  defp room_short(room) when is_map(room) do
    attrs = Map.get(room, :attrs) || Map.get(room, "attrs") || %{}
    data = Map.get(room, :data) || Map.get(room, "data") || %{}

    Map.get(room, :short) || Map.get(room, "short") ||
      Map.get(attrs, "short") || Map.get(data, :name) ||
      Map.get(data, "name") || Map.get(room, :name) || Map.get(room, :id)
  end

  defp room_short(_), do: nil

  defp virtual_room?(room) when is_map(room) do
    truthy(Map.get(room, :clone)) or truthy(Map.get(room, "clone")) or
      truthy(Map.get(room, :virtual)) or truthy(Map.get(room, "virtual"))
  end

  defp virtual_room?(_), do: false

  defp no_map(room, conn) do
    MapData.no_map(room, map_opts(conn))
  end

  defp map_opts(conn) do
    private = conn.private || %{}
    opts = []

    opts =
      if Map.has_key?(private, :map_files),
        do: Keyword.put(opts, :map_to, Map.get(private, :map_files)),
        else: opts

    opts =
      if Map.has_key?(private, :map_outdoors),
        do: Keyword.put(opts, :outdoors, Map.get(private, :map_outdoors)),
        else: opts

    if Map.has_key?(private, :map_no_map),
      do: Keyword.put(opts, :no_map, Map.get(private, :map_no_map)),
      else: opts
  end

  defp broadcast(conn, value, except) do
    case Map.get(conn.private || %{}, :map_broadcast) do
      fun when is_function(fun, 1) -> fun.(value)
      fun when is_function(fun, 2) -> fun.(value, except)
      _ -> Room.tell_room(%Room{id: conn.character.room_id}, value, except)
    end

    :ok
  end

  defp broadcast_book(conn) do
    broadcast(conn, current(conn).name <> "拿出一本东西，哗啦哗啦的翻开看了起来。\n", [current(conn).pid])
    conn
  end

  defp busy?(character), do: Combat.busy?(character.meta.combat || Combat.new())

  defp start_busy(character, rounds) do
    combat = character.meta.combat || Combat.new()
    %{character | meta: %{character.meta | combat: Combat.start_busy(combat, rounds)}}
  end

  defp wizard?(character), do: Access.wizardp(character)

  defp vitals_jing(character), do: character.meta.vitals.jing || 0

  defp random_below(n, _conn) when is_integer(n) and n <= 0, do: 0

  defp random_below(n, conn) when is_integer(n) and n > 0 do
    case Map.get(conn.private || %{}, :map_rng) do
      fun when is_function(fun, 1) -> fun.(n)
      _ -> :rand.uniform(n + 1) - 1
    end
  end

  defp persist(conn) do
    Records.save(conn.private.update_character || conn.character)
    conn
  end

  # LPC sort_string/2（宽度 60，中文按 2 列）
  defp sort_string(value, width) do
    {lines, _len, current} =
      String.graphemes(value)
      |> Enum.reduce({[], 0, []}, fn grapheme, {lines, len, acc} ->
        {lines, len, acc} =
          if len >= width and grapheme != "\n" and grapheme not in @no_break_graphemes do
            {[Enum.reverse(acc) |> Enum.join() | lines], 0, []}
          else
            {lines, len, acc}
          end

        if grapheme == "\n" do
          {[Enum.reverse(acc) |> Enum.join() | lines], 0, []}
        else
          {lines, len + display_width(grapheme), [grapheme | acc]}
        end
      end)

    tail = Enum.reverse(current) |> Enum.join()
    lines = if tail == "", do: lines, else: [tail | lines]
    Enum.join(Enum.reverse(lines), "\n") <> "\n"
  end

  defp display_width(grapheme) do
    case String.to_charlist(grapheme) do
      [cp] when cp > 127 -> 2
      _ -> 1
    end
  end
end
