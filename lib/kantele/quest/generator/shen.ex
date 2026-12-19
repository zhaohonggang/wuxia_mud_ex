defmodule Kantele.Quest.Generator.Shen do
  @moduledoc """
  杀人加神任务模板（Q1-T3，LPC questd shen：/clone/quest/shen，最多 15 并发，心跳 110+random(20)）

  v1：单委员 NPC 发放除恶任务，玩家前往 target_room 击杀恶徒后回复委员。
  count=1，rewards 较高（exp/潜能/weiwang 较高）。
  """

  alias Kantele.Quest.Generator

  @type kind :: :shen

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
    id = Generator.gen_id("shen")
    level = Generator.default_level()

    %{
      id: id,
      file: id,
      type: "shen",
      level: level,
      limit: Generator.default_limit(),
      officer_npc: officer.id,
      target_room: room_id(target),
      item_id: nil,
      item_name: nil,
      count: 1,
      rewards: %{exp: 400, potential: 150, score: 60, weiwang: 15, coins: 250},
      prompt: "#{room_name(target)}有恶徒为非作歹，去#{officer_name(officer)}处领命前往除恶，完成后回来领赏。"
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
