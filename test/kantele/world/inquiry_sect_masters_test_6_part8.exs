defmodule Kantele.World.InquirySectMastersTest6_part8 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_6.exs 的第 8 个 describe，避免单文件过大导致容器 OOM。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Stats
  alias Kantele.Character.Combat
  alias Kantele.SectMaster
  alias Kantele.World.InquiryHandlers.BornFamilyReply
  alias Kantele.World.Loader
  alias Kantele.World.Zone
  alias Kantele.World.NpcInit

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  # ---- NPC 定位（角色 id 是加载时生成的哈希，按 名字 + 房间 找） ----

  defp npc(world, name, room_id) do
    Enum.find(world.characters, fn c -> c.name == name and c.room_id == room_id end)
  end

  defp inquiry(npc, key), do: npc.meta.inquiries[key]

  # 同门派弟子（门派名按 NPC 传入；技能/贡献/杀气/内力按用例覆盖）
  # family / max_neili 不是 %Stats{} 字段：inquiry_grant 的宿主由调用方
  # （npc_script_event.stats_with_family/1）补进 map，这里如实镜像。
  defp disciple(overrides \\ %{}) do
    %Stats{skills: %{}, gongxian: 0, shen: 0, performs: MapSet.new()}
    |> Map.put(:family, nil)
    |> Map.put(:max_neili, 0)
    |> Map.merge(overrides)
  end

  # 镜像 npc_shop_event.teach_family/1 与 handler 的 npc_stats：inquiry_grant 的
  # 同门校验读 npc.family，生产路径由 `%{family: teach.family}` 注入（NPC struct 无顶层
  # :family）。测试喂真实加载的 npc 时须同构，否则 same_family? 恒真、family 门不触发。
  defp npc_stats(npc), do: %{family: (npc.meta.teach || %{}).family}

  describe "神龙教 UCL 数据回填（Task #931）" do
    test "洪安通 teach + 3 绝招 grant 字段与 LPC ask_fei/xian/cui 一致", %{world: world} do
      npc = npc(world, "洪安通", "shenlong:dating")
      assert npc, "洪安通应随世界加载（shenlong:dating）"
      assert npc.meta.teach.family == "神龙教"
      assert npc.meta.teach.teach_skills["shedao-qigong"].max == 250
      assert npc.meta.teach.teach_skills["medical"].max == 270

      fei = npc.meta.inquiries["飞仙法"]
      assert fei["kind"] == "sect_master_grant"
      assert fei["perform_id"] == "shedao-qigong/fei"
      assert fei["gate_order"] == "lpc_hong"
      assert fei["max_shen"] == -40_000
      assert fei["min_levels"] == %{"shedao-qigong" => 100}
      assert fei["improve_skills"] == ["sword"]
      assert fei["learned"] == "你学会了飞仙术。"
      assert fei["msg_one"] =~ "看清楚了"

      xian = npc.meta.inquiries["神龙再现"]
      assert xian["perform_id"] == "shedao-qigong/xian"
      assert xian["max_shen"] == -50_000
      assert xian["min_levels"] == %{"shedao-qigong" => 120}
      assert xian["improve_skills"] == ["sword", "staff", "unarmed"]

      cui = npc.meta.inquiries["摧心断肠"]
      assert cui["perform_id"] == "shedao-qigong/cui"
      assert cui["max_shen"] == -50_000
      assert cui["min_levels"] == %{"shedao-qigong" => 120}
    end

    test "陆高轩/苏荃/殷锦/张淡月 teach 家族与关键上限", %{world: world} do
      assert npc(world, "陆高轩", "shenlong:xiaowu").meta.teach.family == "神龙教"

      assert npc(world, "陆高轩", "shenlong:xiaowu").meta.teach.teach_skills["shedao-qigong"].max ==
               120

      assert npc(world, "苏荃", "shenlong:jushi").meta.teach.teach_skills["dodge"].max == 180

      assert npc(world, "殷锦", "shenlong:houting").meta.teach.teach_skills["huagong-dafa"].max ==
               130

      # 张淡月为 zone 本地块（原 clone_lib 副本已去重），仍带 guarder + teach
      zhang = npc(world, "张淡月", "shenlong:zoulang")
      assert zhang.meta.teach.family == "神龙教"
      assert zhang.meta.teach.teach_skills["huntian-qigong"].max == 145
      assert zhang.meta.guarder.family == "神龙教"
    end

    test "无根道长/张淡月不再重复加载（去重后各 1 个）", %{world: world} do
      wugen = Enum.filter(world.characters, &(&1.name == "无根道长"))
      zhang = Enum.filter(world.characters, &(&1.name == "张淡月"))
      assert length(wugen) == 1
      assert length(zhang) == 1
    end

    test "飞仙法 lpc_hong 门序：maxed → family → max_shen(-40000) → shedao>=100", %{world: world} do
      cfg = inquiry(npc(world, "洪安通", "shenlong:dating"), "飞仙法")
      npc_stats = %{family: "神龙教"}

      good = disciple(%{family: "神龙教", shen: -50_000, skills: %{"shedao-qigong" => 100}})
      assert {:ok, "shedao-qigong/fei", 0} = SectMaster.inquiry_grant(good, npc_stats, cfg)

      maxed =
        disciple(%{
          family: "神龙教",
          shen: -50_000,
          skills: %{"shedao-qigong" => 100},
          performs: MapSet.new(["shedao-qigong/fei"])
        })

      assert {:error, "自己多练练，少在我面前罗嗦！"} = SectMaster.inquiry_grant(maxed, npc_stats, cfg)

      outsider = disciple(%{family: "少林派", shen: -50_000, skills: %{"shedao-qigong" => 100}})
      assert {:error, "你是哪儿来的？找死啊？"} = SectMaster.inquiry_grant(outsider, npc_stats, cfg)

      # shen=0 > -40000 → 杀气不足（心慈手软）
      soft = disciple(%{family: "神龙教", shen: 0, skills: %{"shedao-qigong" => 100}})
      assert {:error, "你的手段还不够毒，我可不能传给你绝招！"} = SectMaster.inquiry_grant(soft, npc_stats, cfg)

      # shedao-qigong 99 < 100 → 蛇岛奇功未到家
      weak = disciple(%{family: "神龙教", shen: -50_000, skills: %{"shedao-qigong" => 99}})
      assert {:error, "你的蛇岛奇功学好了么？还好意思来问我？"} = SectMaster.inquiry_grant(weak, npc_stats, cfg)
    end

    test "神龙再现：max_shen=-50000（shen=-50000 边界放行，shen=-40000 拒绝）", %{world: world} do
      cfg = inquiry(npc(world, "洪安通", "shenlong:dating"), "神龙再现")
      npc_stats = %{family: "神龙教"}

      boundary = disciple(%{family: "神龙教", shen: -50_000, skills: %{"shedao-qigong" => 120}})
      assert {:ok, "shedao-qigong/xian", 0} = SectMaster.inquiry_grant(boundary, npc_stats, cfg)

      too_soft = disciple(%{family: "神龙教", shen: -40_000, skills: %{"shedao-qigong" => 120}})

      assert {:error, "你要好好为我神教效力，手段要更狠更毒。我才能传你这门绝招！"} =
               SectMaster.inquiry_grant(too_soft, npc_stats, cfg)
    end
  end
end
