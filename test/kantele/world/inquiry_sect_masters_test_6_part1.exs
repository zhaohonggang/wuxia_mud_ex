defmodule Kantele.World.InquirySectMastersTest6_part1 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_6.exs 的第 1 个 describe，避免单文件过大导致容器 OOM。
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

  describe "恒山派 UCL 数据回填（Task #859）" do
    defp hn(world, name, room) do
      npc = npc(world, name, room)
      assert npc, "#{name} 应随世界加载（#{room}）"
      npc
    end

    test "5 名 henshan NPC 的 teach/no_teach/apprentice 与 LPC 一致", %{world: world} do
      # 元组：NPC / 房间 / teach_skills 项数 / no_teach 项数 / shen / exp / min_skills
      for {name, room, skills, no_teach_count, shen, exp, min_skills} <- [
            {"刘正风", "hengyang:furongfeng", 21, 2, 30_000, 200_000,
             %{"henshan-jian" => 120, "force" => 150}},
            {"鲁连荣", "hengyang:tianzhu", 15, 1, 5_000, 50_000,
             %{"henshan-jian" => 50, "force" => 100}},
            {"米为义", "hengyang:zhurongdian", 13, 0, 0, 0, %{}},
            {"莫大", "hengyang:zhurongfeng", 21, 0, 40_000, 300_000,
             %{"henshan-jian" => 120, "force" => 180}},
            {"向大年", "hengyang:zigai", 14, 0, 2_000, 20_000,
             %{"henshan-jian" => 30, "force" => 80}}
          ] do
        npc = hn(world, name, room)
        teach = npc.meta.teach
        gate = npc.meta.apprentice

        assert teach, "#{name} 应有 teach"
        assert teach.family == "衡山派"

        assert map_size(teach.teach_skills) == skills,
               "#{name} teach_skills 应为 #{skills}，实际 #{map_size(teach.teach_skills)}"

        assert length(teach.no_teach) == no_teach_count, "#{name} no_teach"
        assert gate, "#{name} 应有 apprentice"
        assert gate.family == "衡山派"
        assert gate.permit_recruit == true
        assert gate.betray_sect_deny == "你当年都已经离开了衡山派，何必又要回来？"
        assert gate.betray_times_deny == "我们衡山派乃名门正派，决不收判师之徒！"
        assert gate.other_family_deny == "你既然已经有了名师指点，不好好学习，来我们衡山派作甚？"
        assert gate.min_shen == shen
        assert gate.min_exp == exp
        assert gate.min_skills == min_skills
      end

      # 逐字 no_teach（刘正风两项、鲁连荣一项）
      liu = hn(world, "刘正风", "hengyang:furongfeng")
      assert "liuyun-zhang" in liu.meta.teach.no_teach
      assert "shilin-jian" in liu.meta.teach.no_teach

      assert liu.meta.teach.no_teach_deny["liuyun-zhang"] ==
               "这流云掌向来只由掌门人亲授，你还是找我师兄传授吧！"

      lu = hn(world, "鲁连荣", "hengyang:tianzhu")
      assert lu.meta.teach.no_teach == ["zhenyue-jue"]

      assert lu.meta.teach.no_teach_deny["zhenyue-jue"] ==
               "这门内功我也是刚练不久，生疏得紧。"

      # Task #860：有序收徒技能链（henshan-jian 先于 force）
      assert liu.meta.apprentice.recruit_skill_order == ["henshan-jian", "force"]
      assert liu.meta.apprentice.min_skills_deny["henshan-jian"] =~ "最为重视剑法"
      assert liu.meta.apprentice.min_skills_deny["force"] =~ "内功却是御剑之本"

      # 米为义的 master_id 门（LPC mi.c:78-82）
      mi = hn(world, "米为义", "hengyang:zhurongdian")
      assert mi.meta.apprentice.reject_master_name == "xiang danian"

      assert mi.meta.apprentice.reject_master_name_deny ==
               "你既已拜我向师兄为师，我也不便收你为徒。"

      assert mi.meta.apprentice.min_shen_deny == "你这人不做好事，我衡山派可容你不得。"
    end

    test "5 名 henshan NPC combat 块完整（防回填误删战斗属性）", %{world: world} do
      for {name, room, exp, neili, qi, jing} <- [
            {"刘正风", "hengyang:furongfeng", 1_800_000, 4000, 4500, 2000},
            {"鲁连荣", "hengyang:tianzhu", 800_000, 3000, 2800, 1800},
            {"米为义", "hengyang:zhurongdian", 200_000, 1400, 3000, 2000},
            {"莫大", "hengyang:zhurongfeng", 3_000_000, 5000, 5000, 3000},
            {"向大年", "hengyang:zigai", 600_000, 2000, 1800, 1200}
          ] do
        npc = hn(world, name, room)
        assert npc.meta.stats.combat_exp == exp, "#{name} combat_exp"
        assert npc.meta.vitals.max_neili == neili, "#{name} max_neili"
        assert npc.meta.vitals.max_qi == qi, "#{name} max_qi"
        assert npc.meta.vitals.max_jing == jing, "#{name} max_jing"
      end
    end

    # #865：恒山派 coagents/guarder/战斗闲聊（chat_chance_combat / chat_msg_combat / combat.apply）
    test "henshan 三 NPC 战斗闲聊与临时属性（#865）", %{world: world} do
      for {name, room, chance, msgs, damage, unarmed_damage, armor} <- [
            {"刘正风", "hengyang:furongfeng", 120,
             ["sword.luo", "strike.pai", "strike.ying", "recover", "powerup"], 100, 100, 200},
            {"米为义", "hengyang:zhurongdian", 120, ["sword.huan", "cuff.riyue", "recover"], 100,
             100, 200},
            {"莫大", "hengyang:zhurongfeng", 120,
             ["sword.luo", "strike.pai", "strike.die", "recover", "powerup"], 100, 100, 200}
          ] do
        npc = hn(world, name, room)
        assert npc.meta.chat_chance_combat == chance, "#{name} chat_chance_combat"
        assert npc.meta.chat_msg_combat == msgs, "#{name} chat_msg_combat"
        temp = npc.meta.combat.temp
        assert Map.get(temp, :damage) == damage, "#{name} apply/damage"
        assert Map.get(temp, :unarmed_damage) == unarmed_damage, "#{name} apply/unarmed_damage"
        assert Map.get(temp, :armor) == armor, "#{name} apply/armor"
      end
    end

    test "10 条 sect_master_grant：perform_id / 门控字段 / masterd 逐字文案", %{world: world} do
      # 元组：NPC / 房间 / 键 / perform_id / 必修技能 / 技能等级 /
      #       force / dodge / neili / 贡献 / shen / improve
      for {name, room, key, perform, skill, lv, force, dodge, neili, gx, shen, improve} <- [
            {"刘正风", "hengyang:furongfeng", "乱剑覆花", "furong-jian/luan", "furong-jian", 100, 140,
             140, 1600, 300, 20_000,
             ["sword", "sword", "furong-jian", "furong-jian", "martial-cognize"]},
            {"刘正风", "hengyang:furongfeng", "一剑落九雁", "luoyan-jian/luo", "luoyan-jian", 150, 220,
             220, 2800, 1500, 50_000,
             ["sword", "sword", "luoyan-jian", "luoyan-jian", "martial-cognize"]},
            {"鲁连荣", "hengyang:tianzhu", "幻剑式", "henshan-jian/huan", "henshan-jian", 60, 80, nil,
             nil, 50, 2_000,
             ["sword", "sword", "henshan-jian", "henshan-jian", "martial-cognize"]},
            {"鲁连荣", "hengyang:tianzhu", "烟云锁身", "tianzhu-jian/suo", "tianzhu-jian", 120, 150, 150,
             nil, 300, 20_000,
             ["sword", "sword", "tianzhu-jian", "tianzhu-jian", "martial-cognize"]},
            {"米为义", "hengyang:zhurongdian", "青天揽日月", "henshan-quan/lan", "henshan-quan", 60, 80,
             nil, nil, 50, 2_000,
             ["cuff", "cuff", "henshan-quan", "henshan-quan", "martial-cognize"]},
            {"莫大", "hengyang:zhurongfeng", "紫盖回翔", "zigai-jian/hui", "zigai-jian", 120, 150, 120,
             nil, 200, 15_000, ["sword", "sword", "zigai-jian", "zigai-jian", "martial-cognize"]},
            {"莫大", "hengyang:zhurongfeng", "落英纷飞", "shilin-jian/luo", "shilin-jian", 120, 180,
             nil, nil, 500, 50_000,
             ["sword", "sword", "shilin-jian", "shilin-jian", "martial-cognize"]},
            {"莫大", "hengyang:zhurongfeng", "流云叠影", "liuyun-zhang/die", "liuyun-zhang", 100, nil,
             150, nil, 300, 50_000,
             ["strike", "strike", "liuyun-zhang", "liuyun-zhang", "martial-cognize"]},
            {"莫大", "hengyang:zhurongfeng", "排山倒海", "liuyun-zhang/pai", "liuyun-zhang", 140, 180,
             nil, nil, 600, 50_000,
             ["strike", "strike", "liuyun-zhang", "liuyun-zhang", "martial-cognize"]},
            {"向大年", "hengyang:zigai", "峰连碧罗", "biluo-zhang/lian", "biluo-zhang", 100, 120, nil,
             nil, 200, 5_000,
             ["strike", "strike", "biluo-zhang", "biluo-zhang", "martial-cognize"]}
          ] do
        cfg = inquiry(hn(world, name, room), key)

        assert cfg, "#{name} 应能回答「#{key}」"
        assert cfg["kind"] == "sect_master_grant"
        assert cfg["perform_id"] == perform
        assert cfg["skill"] == skill
        assert cfg["family"] == "衡山派"
        assert cfg["gate_order"] == "lpc_masterd", "#{key} 须走 masterd.c 顺序"
        assert cfg["min_gongxian"] == gx
        assert cfg["cost_gongxian"] == gx
        assert cfg["min_shen"] == shen
        assert cfg["min_levels"] == %{skill => lv}
        assert cfg["level_order"] == [skill]
        assert is_binary(cfg["level_deny"][skill])
        assert cfg["improve_skills"] == improve
        assert cfg["maxed"] == "这招你不是已经会了么，还缠着我做甚？"
        assert cfg["family_deny"] == "大侠与我衡山派素无渊源，不知此话从何说起。"
        assert cfg["shen_deny"] == "你目前所做的侠义正事不够，这招暂时还不能传你。"
        assert cfg["gongxian_deny"] == "你为衡山派作出的贡献不够，这招暂时还不能传你。"
        assert cfg["learned"] == "你学会了「#{key}」。"

        if force do
          assert cfg["min_force"] == force
          assert cfg["force_deny"] == "你目前的内功火候不足，下去练练再来吧。"
        else
          refute Map.has_key?(cfg, "min_force")
        end

        if dodge do
          assert cfg["min_dodge"] == dodge
          assert cfg["dodge_deny"] == "你目前的轻功火候不足，下去练练再来吧。"
        else
          refute Map.has_key?(cfg, "min_dodge")
        end

        if neili do
          assert cfg["min_max_neili"] == neili
          assert cfg["max_neili_deny"] == "你现在的内力修为不足，修炼高点再来吧。"
        else
          refute Map.has_key?(cfg, "min_max_neili")
        end
      end

      # LPC 明写 msg1 的 4 条；其余 6 条是 masterd.c 的随机四段（GAP #866）
      for {name, room, key} <- [
            {"刘正风", "hengyang:furongfeng", "乱剑覆花"},
            {"鲁连荣", "hengyang:tianzhu", "幻剑式"},
            {"莫大", "hengyang:zhurongfeng", "流云叠影"},
            {"莫大", "hengyang:zhurongfeng", "排山倒海"}
          ] do
        assert inquiry(hn(world, name, room), key)["msg_one"] =~ "$N",
               "#{key} 须保留 LPC msg1 演示文案"
      end

      assert inquiry(hn(world, "莫大", "hengyang:zhurongfeng"), "落英纷飞")["msg_one"] == nil

      assert inquiry(hn(world, "鲁连荣", "hengyang:tianzhu"), "幻剑式")["skill_deny"] ==
               "你连衡山剑法都未曾学过，何谈绝招可言？"

      assert inquiry(hn(world, "向大年", "hengyang:zigai"), "峰连碧罗")["skill_deny"] ==
               "你连碧罗掌法都未曾学过，何谈绝招可言？"
    end

    test "状态类问询 GAP 标记已回填，无 unimplemented 占位", %{world: world} do
      mo = hn(world, "莫大", "hengyang:zhurongfeng")

      # #863/#864 已实现，inquiries 应为完整 config map，不再是 GAP 字符串
      for key <- ["历练", "历炼", "锻炼", "镇岳尚方"] do
        assert is_map(mo.meta.inquiries[key]), "#{key} 须为已实现的 inquiry config"
      end

      for {name, room} <- [
            {"刘正风", "hengyang:furongfeng"},
            {"鲁连荣", "hengyang:tianzhu"},
            {"米为义", "hengyang:zhurongdian"},
            {"莫大", "hengyang:zhurongfeng"},
            {"向大年", "hengyang:zigai"}
          ] do
        npc = hn(world, name, room)

        if is_map(npc.meta.inquiries) do
          refute Enum.any?(npc.meta.inquiries, fn {_k, v} ->
                   is_binary(v) and String.contains?(v, "unimplemented")
                 end),
                 "#{name} 仍有未实现问询占位"
        end
      end
    end

    test "门控联验：「乱剑覆花」按 masterd 顺序 shen → gx → 技能 → 力 → 轻功 → 内力", %{
      world: world
    } do
      npc = hn(world, "刘正风", "hengyang:furongfeng")
      cfg = inquiry(npc, "乱剑覆花")

      base =
        disciple(%{
          family: "衡山派",
          gongxian: 300,
          shen: 20_000,
          max_neili: 1600,
          skills: %{"furong-jian" => 100, "force" => 140, "dodge" => 140}
        })

      assert {:ok, "furong-jian/luan", 300} = SectMaster.inquiry_grant(base, npc_stats(npc), cfg)

      known = %{base | performs: MapSet.new(["furong-jian/luan"])}
      assert {:error, text} = SectMaster.inquiry_grant(known, npc_stats(npc), cfg)
      assert text =~ "还缠着我做甚"

      outsider = %{base | family: "武当派"}
      assert {:error, text} = SectMaster.inquiry_grant(outsider, npc_stats(npc), cfg)
      assert text =~ "素无渊源"

      # shen 门早于贡献门（同时失败时先报侠义文案）
      low_shen = %{base | shen: 19_999, gongxian: 0}
      assert {:error, text} = SectMaster.inquiry_grant(low_shen, npc_stats(npc), cfg)
      assert text =~ "侠义正事不够"

      low_gx = %{base | gongxian: 299}
      assert {:error, text} = SectMaster.inquiry_grant(low_gx, npc_stats(npc), cfg)
      assert text =~ "贡献不够"

      no_skill = %{base | skills: %{}}
      assert {:error, text} = SectMaster.inquiry_grant(no_skill, npc_stats(npc), cfg)
      assert text =~ "你连芙蓉剑法都未曾学过"

      low_skill = %{base | skills: %{"furong-jian" => 99, "force" => 140, "dodge" => 140}}
      assert {:error, text} = SectMaster.inquiry_grant(low_skill, npc_stats(npc), cfg)
      assert text =~ "了解还不够"

      low_force = %{base | skills: %{"furong-jian" => 100, "force" => 139, "dodge" => 140}}
      assert {:error, text} = SectMaster.inquiry_grant(low_force, npc_stats(npc), cfg)
      assert text =~ "内功火候不足"

      low_dodge = %{base | skills: %{"furong-jian" => 100, "force" => 140, "dodge" => 139}}
      assert {:error, text} = SectMaster.inquiry_grant(low_dodge, npc_stats(npc), cfg)
      assert text =~ "轻功火候不足"

      low_neili = %{base | max_neili: 1599}
      assert {:error, text} = SectMaster.inquiry_grant(low_neili, npc_stats(npc), cfg)
      assert text =~ "内力修为不足"
    end

    test "收徒门：henshan-jian 先于 force（有序链），米为义拒向大年弟子", %{world: world} do
      liu = hn(world, "刘正风", "hengyang:furongfeng").meta.apprentice

      student = %{
        meta: %{
          family: %{name: "衡山派"},
          stats: %{
            shen: 30_000,
            combat_exp: 200_000,
            skills: %{"henshan-jian" => 120, "force" => 150}
          }
        }
      }

      assert :ok = SectMaster.recruit_gate?(nil, student, liu)

      # 两项技能同时不足：必须先报「重视剑法」，验证 recruit_skill_order 生效
      both_low = put_in(student, [:meta, :stats, :skills], %{"henshan-jian" => 119, "force" => 0})
      assert {:error, reason} = SectMaster.recruit_gate?(nil, both_low, liu)
      assert reason =~ "最为重视剑法"

      low_force =
        put_in(student, [:meta, :stats, :skills], %{"henshan-jian" => 120, "force" => 149})

      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_force, liu)
      assert reason =~ "内功却是御剑之本"

      low_exp = put_in(student, [:meta, :stats, :combat_exp], 199_999)
      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_exp, liu)
      assert reason =~ "经验尚浅"

      low_shen = put_in(student, [:meta, :stats, :shen], 29_999)
      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_shen, liu)
      assert reason =~ "名门正派"

      mi = hn(world, "米为义", "hengyang:zhurongdian").meta.apprentice

      xiang_student = %{
        meta: %{
          family: %{name: "衡山派", master_name: "xiang danian"},
          stats: %{shen: 100, combat_exp: 0, skills: %{}}
        }
      }

      assert {:error, reason} = SectMaster.recruit_gate?(nil, xiang_student, mi)
      assert reason =~ "拜我向师兄为师"
    end
  end
end
