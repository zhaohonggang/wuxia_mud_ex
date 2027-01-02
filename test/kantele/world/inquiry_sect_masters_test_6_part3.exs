defmodule Kantele.World.InquirySectMastersTest6_part3 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_6.exs 的第 3 个 describe，避免单文件过大导致容器 OOM。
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

  describe "嵩山派 UCL 数据回填（Task #890）" do
    defp ss(world, name, room) do
      npc = npc(world, name, "songshan:#{room}")
      assert npc, "#{name} 应随世界加载（songshan:#{room}）"
      npc
    end

    @tag songshan: true
    test "4 名嵩山师父 teach/apprentice/inquiries 与 LPC set_skill 一致", %{world: world} do
      # NPC / 房间 / teach_skills 项数 / inquiries 条数
      for {name, room, skills, grants} <- [
            {"狄修", "dadian", 13, 3},
            {"费彬", "chaotian", 16, 3},
            {"乐厚", "luyanpubu", 15, 2},
            {"左冷禅", "fengchantai", 19, 9}
          ] do
        c = ss(world, name, room)

        assert c.meta.teach.family == "嵩山派", "#{name} teach.family"

        assert map_size(c.meta.teach.teach_skills) == skills,
               "#{name} teach_skills 应为 #{skills}，实际 #{map_size(c.meta.teach.teach_skills)}"

        assert c.meta.apprentice.family == "嵩山派", "#{name} apprentice.family"
        assert c.meta.apprentice.permit_recruit == true, "#{name} permit_recruit"

        assert map_size(c.meta.inquiries) == grants,
               "#{name} inquiries 应为 #{grants}，实际 #{map_size(c.meta.inquiries)}"

        assert c.meta.chat_chance_combat == 120, "#{name} chat_chance_combat"
        assert c.meta.chat_msg_combat != [], "#{name} chat_msg_combat"
      end
    end

    @tag songshan: true
    test "4 名嵩山师父 combat 块完整（防回填误删战斗属性）", %{world: world} do
      for {name, room, exp, neili, qi, jing} <- [
            {"狄修", "dadian", 90_000, 1000, 1000, 1800},
            {"费彬", "chaotian", 600_000, 2000, 2000, 1200},
            {"乐厚", "luyanpubu", 70_000, 2000, 2000, 1200},
            {"左冷禅", "fengchantai", 1_850_000, 4800, 4500, 2200}
          ] do
        c = ss(world, name, room)

        assert c.meta.stats.combat_exp == exp, "#{name} combat_exp"
        assert c.meta.vitals.max_neili == neili, "#{name} max_neili"
        assert c.meta.vitals.max_qi == qi, "#{name} max_qi"
        assert c.meta.vitals.max_jing == jing, "#{name} max_jing"
      end

      # apply 块：费彬 60/60/60/120、左冷禅 100/100/100/200；狄修/乐厚无 apply
      fei = ss(world, "费彬", "chaotian").meta.combat_config.apply
      assert {fei.attack, fei.damage, fei.unarmed_damage, fei.armor} == {60, 60, 60, 120}

      zuo = ss(world, "左冷禅", "fengchantai").meta.combat_config.apply
      assert {zuo.attack, zuo.damage, zuo.unarmed_damage, zuo.armor} == {100, 100, 100, 200}

      for {name, room} <- [{"狄修", "dadian"}, {"乐厚", "luyanpubu"}] do
        ap = ss(world, name, room).meta.combat_config.apply
        assert ap.attack == 0 and ap.damage == 0 and ap.armor == 0, "#{name} 不应有 apply"
      end
    end

    @tag songshan: true
    test "apprentice 门控字段与 songshan.h / 四份 LPC attempt_apprentice 一致", %{world: world} do
      shared_denies = %{
        betray_sect_deny: "你当年都已经离开了嵩山派，何必又要回来？",
        betray_times_deny: "我们嵩山派乃名门正派，决不收判师之徒！",
        other_family_deny: "你既然已经有了名师指点，不好好学习，来我们嵩山派作甚？"
      }

      for {name, room, min_shen, no_min_shen, max_shen, exp, order, skills, accept} <- [
            {"狄修", "dadian", 0, false, nil, 0, [], %{}, "既然如此，那你以后就跟着我吧。"},
            {"费彬", "chaotian", 30_000, false, nil, 200_000, ["songshan-jian", "songshan-xinfa"],
             %{"songshan-jian" => 120, "songshan-xinfa" => 100},
             "孺子可教，孺子可教。今日我就收下你吧。你以后定要勤练武，多行善，扬我嵩山派雄风。"},
            {"乐厚", "luyanpubu", 3_000, false, nil, 22_000, ["songshan-jian", "force"],
             %{"songshan-jian" => 40, "force" => 80}, "我收下你便是，日后将我嵩山发扬光大。"},
            {"左冷禅", "fengchantai", 0, true, -30_000, 360_000, ["songshan-jian", "songshan-xinfa"],
             %{"songshan-jian" => 160, "songshan-xinfa" => 160},
             "孺子可教，孺子可教。今日我就收下你吧。你以后定要勤练武，扬我嵩山派雄风。"}
          ] do
        g = ss(world, name, room).meta.apprentice

        assert g.min_shen == min_shen, "#{name} min_shen"
        assert g.no_min_shen == no_min_shen, "#{name} no_min_shen"
        assert g.max_shen == max_shen, "#{name} max_shen"
        assert g.min_exp == exp, "#{name} min_exp"
        assert g.recruit_skill_order == order, "#{name} recruit_skill_order"
        assert g.min_skills == skills, "#{name} min_skills"
        assert g.accept_msg == accept, "#{name} accept_msg"

        for {field, text} <- shared_denies do
          assert Map.get(g, field) == text, "#{name} #{field}"
        end
      end

      # 逐字门控文案
      assert ss(world, "狄修", "dadian").meta.apprentice.min_shen_deny ==
               "你这人不做好事，我嵩山派可容你不得。"

      assert ss(world, "费彬", "chaotian").meta.apprentice.min_shen_deny ==
               "我嵩山剑派乃是堂堂名门正派，对弟子要求严格。你在这侠义与德行方面是否还做得不够？"

      assert ss(world, "乐厚", "luyanpubu").meta.apprentice.min_shen_deny ==
               "你非侠义之辈，岂能入我嵩山剑派？"

      assert ss(world, "左冷禅", "fengchantai").meta.apprentice.max_shen_deny ==
               "我最看不惯你们这些侠义之士，你还是请回吧！"
    end

    @tag songshan: true
    test "左冷禅 5 门绝招 + 残阳宝剑 give_item 字段（verbatim masterd.c）", %{world: world} do
      zuo = ss(world, "左冷禅", "fengchantai")
      i = zuo.meta.inquiries

      for {key, perform, skill, gx, shen, improve} <- [
            {"踏雪无痕", "hanbing-zhang/hen", "hanbing-zhang", 550, -32_000,
             ["hanbing-zhang", "parry", "strike", "martial-cognize"]},
            {"极天寒掌", "hanbing-zhang/han", "hanbing-zhang", 750, -48_000,
             ["hanbing-zhang", "parry", "strike", "martial-cognize"]},
            {"神光再现", "poyang-jian/xian", "poyang-jian", 650, -54_000,
             ["poyang-jian", "parry", "sword", "martial-cognize"]},
            {"天外玉龙", "poyang-jian/long", "poyang-jian", 900, -72_000,
             ["poyang-jian", "parry", "sword", "martial-cognize"]},
            {"寒冰真气", "hanbing-zhenqi/freezing", "hanbing-zhenqi", 1500, -93_000,
             ["hanbing-zhenqi", "force", "martial-cognize"]}
          ] do
        cfg = i[key]
        assert is_map(cfg), "#{key} 应为 map"
        assert cfg["kind"] == "sect_master_grant", "#{key} kind"
        assert cfg["perform_id"] == perform, "#{key} perform_id"
        assert cfg["skill"] == skill, "#{key} skill"
        assert cfg["gate_order"] == "lpc_masterd", "#{key} gate_order"
        assert cfg["min_gongxian"] == gx and cfg["cost_gongxian"] == gx, "#{key} gongxian"
        assert cfg["max_shen"] == shen, "#{key} max_shen"
        assert cfg["improve_skills"] == improve, "#{key} improve_skills"
        assert cfg["family_deny"] == "大侠与我嵩山派素无渊源，不知此话从何说起。"
      end

      sword = i["残阳宝剑"]

      assert sword["kind"] == "give_item"
      assert sword["item"] == "clone_lib:canyang"
      assert sword["match"] == "canyang"
      assert sword["unique"] in [true, "true"]
      assert sword["family"] == "嵩山派"
      assert sword["master_id"] in [true, "true"]
      assert sword["max_shen"] == -20_000

      # give_item 的 min_skill_levels 键在 loader 中不做 `_`→`-` 归一（handler 双查兜底）
      assert sword["min_skill_levels"] == %{"songshan_jian" => 120}
      assert sword["family_deny"] == "与我嵩山派素无渊源，不知此话从何说起。"
      assert sword["master_deny"] == "只有我的弟子才配使用残阳宝剑，你还是走吧。"
      assert sword["max_shen_deny"] == "哼！像你这样的心慈手软之辈，就算拿着残阳宝剑也是无用。"
      assert sword["min_skill_deny"] == "你的嵩山剑法火候未到，就算拿着残阳宝剑也没用。"
      assert sword["already"] == "那柄残阳宝剑不就是你拿着在用么，怎么反倒找我来了？"
      assert sword["success"] == "既然这样，那这柄残阳宝剑你就暂时拿去吧。"

      for key <- ["历练", "历炼", "锻炼"] do
        cfg = i[key]
        assert cfg["kind"] == "quest_lilian"
        assert cfg["family"] == "嵩山派"
        assert cfg["npc_shen_type"] == -1
        assert cfg["min_combat_exp"] == 50_000
        assert cfg["min_score"] == 100
      end
    end

    @tag songshan: true
    test "门控联验：狄修千斤锤过门 / 非同门拒绝", %{world: world} do
      cfg = inquiry(ss(world, "狄修", "dadian"), "千斤锤")
      stats = %{family: "嵩山派"}

      player =
        disciple(%{
          skills: %{"songshan-quan" => 30, "force" => 30},
          gongxian: 60,
          shen: 2000,
          family: "嵩山派"
        })

      assert {:ok, "songshan-quan/chui", 60} = SectMaster.inquiry_grant(player, stats, cfg)

      outsider =
        disciple(%{
          skills: %{"songshan-quan" => 30, "force" => 30},
          gongxian: 60,
          shen: 2000,
          family: "少林派"
        })

      assert {:error, "大侠与我嵩山派素无渊源，不知此话从何说起。"} = SectMaster.inquiry_grant(outsider, stats, cfg)
    end

    @tag songshan: true
    test "门控联验：左冷禅负侠义门（踏雪无痕 shen <= -32000）", %{world: world} do
      cfg = inquiry(ss(world, "左冷禅", "fengchantai"), "踏雪无痕")
      stats = %{family: "嵩山派"}

      qualified =
        disciple(%{
          skills: %{"hanbing-zhang" => 100, "force" => 160},
          gongxian: 550,
          shen: -33_000,
          family: "嵩山派"
        })

      assert {:ok, "hanbing-zhang/hen", 550} = SectMaster.inquiry_grant(qualified, stats, cfg)

      softhearted = %{qualified | shen: -31_999}

      assert {:error, "哼！像你这样的心慈手软之辈，又能干成什么大事？"} =
               SectMaster.inquiry_grant(softhearted, stats, cfg)
    end
  end
end
