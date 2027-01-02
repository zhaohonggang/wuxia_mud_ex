defmodule Kantele.World.LingxiaoTeachingTest_part3 do
  @moduledoc """
  拆自 lingxiao_teaching_test.exs 的第 3 个 describe，避免单文件过大导致容器 OOM。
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

  defp grant_player(overrides) do
    %Stats{skills: %{}, gongxian: 0, shen: 0, performs: MapSet.new()}
    |> Map.put(:family, "凌霄城")
    |> Map.put(:max_neili, 6000)
    |> Map.merge(Map.new(overrides))
  end

  # ---------- 1. 收徒门控（lingxiao.h permit_recruit 恒拒）----------

  describe "白自在「三连环」双键同形 sect_master_grant" do
    test "三连环 与 神倒鬼跌三连环 都指向 lingxiao-quan/san", %{world: world} do
      bzz = npc(world, "lingxiao_baizizai")

      for key <- ["三连环", "神倒鬼跌三连环"] do
        cfg = inquiry(bzz, key)

        assert cfg["kind"] == "sect_master_grant", "#{key} kind"
        assert cfg["perform_id"] == "lingxiao-quan/san", "#{key} perform_id"
        assert cfg["skill"] == "lingxiao-quan"
        assert cfg["gate_order"] == "lpc_kunlun"
        assert cfg["family"] == "凌霄城"
        assert cfg["min_gongxian"] == 1500
        assert cfg["cost_gongxian"] == 1500
        assert cfg["learned"] == "你学会了「神倒鬼跌三连环」。\\n"
      end
    end

    test "lpc_kunlun 门序：已会 → 同门 → 技能 → 贡献 → 内功 → 等级", %{world: world} do
      bzz = npc(world, "lingxiao_baizizai")
      cfg = inquiry(bzz, "三连环")
      npc_stats = %{family: "凌霄城"}

      base = [gongxian: 2000, shen: 20_000, skills: %{"lingxiao-quan" => 200, "force" => 300}]

      known = grant_player(base ++ [performs: MapSet.new(["lingxiao-quan/san"])])

      assert {:error, "自己下去练，别老跟我纠缠不休！\n"} = SectMaster.inquiry_grant(known, npc_stats, cfg)

      outsider =
        grant_player(
          family: "武当派",
          gongxian: 2000,
          shen: 20_000,
          skills: %{"lingxiao-quan" => 200, "force" => 300}
        )

      assert {:error, "你是哪里来的？快给我快快滚开！\n"} = SectMaster.inquiry_grant(outsider, npc_stats, cfg)

      no_skill =
        grant_player(
          gongxian: 2000,
          shen: 20_000,
          skills: %{"lingxiao-quan" => 0, "force" => 300}
        )

      assert {:error, "你连凌霄拳法都没学，还谈什么绝招可言？\n"} =
               SectMaster.inquiry_grant(no_skill, npc_stats, cfg)

      low_gongxian =
        grant_player(
          gongxian: 1499,
          shen: 20_000,
          skills: %{"lingxiao-quan" => 200, "force" => 300}
        )

      assert {:error, "哼，你在本派中无所作为，这一招我暂时还不能传你。\n"} =
               SectMaster.inquiry_grant(low_gongxian, npc_stats, cfg)

      low_force =
        grant_player(
          gongxian: 2000,
          shen: 20_000,
          skills: %{"lingxiao-quan" => 200, "force" => 249}
        )

      assert {:error, "你的内功修行实在太差，下去练练再来！\n"} =
               SectMaster.inquiry_grant(low_force, npc_stats, cfg)

      low_skill =
        grant_player(
          gongxian: 2000,
          shen: 20_000,
          skills: %{"lingxiao-quan" => 179, "force" => 300}
        )

      assert {:error, "亏你凌霄拳法练成这样，也好意思来找我。\n"} =
               SectMaster.inquiry_grant(low_skill, npc_stats, cfg)

      good = grant_player(base)
      assert {:ok, "lingxiao-quan/san", 1500} = SectMaster.inquiry_grant(good, npc_stats, cfg)
    end
  end

  # ---------- 4. 陆万通 guarder + coagents ----------
end
