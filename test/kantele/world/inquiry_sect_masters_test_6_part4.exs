defmodule Kantele.World.InquirySectMastersTest6_part4 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_6.exs 的第 4 个 describe，避免单文件过大导致容器 OOM。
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

  describe "唐门 UCL 数据回填（Task #901）" do
    @tag tangmen: true
    test "唐柔 teach 与 LPC create_family + 16 set_skill 一致", %{world: world} do
      tang = npc(world, "唐柔", "chengdu:tanggate")
      assert tang, "唐柔应随世界加载（chengdu:tanggate）"

      assert tang.meta.teach.family == "唐门世家"

      expected = %{
        "force" => 80,
        "throwing" => 80,
        "dodge" => 80,
        "parry" => 80,
        "literate" => 80,
        "hand" => 80,
        "sword" => 80,
        "boyun-suowu" => 80,
        "biyun-xinfa" => 80,
        "qiulin-shiye" => 80,
        "wuzhan-mei" => 80,
        "poison" => 80,
        "medical" => 80,
        "tangmen-throwing" => 80,
        "tangmen-poison" => 80,
        "tangmen-medical" => 80
      }

      assert map_size(tang.meta.teach.teach_skills) == map_size(expected)

      for {skill, level} <- expected do
        assert %{max: ^level, gongxian: 0} = tang.meta.teach.teach_skills[skill],
               "#{skill} 应为 max=#{level} / gongxian=0"
      end
    end

    @tag tangmen: true
    test "唐柔收徒门：tangmen.h 无条件拒收（逐字文案）", %{world: world} do
      gate = npc(world, "唐柔", "chengdu:tanggate").meta.apprentice

      assert gate.deny_all == true
      assert gate.deny_msg == "对不起，唐门暂不收徒，你过段时间再来吧。"
    end

    @tag tangmen: true
    test "唐柔 apply / chat / carry / combat 块完整（防回填误删）", %{world: world} do
      tang = npc(world, "唐柔", "chengdu:tanggate")

      # LPC set_temp apply：damage/unarmed_damage 100、armor 200，attack 未设
      apply = tang.meta.combat_config.apply

      assert {apply.damage, apply.unarmed_damage, apply.armor, apply.attack} ==
               {100, 100, 200, 0}

      # LPC chat_chance_combat 20 + recover / powerup / throwing.san
      assert tang.meta.chat_chance_combat == 20
      assert tang.meta.chat_msg_combat == ["recover", "powerup", "throwing.san"]

      # 跨区引用必须解析到 tangmen 区（clone_lib 自带的 jili 是「铁蒺藜」，不是毒蒺藜）
      assert tang.meta.carry == ["clone_lib:cloth", "tangmen:jili", "tangmen:feidao"]

      # combat 原属性零误删
      assert tang.meta.stats.combat_exp == 100_000
      assert tang.meta.stats.str == 30
      assert tang.meta.stats.con == 24
      assert tang.meta.stats.dex == 28
      assert tang.meta.stats.int == 25
      assert tang.meta.vitals.max_neili == 2000
      assert tang.meta.vitals.max_qi == 8000

      # 原 inquiries 唐门文本不得丢失
      assert tang.meta.inquiries["唐门"] == "要入唐门，先通过我的试练。"
    end
  end
end
