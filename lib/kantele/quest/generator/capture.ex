defmodule Kantele.Quest.Generator.Capture do
  @moduledoc """
  追杀任务模板（Q1-T3，LPC questd capture：/clone/quest/capture，最多 15 并发，心跳 110+random(20)）

  v1：单委员 NPC 发放追杀任务，玩家前往 target_room 擒拿通缉犯后回复委员。
  count=1，rewards 偏高（weiwang 较高）。
  """

  alias Kantele.Quest.Generator

  @type kind :: :capture

  def generate(opts) do
    with {:ok, zone} <- Generator.random_zone(opts),
         {:ok, officer} <- Generator.ok_or_error(Generator.random_officer(zone)),
         {:ok, target} <- Generator.ok_or_error(Generator.random_room(zone)) do
      {:ok, quest(zone.id, officer, target)}
    else
      _ -> {:error, :no_candidates}
    end
  end

  defp quest(_zone_id, officer, target) do
    id = Generator.gen_id("capture")
    level = Generator.default_level()

    %{
      id: id,
      file: id,
      type: "capture",
      level: level,
      limit: Generator.default_limit(),
      officer_npc: officer.id,
      target_room: room_id(target),
      item_id: nil,
      item_name: nil,
      count: 1,
      rewards: %{exp: 250, potential: 100, score: 40, weiwang: 10, coins: 200},
      prompt: "通缉犯就在#{room_name(target)}附近，去#{officer_name(officer)}处领取追杀令，擒拿归案。"
    }
  end

  defp room_id(room) do
    case Map.get(room, :id) do
      nil -> "unknown"
      id -> to_string(id)
    end
  end

  defp officer_name(officer) do
    case Map.get(officer, :meta) do
      %{name: name} when is_binary(name) -> name
      _ -> officer.id
    end
  end

  defp room_name(room) do
    case Map.get(room, :name) do
      nil -> "一处地方"
      name -> to_string(name)
    end
  end
end
