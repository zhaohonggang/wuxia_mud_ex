defmodule Kantele.Character.DamageUnconciousOverrideTest do
  @moduledoc """
  GAP #977：马钰/王重阳 `unconcious() { die(); }` 覆写。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Combat
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Feature.Damage

  defp npc(unconcious) do
    %Kalevala.Character{
      id: "npc:test",
      name: "测试道长",
      pid: self(),
      room_id: "quanzhen:test",
      meta: %NonPlayerMeta{
        vitals: %Vitals{Vitals.new() | qi: 0, jing: 100},
        stats: Stats.new(),
        combat: Combat.new(),
        unconcious: unconcious
      }
    }
  end

  test "unconcious=die 直接走死亡，不落昏迷 block_msg" do
    assert {:ok, updated} = Damage.unconcious(npc("die"))
    assert updated.meta.combat.dead == true
    assert Map.get(updated.meta.temp, "block_msg/all") == nil
  end

  test "loader 数据：马钰/王重阳标记 unconcious=die" do
    world = Kantele.World.TestWorld.load()

    for name <- ["马钰", "王重阳"] do
      character = Enum.find(world.characters, &(&1.name == name)) || raise("missing #{name}")
      assert character.meta.unconcious == "die"
    end
  end
end
