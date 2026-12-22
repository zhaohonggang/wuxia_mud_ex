defmodule Kantele.NPC.Xuxiake do
  @moduledoc """
  A-5-i 徐霞客 `ask_map()`（`kungfu/class/misc/xuxiake.c:26-99`）。

  LPC 门序：

  1. 无 `out_family` → 身上带地图册了么；
  2. `map_all` → 全集已收录；
  3. `map` 非 mapping → 全是白纸；
  4. 未绘制区域 < 3 且总记录 < 750 → 收录地点满但记载不祥；
  5. 未绘制区域 < 3 且总记录 ≥ 750 → 补全全集 + rumor + 潜能/阅历奖励；
  6. 否则点名最多三个未绘制区域（`MAP_D->query_map_short/1`）。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.World.MapData
  alias Kantele.World.Room

  @hic "\e[1;36m"
  @hig "\e[1;32m"
  @hiw "\e[1;37m"
  @nor "\e[0m"

  @impl true
  def ask_specs do
    %{
      {"徐霞客", "map"} => :map,
      {"徐霞客", "地图"} => :map
    }
  end

  @impl true
  def check(_asker, _npc, _keyword), do: :ok

  @impl true
  def execute(asker, npc, keyword) do
    case Map.get(ask_specs(), {npc.name, keyword}) do
      :map -> ask_map(asker, npc)
      nil -> {:error, "#{npc.name}闭目不语。"}
    end
  end

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  defp ask_map(asker, npc) do
    cond do
      not out_family?(asker) ->
        {:error, "你身上带了地图册了么？"}

      map_all?(asker) ->
        {:error, "你的地图册已收录全集了，不如到处多走走吧。"}

      not is_map(map_of(asker)) ->
        {:error, "哦？你这本地图册还全是白纸呢。"}

      true ->
        missing = MapData.query_all_map_zone() -- Map.keys(map_of(asker))

        if length(missing) < 3 do
          finish_map(asker, npc, map_of(asker))
        else
          names =
            missing
            |> Enum.take(3)
            |> Enum.map(&MapData.query_map_short/1)
            |> Enum.join("、")

          tell_room(
            npc,
            @hic <>
              "徐霞客接过" <>
              asker.name <>
              @hic <>
              "的地图册，仔细翻了一会儿，皱眉道：以我看来，你这里面绘制的地图还相当不全呢，至少" <>
              names <> @hic <> "就没有收录在内。\n" <> @nor
          )

          {:ok, :silent, asker}
        end
    end
  end

  defp finish_map(asker, npc, map) do
    total =
      Enum.reduce(map, 0, fn {_zone, names}, acc ->
        if is_list(names), do: acc + length(names), else: acc
      end)

    if total < 750 do
      tell_room(
        npc,
        @hiw <>
          "徐霞客接过" <>
          asker.name <>
          @hiw <>
          "的地图册，仔细翻了一会儿，叹道：我看过你绘制的地图册了，收录地点倒是满全的，可惜很多地方记载不祥，你自己好好再看看吧。\n" <>
          @nor
      )

      {:ok, :silent, asker}
    else
      tell_room(
        npc,
        @hiw <>
          "徐霞客接过" <>
          asker.name <>
          @hiw <>
          "的地图册，仔细翻了一会儿，凝思良久，又翻阅了一阵，不由得喜上眉梢，对" <>
          asker.name <>
          @hiw <>
          "赞道：“实在不曾想到这世上还有人能像我一样走遍名山大川，难得，难得。嗯，我看你的地图册中还有少许缺漏，这就给你补全吧，日后你或许还用得上。”说完，徐霞客" <>
          @hiw <>
          "随手拿起笔，在" <>
          asker.name <>
          @hiw <>
          "的地图册上补了几笔，还给了" <>
          asker.name <>
          @hiw <>
          "。\n" <>
          @nor
      )

      stats = asker.meta.stats || %Stats{}
      stats = Stats.improve_potential(stats, 50_000, asker)
      stats = %{stats | score: (stats.score || 0) + 5_000}

      meta =
        asker.meta
        |> delete_env(:map)
        |> put_env(:map_all, 1)
        |> put_env("map_all", 1)
        |> then(&%{&1 | stats: stats})

      character = %{asker | meta: meta}
      Records.save(character)

      Communication.announce(
        "rumor",
        "听说" <> character.name <> "(#{character.id})向徐霞客讨教地理山川知识，获得了地图全集。"
      )

      reply(
        character,
        @hig <>
          "\n你仔细翻阅了地图全集，思索许久，收获良多。\n通过此次经历，你获得了九万五千点潜能和五千点江湖阅历。\n" <>
          @nor
      )
    end
  end

  defp out_family?(character) do
    env = character.meta.env || %{}
    mark = character.meta.marks || %{}

    Enum.any?(
      [
        Map.get(env, :out_family),
        Map.get(env, "out_family"),
        Map.get(mark, :out_family),
        Map.get(mark, "out_family")
      ],
      &truthy?/1
    )
  end

  defp map_all?(character) do
    env = character.meta.env || %{}
    truthy?(Map.get(env, :map_all) || Map.get(env, "map_all"))
  end

  defp map_of(character) do
    env = character.meta.env || %{}
    value = Map.get(env, :map) || Map.get(env, "map")

    if is_map(value) do
      Map.new(value, fn {k, v} -> {to_string(k), v} end)
    else
      value
    end
  end

  defp put_env(meta, key, value), do: %{meta | env: Map.put(meta.env || %{}, key, value)}

  defp delete_env(meta, key) do
    env = meta.env || %{}
    other = if is_binary(key), do: String.to_atom(key), else: to_string(key)
    %{meta | env: env |> Map.delete(key) |> Map.delete(other)}
  end

  defp truthy?(value), do: not is_nil(value) and value != false and value != 0

  defp tell_room(npc, text) do
    if room_id = Map.get(npc, :room_id), do: Room.tell_room(%{id: room_id}, text)
    :ok
  end

  defp reply(character, text) do
    if is_pid(character.pid), do: send(character.pid, {:room_message, text})
    {:ok, :silent, character}
  end
end
