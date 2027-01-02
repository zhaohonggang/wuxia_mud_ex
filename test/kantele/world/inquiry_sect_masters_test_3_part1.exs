defmodule Kantele.World.InquirySectMastersTest3_part1 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_3.exs 的第 1 个 describe，避免单文件过大导致容器 OOM。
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

  describe "武当派 门控联验（Task #619）" do
    defp wudang_disciple(overrides \\ %{}) do
      disciple(%{
        skills: %{
          "wudang-jian" => 60,
          "force" => 80,
          "zhenshan-zhang" => 40,
          "yitian-zhang" => 120,
          "xuanxu-dao" => 100,
          "raozhi-roujian" => 100,
          "huzhua-shou" => 120
        },
        gongxian: 500,
        shen: 20000,
        max_neili: 1000,
        family: "武当派"
      })
      |> Map.merge(overrides)
    end

    test "武当弟子全达标 → 学会「太极初升」并扣 80 贡献", %{world: world} do
      cfg = inquiry(npc(world, "莫声谷", "wudang:nanyanfeng"), "太极初升")
      player = wudang_disciple(%{gongxian: 80, shen: 2000, max_neili: 300})

      assert {:ok, "wudang-jian/sheng", 80} =
               SectMaster.inquiry_grant(player, %{family: "武当派"}, cfg)
    end

    test "非武当派 → family_deny", %{world: world} do
      cfg = inquiry(npc(world, "莫声谷", "wudang:nanyanfeng"), "太极初升")
      player = wudang_disciple(%{family: "少林派"})

      assert {:error, "不是我们武当派的人，何出此言？"} = SectMaster.inquiry_grant(player, %{family: "武当派"}, cfg)
    end

    test "贡献不足（太极初升 80）→ gongxian_deny", %{world: world} do
      cfg = inquiry(npc(world, "莫声谷", "wudang:nanyanfeng"), "太极初升")
      player = wudang_disciple(%{gongxian: 79, shen: 2000, max_neili: 300})

      assert {:error, "你为我武当派效力还不够，这招我先不忙传你。"} =
               SectMaster.inquiry_grant(player, %{family: "武当派"}, cfg)
    end

    test "杀气不足（太极初升 2000）→ shen_deny", %{world: world} do
      cfg = inquiry(npc(world, "莫声谷", "wudang:nanyanfeng"), "太极初升")
      player = wudang_disciple(%{gongxian: 80, shen: 1999, max_neili: 300})

      assert {:error, "你行侠仗义的事情做的还很不够，我不能传你绝招！"} =
               SectMaster.inquiry_grant(player, %{family: "武当派"}, cfg)
    end

    test "等级不足（隔山打牛 zhenshan-zhang 40）→ level_deny", %{world: world} do
      cfg = inquiry(npc(world, "莫声谷", "wudang:nanyanfeng"), "隔山打牛")

      player =
        wudang_disciple(%{
          skills: %{
            "zhenshan-zhang" => 39,
            "force" => 80,
            "wudang-jian" => 60,
            "yitian-zhang" => 120,
            "xuanxu-dao" => 100,
            "raozhi-roujian" => 100,
            "huzhua-shou" => 120
          },
          gongxian: 50,
          shen: 6000,
          max_neili: 200
        })

      assert {:error, "你的震山掌修为太浅，修炼好了再来吧。"} =
               SectMaster.inquiry_grant(player, %{family: "武当派"}, cfg)
    end

    test "内力不足（谁与争锋 800）→ max_neili_deny", %{world: world} do
      cfg = inquiry(npc(world, "张翠山", "wudang:jiejianyan"), "谁与争锋")
      player = wudang_disciple(%{gongxian: 200, shen: 12000, max_neili: 799})

      assert {:error, "你的内力修为太浅，修炼高了再来吧。"} =
               SectMaster.inquiry_grant(player, %{family: "武当派"}, cfg)

      assert {:ok, "yitian-zhang/zheng", 200} =
               SectMaster.inquiry_grant(%{player | max_neili: 800}, %{family: "武当派"}, cfg)
    end

    test "绝户神抓：shen < 100000 → shen_deny；达标过门", %{world: world} do
      cfg = inquiry(npc(world, "俞莲舟", "wudang:houyuan"), "绝户神抓")

      yu_skills = %{"force" => 180, "huzhua-shou" => 120}

      too_good =
        wudang_disciple(%{skills: yu_skills, gongxian: 400, shen: 99_999, max_neili: 1000})

      assert {:error, "这一招太过阴恨，如果被你用去我恐怕不放心！"} =
               SectMaster.inquiry_grant(too_good, %{family: "武当派"}, cfg)

      evil = wudang_disciple(%{skills: yu_skills, gongxian: 400, shen: 100_000, max_neili: 1000})

      assert {:ok, "huzhua-shou/juehu", 400} =
               SectMaster.inquiry_grant(evil, %{family: "武当派"}, cfg)
    end

    test "太极初升：force 不足命中内功文案、剑法不足命中剑法文案", %{world: world} do
      cfg = inquiry(npc(world, "莫声谷", "wudang:nanyanfeng"), "太极初升")

      weak_force =
        wudang_disciple(%{
          skills: %{"force" => 79, "wudang-jian" => 60, "zhenshan-zhang" => 40},
          gongxian: 80,
          shen: 2000,
          max_neili: 300
        })

      assert {:error, "你的内功的修为不够，练高了再来吧。"} =
               SectMaster.inquiry_grant(weak_force, %{family: "武当派"}, cfg)

      weak_sword =
        wudang_disciple(%{
          skills: %{"force" => 80, "wudang-jian" => 59, "zhenshan-zhang" => 40},
          gongxian: 80,
          shen: 2000,
          max_neili: 300
        })

      assert {:error, "你的武当剑法修为太浅，修炼好了再来吧。"} =
               SectMaster.inquiry_grant(weak_sword, %{family: "武当派"}, cfg)
    end
  end
end
