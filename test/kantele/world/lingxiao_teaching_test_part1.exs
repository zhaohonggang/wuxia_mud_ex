defmodule Kantele.World.LingxiaoTeachingTest_part1 do
  @moduledoc """
  拆自 lingxiao_teaching_test.exs 的第 1 个 describe，避免单文件过大导致容器 OOM。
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

  describe "apprentice 门控 —— lingxiao.h permit_recruit 恒 0" do
    @deny "对不起，我雪山剑派不对外收徒。"

    @keys [
      "baiwanjian",
      "baizizai",
      "gengwanzhong",
      "huawanzi",
      "huyanwanshan",
      "kewanjun",
      "luwantong",
      "shipopo",
      "shiqing",
      "wangwanren",
      "wenwanfu",
      "zhangwanfeng"
    ]

    test "12/12 NPC 都是 deny_all + 逐字 deny_msg", %{world: world} do
      assert length(@keys) == 12

      for key <- @keys do
        app = npc(world, "lingxiao_#{key}").meta.apprentice

        assert app, "lingxiao_#{key} 缺少 apprentice 段"
        assert app.deny_all == true, "lingxiao_#{key} deny_all"
        refute app.permit_recruit == true, "lingxiao_#{key} 不应可收徒"

        if key == "shiqing" do
          # 石清在 LPC 里没有 attempt_apprentice（连拜师命令都不会有回应），
          # 文案不必与 lingxiao.h 那句相同，只要求存在且可回绝。
          assert is_binary(app.deny_msg) and byte_size(app.deny_msg) > 0
        else
          assert app.deny_msg == @deny, "lingxiao_#{key} deny_msg 逐字"
        end
      end
    end

    test "石清无 attempt_apprentice → 也不该能收徒", %{world: world} do
      # LPC shiqing.c 没有 attempt_apprentice；ex NpcFamilyEvent.apprentice 只看
      # teach.family，缺 apprentice 段反而应允收徒，所以显式 deny_all 关掉。
      app = npc(world, "lingxiao_shiqing").meta.apprentice

      assert app.deny_all == true
      assert is_binary(app.deny_msg) and byte_size(app.deny_msg) > 0
    end

    test "12 个 NPC 的 teach.family 仍是凌霄城（否认门只影响拜师，不影响授艺）", %{world: world} do
      for key <- @keys do
        assert npc(world, "lingxiao_#{key}").meta.teach.family == "凌霄城",
               "lingxiao_#{key} teach.family"
      end
    end
  end

  test "白万剑 unconcious 覆写为 die（GAP #1026）", %{world: world} do
    assert npc(world, "lingxiao_baiwanjian").meta.unconcious == "die"
  end

  # ---------- 2. 战斗闲聊载荷 ----------
end
