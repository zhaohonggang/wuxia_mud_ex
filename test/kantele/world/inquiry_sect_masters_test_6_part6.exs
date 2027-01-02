defmodule Kantele.World.InquirySectMastersTest6_part6 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_6.exs 的第 6 个 describe，避免单文件过大导致容器 OOM。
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

  describe "天龙寺 UCL 数据回填与门控（Task #911/#912）" do
    defp tianlongsi(world, name), do: npc(world, name, "tianlongsi:munitang")

    # 鸠摩智按 LPC 无静态房间放置，世界加载不会产出实例；直接经公开 parse_character/4
    # 解析 clone_lib 原始定义，检查经 loader 归一后的 inquire/teach/carry 数据。
    defp jiumozhi_definition do
      raw = Elias.parse(File.read!("data/world/clone_lib.ucl"))
      data = raw.characters[:tianlongsi_jiumozhi]

      Loader.parse_character(
        %Zone{id: "clone_lib"},
        :tianlongsi_jiumozhi,
        data,
        %{}
      )
      |> elem(1)
    end

    defp tianlongsi_player(overrides) do
      %{
        family: "少林派",
        skills: %{},
        gongxian: 0,
        shen: 0,
        max_neili: 0,
        performs: MapSet.new()
      }
      |> Map.merge(overrides)
    end

    @tag tianlongsi: true
    test "枯荣：两技能授课、十项逐字拒教、apply 50/50、三键出身问询", %{world: world} do
      ku = tianlongsi(world, "枯荣大师")
      assert ku

      assert ku.meta.teach.family == "大理段家"

      assert ku.meta.teach.teach_skills == %{
               "lamaism" => %{max: 260, gongxian: 0},
               "buddhism" => %{max: 260, gongxian: 0}
             }

      denies = ku.meta.teach.no_teach_deny
      assert map_size(denies) == 10
      assert denies["literate"] == "抱歉，想学文化请去找教书先生。"

      for skill <- [
            "force",
            "dodge",
            "parry",
            "finger",
            "tiannan-step",
            "kurong-changong",
            "duanshi-xinfa",
            "sun-finger",
            "martial-cognize"
          ] do
        assert denies[skill] == "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。",
               "#{skill} 拒教文案"
      end

      apply = ku.meta.combat_config.apply
      assert {apply.damage, apply.armor} == {50, 50}

      for key <- ["六脉神剑", "六脉神剑谱", "六脉神剑剑谱"] do
        cfg = ku.meta.inquiries[key]
        assert is_map(cfg), "#{key} 应为 born_family_reply map"
        assert cfg["kind"] == "born_family_reply"
        assert cfg["required_born_family"] == "段氏皇族"

        assert cfg["msg_other"] ==
                 "$N冷笑一声道：{respect}打听我们天龙寺镇寺之宝干什么？"

        assert cfg["msg_match"] ==
                 "$N淡然对$n道：你虽然是皇族之人，但是也不得染指六脉神剑剑谱。"
      end

      assert BornFamilyReply.render_text(ku.meta.inquiries["六脉神剑"]["msg_other"], "枯荣大师", "段誉") ==
               "枯荣大师冷笑一声道：大侠打听我们天龙寺镇寺之宝干什么？"

      assert BornFamilyReply.render_text(ku.meta.inquiries["六脉神剑"]["msg_match"], "枯荣大师", "段誉") ==
               "枯荣大师淡然对段誉道：你虽然是皇族之人，但是也不得染指六脉神剑剑谱。"
    end

    @tag tianlongsi: true
    test "鸠摩智（无静态放置）：完整定义、两条不同门序、无同门门", %{world: world} do
      assert is_nil(tianlongsi(world, "鸠摩智")),
             "LPC 中鸠摩智仅由枯荣战斗动态生成，不得静态放置（GAP #915）"

      raw = Elias.parse(File.read!("data/world/clone_lib.ucl"))
      data = raw.characters[:tianlongsi_jiumozhi]
      assert length(data.skills) == 29
      assert Enum.count(data.skills, &(&1[:type] != nil)) == 7

      zhi = jiumozhi_definition()
      assert zhi.name == "鸠摩智"
      assert zhi.meta.coins == 50
      assert zhi.meta.stats.combat_exp == 4_000_000
      assert zhi.meta.vitals.max_neili == 8_000
      assert zhi.meta.chat_chance_combat == 120
      assert zhi.meta.chat_msg_combat == ["recover", "powerup"]

      assert zhi.meta.carry == [
               "xueshan.items.r_jiasha.id",
               "xueshan.items.sengmao.id"
             ]

      fen = zhi.meta.inquiries["焚身"]
      assert fen["kind"] == "sect_master_grant"
      assert fen["perform_id"] == "huoyan-dao/fen"
      assert fen["gate_order"] == "lpc_jiumozhi_fen"
      assert fen["no_family_check"] in [true, "true"]
      assert fen["min_levels"] == %{"huoyan-dao" => 180}
      assert fen["level_order"] == ["huoyan-dao"]
      assert fen["level_deny"] == %{"huoyan-dao" => "你的火焰刀法修为还不够，等你练好了再说吧！"}
      assert fen["max_shen"] == -65_000
      assert fen["min_gongxian"] == 600 and fen["cost_gongxian"] == 600

      yan = zhi.meta.inquiries["天寰神炎"]
      assert yan["perform_id"] == "huoyan-dao/yan"
      assert yan["gate_order"] == "lpc_jiumozhi_yan"
      assert yan["no_family_check"] in [true, "true"]
      assert yan["min_gongxian"] == 1_200 and yan["cost_gongxian"] == 1_200
      assert yan["max_shen"] == -120_000

      assert yan["level_order"] == ["force", "max-neili", "huoyan-dao"]

      assert yan["min_max_neili"] == 5_000

      assert yan["min_levels"] == %{
               "force" => 220,
               "huoyan-dao" => 220
             }

      assert yan["level_deny"] == %{
               "force" => "你的内功修为不足，还学不了这一招。",
               "max-neili" => "你的内力修为不足，还是修炼高点再来吧。",
               "huoyan-dao" => "等你把火焰刀练熟了再来找我。"
             }
    end

    @tag tianlongsi: true
    test "焚身门序：已会 → 火焰刀等级 → 侠义上界 → 贡献，且无同门门" do
      cfg = jiumozhi_definition().meta.inquiries["焚身"]
      npc = %{family: "密宗"}

      qualified =
        tianlongsi_player(%{
          skills: %{"huoyan-dao" => 180},
          shen: -65_000,
          gongxian: 600
        })

      assert {:ok, "huoyan-dao/fen", 600} = SectMaster.inquiry_grant(qualified, npc, cfg)

      assert {:error, "绝技你已经学会了，剩下的就要靠你自己多练习了。\n"} =
               SectMaster.inquiry_grant(
                 Map.put(qualified, :performs, MapSet.new(["huoyan-dao/fen"])),
                 npc,
                 cfg
               )

      # 火焰刀等级不足与侠义超标同时成立，必须先报等级（LPC ask_me 原顺序）。
      assert {:error, "你的火焰刀法修为还不够，等你练好了再说吧！\n"} =
               SectMaster.inquiry_grant(
                 tianlongsi_player(%{
                   skills: %{"huoyan-dao" => 179},
                   shen: -64_999,
                   gongxian: 600
                 }),
                 npc,
                 cfg
               )

      assert {:error, "你为人太过心软，这招暂时还不能传你。\n"} =
               SectMaster.inquiry_grant(
                 tianlongsi_player(%{
                   skills: %{"huoyan-dao" => 180},
                   shen: -64_999,
                   gongxian: 600
                 }),
                 npc,
                 cfg
               )

      assert {:error, "你的贡献还不够，这招暂时还不能传你。\n"} =
               SectMaster.inquiry_grant(
                 tianlongsi_player(%{
                   skills: %{"huoyan-dao" => 180},
                   shen: -65_000,
                   gongxian: 599
                 }),
                 npc,
                 cfg
               )
    end

    @tag tianlongsi: true
    test "天寰神炎门序：已会 → 贡献 → 侠义上界 → 内功 → 内力 → 火焰刀" do
      cfg = jiumozhi_definition().meta.inquiries["天寰神炎"]
      npc = %{family: "密宗"}

      qualified =
        tianlongsi_player(%{
          skills: %{"force" => 220, "huoyan-dao" => 220},
          shen: -120_000,
          max_neili: 5_000,
          gongxian: 1_200
        })

      assert {:ok, "huoyan-dao/yan", 1_200} = SectMaster.inquiry_grant(qualified, npc, cfg)

      assert {:error, "你又来干什么？自己下去多练。\n"} =
               SectMaster.inquiry_grant(
                 Map.put(qualified, :performs, MapSet.new(["huoyan-dao/yan"])),
                 npc,
                 cfg
               )

      assert {:error, "你的贡献还不够，这招暂时还不能传你。\n"} =
               SectMaster.inquiry_grant(Map.put(qualified, :gongxian, 1_199), npc, cfg)

      assert {:error, "你为人太过心软，这招暂时还不能传你。\n"} =
               SectMaster.inquiry_grant(Map.put(qualified, :shen, -119_999), npc, cfg)

      assert {:error, "你的内功修为不足，还学不了这一招。\n"} =
               SectMaster.inquiry_grant(
                 tianlongsi_player(%{
                   skills: %{"force" => 219, "huoyan-dao" => 219},
                   shen: -120_000,
                   max_neili: 4_999,
                   gongxian: 1_200
                 }),
                 npc,
                 cfg
               )

      assert {:error, "你的内力修为不足，还是修炼高点再来吧。\n"} =
               SectMaster.inquiry_grant(
                 tianlongsi_player(%{
                   skills: %{"force" => 220, "huoyan-dao" => 219},
                   shen: -120_000,
                   max_neili: 4_999,
                   gongxian: 1_200
                 }),
                 npc,
                 cfg
               )

      assert {:error, "等你把火焰刀练熟了再来找我。\n"} =
               SectMaster.inquiry_grant(
                 tianlongsi_player(%{
                   skills: %{"force" => 220, "huoyan-dao" => 219},
                   shen: -120_000,
                   max_neili: 5_000,
                   gongxian: 1_200
                 }),
                 npc,
                 cfg
               )
    end

    @tag tianlongsi: true
    test "msg_one 的 LPC $n/$N 占位符在广播前替换（GAP #822 修复）" do
      assert Kantele.World.InquiryHandlers.SectMasterGrant.render_msg1(
               "$N右掌一竖，袭击向$n。",
               %{npc_name: "鸠摩智", asker_name: "段誉"}
             ) == "鸠摩智右掌一竖，袭击向段誉。"
    end
  end
end
