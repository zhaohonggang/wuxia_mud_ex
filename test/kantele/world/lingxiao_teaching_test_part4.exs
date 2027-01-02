defmodule Kantele.World.LingxiaoTeachingTest_part4 do
  @moduledoc """
  拆自 lingxiao_teaching_test.exs 的第 4 个 describe，避免单文件过大导致容器 OOM。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Stats
  alias Kantele.SectMaster
  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp npc(world, alias_key) do
    Enum.find(world.characters, fn c ->
      Enum.any?(c.meta.aliases || [], &(&1 == alias_key))
    end)
  end

  defp inquiry(ob, key), do: ob.meta.inquiries[key]

  # ---------- 1. 收徒门控（lingxiao.h permit_recruit 恒拒）----------

  describe "陆万通 guarder / coagents" do
    test "meta.guarder family=凌霄城 + 两句逐字拒绝台词", %{world: world} do
      guarder = npc(world, "lingxiao_luwantong").meta.guarder

      assert guarder.family == "凌霄城"

      assert guarder.msgs.refuse_other ==
               "{npc}对{name}冷喝道：你给我站住！我们凌宵宫岂是由得外人随便走动地方？"

      assert guarder.msgs.refuse_carry ==
               "{npc}对{name}喝道：你背上背的是什么人？给我放下来！"

      refute Map.values(guarder.msgs) |> Enum.any?(&String.contains?(&1, "$N"))
      refute Map.values(guarder.msgs) |> Enum.any?(&String.contains?(&1, "$n"))
    end

    test "coagents 指向白万剑 / lingxiao:qihan", %{world: world} do
      coagents = npc(world, "lingxiao_luwantong").meta.coagents

      assert is_list(coagents)
      assert length(coagents) == 1

      [co] = coagents
      assert co["id"] == "bai wanjian"
      assert co["startroom"] == "lingxiao:qihan"
    end
  end

  test "gate 兵刃门配置（GAP #1028）", %{world: world} do
    gate = Enum.find(world.rooms, &(&1.name == "凌霄内门"))

    cfg = gate.behavior_config

    assert gate.behavior == "guarded_exit"
    assert cfg.weapon_gate.directions == ["north"]
    assert "闻万夫" in cfg.weapon_gate.npc_names
  end

  # ---------- 5. 闻万夫 rescue ----------
end
