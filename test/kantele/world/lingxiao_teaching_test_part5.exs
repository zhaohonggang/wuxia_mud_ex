defmodule Kantele.World.LingxiaoTeachingTest_part5 do
  @moduledoc """
  拆自 lingxiao_teaching_test.exs 的第 5 个 describe，避免单文件过大导致容器 OOM。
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

  describe "闻万夫 meta.rescue（#1027 数据侧）" do
    test "rescue 配置：3 个弟子 + kill 触发 + 助战台词", %{world: world} do
      rescue_cfg = npc(world, "lingxiao_wenwanfu").meta.rescue

      assert is_map(rescue_cfg)
      assert rescue_cfg.npc_ids == ["lingxiao dizi", "lingxiao dizi", "lingxiao dizi"]
      assert rescue_cfg.types == ["kill"]

      assert rescue_cfg.vision ==
               "闻万夫大怒，喝道：居然欺到我们凌宵城头上来了，大家并肩子上！"
    end

    test "lingxiao:gate 同房间有凌霄弟子（rescue 有可召唤对象）", %{world: world} do
      occupants = Enum.filter(world.characters, &(&1.room_id == "lingxiao:gate"))

      names = Enum.map(occupants, & &1.name)

      # LPC wenwanfu.c 的 present("lingxiao dizi") 靠别名解析；这里锁的是
      # 房间里确实有 3 个可被 lingxiao dizi 命中的弟子 + 闻万夫本人。
      dizi =
        Enum.count(occupants, fn c ->
          aliases = [c.name | c.meta.aliases || []] |> Enum.map(&String.downcase/1)
          "lingxiao dizi" in aliases
        end)

      assert dizi >= 3, "lingxiao:gate 应有至少 3 个可被 'lingxiao dizi' 命中的弟子，实际 #{dizi}"
      assert "闻万夫" in names, "lingxiao:gate 应放置闻万夫"
    end
  end

  # ---------- 6. 石清 recognize 四门 ----------
end
