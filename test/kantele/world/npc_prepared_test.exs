defmodule Kantele.World.NpcPreparedTest do
  @moduledoc """
  #899 NPC 初始 prepared 状态（LPC `prepare_skill("<usage>", "<skill>")`）。
  
  313 个 class 真身 NPC / 359 个块回填；此前 Stats.prepared 恒空，绝招判定
  `Stats.prepared_perform(stats, "cuff")` 永远 nil（相关绝招对 NPC 不可用）。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Stats
  alias Kantele.World.Loader

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  describe "loader 落位" do
    test "王维扬 prepared unarmed → youshen-zhang", %{world: world} do
      wang = Enum.find(world.characters, &(&1.name == "王维扬")) || raise("王维扬 not found")

      stats = wang.meta.stats
      assert Stats.prepared(stats) == %{"unarmed" => "youshen-zhang"}
      assert Stats.prepared_perform(stats, "unarmed") == "youshen-zhang"
      assert Stats.prepared?(stats, "unarmed")
    end

    test "童兆和双技能 prepared（cuff + strike）", %{world: world} do
      tong = Enum.find(world.characters, &(&1.name == "童兆和")) || raise("童兆和 not found")

      assert Stats.prepared(tong.meta.stats) == %{
               "cuff" => "bagua-quan",
               "strike" => "bagua-zhang"
             }
    end

    test "左冷禅 prepared strike → hanbing-zhang（LPC zuo.c）", %{world: world} do
      zuo =
        Enum.find(world.characters, fn c ->
          c.name == "左冷禅" and Map.get(c.meta, :zone_id) == "songshan"
        end) || raise("左冷禅 not found")

      assert Stats.prepared_perform(zuo.meta.stats, "strike") == "hanbing-zhang"
    end

    test "未配置 prepared 的 NPC 为 %{}（旧行为零变化）", %{world: world} do
      # 挑一个明确无 prepare_skill 的 NPC（韦小宝类商贩）
      plain = Enum.find(world.characters, &(&1.name == "店小二"))
      assert plain == nil or Stats.prepared(plain.meta.stats) == %{}
    end
  end
end
