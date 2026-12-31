defmodule Kantele.World.InquirySectMastersTest6 do
  @moduledoc """
  P5-4at：门派师父 `ask_skillN` 绝招问询的数据回填 + 门控联验。

  覆盖 5 个 NPC（LPC `kungfu/class/**` 的 ask_skill 闭包）：
    - heimuya/ren     任我行   5 门（日月神教）
    - kaifeng/wuchen  无尘道长 3 门（红花会）
    - xuedao/baoxiang 宝象     1 门（血刀门）
    - xuedao/shengdi  胜谛     1 门（血刀门）
    - guanwai/pingsi  平四     4 条纯文本问询 + 3 条传送服务（出关/办事/出去 → teleport_service）

  断言分两层：① UCL 数据经 Loader 归一后的门控字段（含 min_levels 的
  `_`→`-` 键归一）；② 用**加载出来的真实配置**喂 `SectMaster.inquiry_grant/3`，
  验证同门派玩家过门 / 差贡献、杀气、内力时各走哪条拒绝文案。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Stats
  alias Kantele.Character.Combat
  alias Kantele.SectMaster
  alias Kantele.World.InquiryHandlers.BornFamilyReply
  alias Kantele.World.Loader
  alias Kantele.World.Zone
  alias Kantele.World.NpcInit

  setup_all do
    %{world: Kantele.World.Loader.load()}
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

  describe "梅庄 UCL 数据回填（Task #870）" do
    defp mz(world, name, room) do
      npc = npc(world, name, "meizhuang:#{room}")
      assert npc, "#{name} 应随世界加载（meizhuang:#{room}）"
      npc
    end

    # 收徒门控的玩家宿主：镜像 sect_master.recruit_gate?/3 读取的
    # meta.family(name/master_name) + meta.stats(shen/combat_exp/skills)。
    defp student(opts) do
      family = %{}
      family = if opts[:family], do: Map.put(family, :name, opts[:family]), else: family

      family =
        if opts[:master_name],
          do: Map.put(family, :master_name, opts[:master_name]),
          else: family

      %{
        meta: %{
          family: family,
          stats: %{
            shen: opts[:shen] || 0,
            combat_exp: opts[:exp] || 0,
            skills: opts[:skills] || %{}
          }
        }
      }
    end

    test "5 名梅庄 NPC 的 teach/no_teach 与 LPC set_skill 一致", %{world: world} do
      # 元组：NPC / 房间 / teach_skills 项数 / no_teach 技能列表
      for {name, room, skills, no_teach} <- [
            {"丹青生", "huashi", 16, []},
            {"丁坚", "keting", 11, []},
            {"黑白子", "houting", 17, []},
            {"黄钟公", "xiaowu", 20, ["longzhua-gong"]},
            {"秃笔翁", "shushi", 13, []}
          ] do
        npc = mz(world, name, room)
        teach = npc.meta.teach

        assert teach, "#{name} 应有 teach"
        assert teach.family == "梅庄"

        assert map_size(teach.teach_skills) == skills,
               "#{name} teach_skills 应为 #{skills}，实际 #{map_size(teach.teach_skills)}"

        assert Enum.sort(teach.no_teach) == Enum.sort(no_teach), "#{name} no_teach"
      end

      # 黄钟公龙爪功逐字拒教（LPC huang.c:69）；不得同时出现在 teach_skills
      huang = mz(world, "黄钟公", "xiaowu")

      refute Map.has_key?(huang.meta.teach.teach_skills, "longzhua-gong"),
             "龙爪功只能出现在 no_teach，不得同时可教"

      assert huang.meta.teach.no_teach_deny["longzhua-gong"] ==
               "龙爪功乃昔日方证大师所授的少林绝学，老夫略之一二，并不授教。"
    end

    test "5 名梅庄 NPC combat 块完整（防回填误删战斗属性）", %{world: world} do
      for {name, room, exp, neili, qi, jing} <- [
            {"丹青生", "huashi", 1_000_000, 4000, 3500, 3000},
            {"丁坚", "keting", 500_000, 3500, 3000, 2700},
            {"黑白子", "houting", 2_500_000, 5500, 5000, 4500},
            {"黄钟公", "xiaowu", 2_500_000, 6000, 6000, 5000},
            {"秃笔翁", "shushi", 2_000_000, 5000, 4500, 4000}
          ] do
        npc = mz(world, name, room)
        assert npc.meta.stats.combat_exp == exp, "#{name} combat_exp"
        assert npc.meta.vitals.max_neili == neili, "#{name} max_neili"
        assert npc.meta.vitals.max_qi == qi, "#{name} max_qi"
        assert npc.meta.vitals.max_jing == jing, "#{name} max_jing"
      end
    end

    test "5 名梅庄 NPC 的 apprentice 门控字段与 meizhuang.h 一致", %{world: world} do
      for {name, room, exp, shen, max_shen, no_min_shen, min_skills, order, any_skills} <- [
            {"丹青生", "huashi", 50_000, 0, nil, true, %{}, [],
             %{"wuzheng-xinfa" => 80, "xuantian-wujigong" => 80}},
            {"丁坚", "keting", 0, -1000, 1000, false, %{}, [], %{}},
            {"黑白子", "houting", 200_000, 0, nil, true, %{"force" => 120}, ["force"], %{}},
            {"黄钟公", "xiaowu", 400_000, 0, nil, true,
             %{"force" => 180, "sword" => 100, "unarmed" => 100}, ["force", "sword", "unarmed"],
             %{}},
            {"秃笔翁", "shushi", 50_000, 0, nil, true, %{}, [],
             %{"wuzheng-xinfa" => 80, "xuantian-wujigong" => 80}}
          ] do
        gate = mz(world, name, room).meta.apprentice

        assert gate, "#{name} 应有 apprentice"
        assert gate.family == "梅庄"
        assert gate.permit_recruit == true
        assert gate.gate_order == "lpc_meizhuang", "#{name} 须走 meizhuang.h 顺序"
        assert gate.betray_sect_deny == "你当年既然已经离开本庄，现在何必又要回来？"
        assert gate.betray_times_deny == "我梅庄虽小，但是也不会接纳你这样的背信弃义之徒！"
        assert gate.other_family_deny == "你既然已经有了名师指点，还来我们梅庄干嘛？"
        assert gate.min_exp == exp, "#{name} min_exp"
        assert gate.min_shen == shen, "#{name} min_shen"
        assert gate.max_shen == max_shen, "#{name} max_shen"
        assert gate.no_min_shen == no_min_shen, "#{name} no_min_shen"
        assert gate.min_skills == min_skills, "#{name} min_skills"
        assert gate.recruit_skill_order == order, "#{name} recruit_skill_order"
        assert gate.any_min_skills == any_skills, "#{name} any_min_skills"

        # 他派门例外 + move_party 分流字段（全部 5 名一致）
        assert gate.allow_families == ["日月神教"], "#{name} allow_families"
        assert gate.allow_master_name == "东方不败", "#{name} allow_master_name"
        assert gate.defer_family == "日月神教", "#{name} defer_family"
        assert gate.defer_master_name == "东方不败", "#{name} defer_master_name"
        assert gate.defer_mark == "move_party/日月神教--梅庄", "#{name} defer_mark"
        assert is_binary(gate.defer_msg) and gate.defer_msg != "", "#{name} defer_msg"
      end

      # 丁坚双向侠义门逐字
      ding = mz(world, "丁坚", "keting").meta.apprentice
      assert ding.min_shen_deny == "我们孤山梅庄向来不问江湖事，更不会结交名声不好之人。"
      assert ding.max_shen_deny == "我们孤山梅庄向来不问江湖事，也不结交你这样的侠义之士。"

      # 丹青生/秃笔翁「本门内功 OR 门」逐字 + 经验门
      dq = mz(world, "丹青生", "huashi").meta.apprentice
      assert dq.min_exp_deny == "你的江湖经验太浅，还是先多锻炼锻炼再说吧。"
      assert dq.any_min_skills_deny == "你连本门的内功都没学好，我收你做甚？"

      # 黑白子/黄钟公 defer_continue + delete_mark_on_accept + accept_msg
      for {name, room} <- [{"黑白子", "houting"}, {"黄钟公", "xiaowu"}] do
        g = mz(world, name, room).meta.apprentice
        assert g.defer_continue == true, "#{name} defer_continue"
        assert g.delete_mark_on_accept == true, "#{name} delete_mark_on_accept"
        assert g.accept_msg =~ "成为我梅庄中人", "#{name} accept_msg"
      end

      refute mz(world, "丹青生", "huashi").meta.apprentice.defer_continue == true,
             "丹青生不继续考察（return）"
    end

    test "10 条 sect_master_grant：perform_id / 门控 / 有序技能链 / 逐字文案", %{world: world} do
      # 元组：NPC / 房间 / 键 / perform_id / skill / 贡献 / min_levels / level_order
      for {name, room, key, perform, skill, gx, levels, order} <- [
            {"丹青生", "huashi", "醉里乾坤", "pomopima-jian/zui", "pomopima-jian", 300,
             %{"pomopima-jian" => 120, "force" => 150}, ["pomopima-jian", "force"]},
            {"丁坚", "keting", "电光四射", "jidian-jian/dian", "jidian-jian", 50,
             %{"jidian-jian" => 100, "force" => 150}, ["jidian-jian", "force"]},
            {"黑白子", "houting", "冰坚地狱", "xuantian-zhi/bing", "xuantian-zhi", 1500,
             %{"xuantian-wujigong" => 180, "xuantian-zhi" => 180},
             ["xuantian-wujigong", "xuantian-zhi"]},
            {"黑白子", "houting", "射日诀", "fenglei-zifa/she", "fenglei-zifa", 300,
             %{"fenglei-zifa" => 100}, ["fenglei-zifa"]},
            {"黑白子", "houting", "风雷四击", "fenglei-panfa/fenglei", "fenglei-panfa", 1000,
             %{"force" => 200, "fenglei-panfa" => 150}, ["force", "fenglei-panfa"]},
            {"黄钟公", "xiaowu", "七弦无形音", "qixian-wuxingjian/yin", "qixian-wuxingjian", 500,
             %{"force" => 250, "qixian-wuxingjian" => 160, "tanqin-jifa" => 120},
             ["force", "qixian-wuxingjian", "tanqin-jifa"]},
            {"黄钟公", "xiaowu", "七弦连环诛", "qixian-wuxingjian/zhu", "qixian-wuxingjian", 2000,
             %{"force" => 300, "qixian-wuxingjian" => 180, "tanqin-jifa" => 150},
             ["force", "qixian-wuxingjian", "tanqin-jifa"]},
            {"黄钟公", "xiaowu", "七弦黄龙闪", "qixian-wuxingjian/shan", "qixian-wuxingjian", 500,
             %{"force" => 250, "qixian-wuxingjian" => 160, "tanqin-jifa" => 120},
             ["force", "qixian-wuxingjian", "tanqin-jifa"]},
            {"秃笔翁", "shushi", "神笔封穴", "shigu-bifa/feng", "shigu-bifa", 300,
             %{"calligraphy" => 100, "shigu-bifa" => 100, "force" => 150},
             ["calligraphy", "shigu-bifa", "force"]},
            {"秃笔翁", "shushi", "诗意纵横", "shigu-bifa/shiyi", "shigu-bifa", 300,
             %{"calligraphy" => 100, "shigu-bifa" => 100, "force" => 150},
             ["calligraphy", "shigu-bifa", "force"]}
          ] do
        cfg = inquiry(mz(world, name, room), key)

        assert cfg, "#{name} 应能回答「#{key}」"
        assert cfg["kind"] == "sect_master_grant"
        assert cfg["perform_id"] == perform
        assert cfg["skill"] == skill
        assert cfg["family"] == "梅庄"
        assert cfg["gate_order"] == "lpc_meizhuang", "#{key} 须走 meizhuang.h 顺序"
        assert cfg["min_gongxian"] == gx
        assert cfg["cost_gongxian"] == gx
        assert cfg["min_levels"] == levels, "#{key} min_levels"
        assert cfg["level_order"] == order, "#{key} level_order"
        assert cfg["maxed"] == "我已经教过你了，自己下去练，别老是跟我纠缠不休。"
        assert cfg["family_deny"] == "大侠和本教素无瓜葛，何出此言？"
        assert cfg["gongxian_deny"] == "你对本庄所作出的贡献不够，这一招我暂时还不能传你。"
        assert cfg["learned"] =~ "你学会了「#{key}」"
        # meizhuang 无 shen/neili/dex 门（与 masterd 的关键差异）
        refute Map.has_key?(cfg, "min_shen")
        refute Map.has_key?(cfg, "min_max_neili")
        refute Map.has_key?(cfg, "min_force")
        refute Map.has_key?(cfg, "min_dex")
      end

      # 逐字 skill_deny（各庄不同技能）
      for {name, room, key, deny} <- [
            {"丹青生", "huashi", "醉里乾坤", "你连泼墨披麻剑都没学，何谈此言？"},
            {"丁坚", "keting", "电光四射", "你连疾电剑法都没学，何谈此言？"},
            {"黑白子", "houting", "冰坚地狱", "你连玄天指都没学，何谈此言？"},
            {"黑白子", "houting", "射日诀", "你连风雷子法都没学，何谈此言？"},
            {"黑白子", "houting", "风雷四击", "你连风雷盘法都没学，何谈此言？"},
            {"黄钟公", "xiaowu", "七弦无形音", "你连七弦无形剑都没学，何谈此言？"},
            {"秃笔翁", "shushi", "神笔封穴", "你连石鼓打穴笔法都没学，何谈此言？"}
          ] do
        assert inquiry(mz(world, name, room), key)["skill_deny"] == deny
      end

      # improve_skills 抽查（七弦三招一致）
      for key <- ["七弦无形音", "七弦连环诛", "七弦黄龙闪"] do
        assert inquiry(mz(world, "黄钟公", "xiaowu"), key)["improve_skills"] ==
                 ["unarmed", "sword", "force", "qixian-wuxingjian", "martial-cognize"]
      end
    end

    test "4 条 meizhuang_riyue：日月神教访客直授技能配置", %{world: world} do
      # 元组：NPC / 房间 / 直授技能 / 解锁绝招
      for {name, room, skill, unlocks} <- [
            {"丹青生", "huashi", "pomopima-jian", ["pomopima-jian/zui"]},
            {"黑白子", "houting", "fenglei-panfa", ["fenglei-panfa/fenglei"]},
            {"黄钟公", "xiaowu", "qixian-wuxingjian",
             ["qixian-wuxingjian/yin", "qixian-wuxingjian/shan", "qixian-wuxingjian/zhu"]},
            {"秃笔翁", "shushi", "shigu-bifa", ["shigu-bifa/feng", "shigu-bifa/shiyi"]}
          ] do
        cfg = inquiry(mz(world, name, room), "日月神教")

        assert cfg, "#{name} 应能回答「日月神教」"
        assert cfg["kind"] == "meizhuang_riyue"
        assert cfg["skill"] == skill
        assert cfg["family"] == "日月神教"
        assert cfg["granted_level"] == 10
        assert cfg["learn_mark"] == "can_learn/meizhuang"
        assert cfg["unlock_performs"] == unlocks
        # 严格 > 语义（LPC balance / gongxian 双严格大于）
        assert cfg["min_gongxian"] == 10_000
        assert cfg["cost_gongxian"] == 10_000
        assert cfg["min_bank_coins"] == 10_000_000_000
        assert cfg["cost_bank_coins"] == 10_000_000_000
        assert cfg["family_deny"] == "本庄只接待神教人士！"
        assert cfg["maxed"] == "你不是已经会了吗？还来找我干什么！"
        assert cfg["learned"] =~ "你学会了"
        assert cfg["say_teach"] =~ "我就教你"
        assert cfg["say_close"] == "下去好好练习吧。"
      end

      # 丁坚没有 ask_riyue 分支（LPC ding.c 无此函数）
      refute Map.has_key?(mz(world, "丁坚", "keting").meta.inquiries, "日月神教")
    end

    test "riyue_grant/2 门控：非日月神教拒 / 已学拒 / 神教弟子过", %{world: world} do
      cfg = inquiry(mz(world, "丹青生", "huashi"), "日月神教")

      outsider = %{family: "武当派", marks: %{}}
      assert {:error, text} = SectMaster.riyue_grant(outsider, cfg)
      assert text =~ "本庄只接待神教人士"

      member = %{family: "日月神教", marks: %{}}
      assert {:ok, "pomopima-jian", 10} = SectMaster.riyue_grant(member, cfg)

      # 已置 can_learn/meizhuang 标记 → maxed
      learned = %{family: "日月神教", marks: %{"can_learn/meizhuang" => 1}}
      assert {:error, text} = SectMaster.riyue_grant(learned, cfg)
      assert text =~ "你不是已经会了吗"
    end

    test "inquiry_grant 联验：醉里乾坤按 meizhuang 顺序 技能存在 → 贡献 → 有序等级", %{
      world: world
    } do
      npc = mz(world, "丹青生", "huashi")
      cfg = inquiry(npc, "醉里乾坤")

      base =
        disciple(%{
          family: "梅庄",
          gongxian: 300,
          skills: %{"pomopima-jian" => 120, "force" => 150}
        })

      assert {:ok, "pomopima-jian/zui", 300} = SectMaster.inquiry_grant(base, npc_stats(npc), cfg)

      known = %{base | performs: MapSet.new(["pomopima-jian/zui"])}
      assert {:error, text} = SectMaster.inquiry_grant(known, npc_stats(npc), cfg)
      assert text =~ "别老是跟我纠缠不休"

      outsider = %{base | family: "武当派"}
      assert {:error, text} = SectMaster.inquiry_grant(outsider, npc_stats(npc), cfg)
      assert text =~ "素无瓜葛"

      # 技能存在门早于贡献门：都没学时先报「没学泼墨披麻剑」
      no_skill = %{base | gongxian: 0, skills: %{}}
      assert {:error, text} = SectMaster.inquiry_grant(no_skill, npc_stats(npc), cfg)
      assert text =~ "你连泼墨披麻剑都没学"

      # 贡献门早于等级门：技能学会但贡献不足 → 贡献文案
      low_gx = %{base | gongxian: 299}
      assert {:error, text} = SectMaster.inquiry_grant(low_gx, npc_stats(npc), cfg)
      assert text =~ "贡献不够"

      # 贡献够但等级不足 → 有序等级链先报 pomopima-jian
      low_skill = %{base | skills: %{"pomopima-jian" => 119, "force" => 150}}

      assert {:error, text} = SectMaster.inquiry_grant(low_skill, npc_stats(npc), cfg)
      assert text =~ "泼墨披麻剑还练得不到家"

      # pomopima 够但 force 不足 → 报 force
      low_force = %{base | skills: %{"pomopima-jian" => 120, "force" => 149}}

      assert {:error, text} = SectMaster.inquiry_grant(low_force, npc_stats(npc), cfg)
      assert text =~ "内功火候尚不精纯"
    end

    test "收徒门联验：丹青生 defer（不 continue），丁坚双向侠义门，黑白子 defer_continue", %{
      world: world
    } do
      # 丹青生：日月神教/东方不败弟子 → {:defer, msg, mark}（return，不收徒）
      danqing = mz(world, "丹青生", "huashi").meta.apprentice

      dongfang =
        student(%{
          family: "日月神教",
          master_name: "东方不败",
          exp: 999_999,
          skills: %{"wuzheng-xinfa" => 999, "xuantian-wujigong" => 999}
        })

      assert {:defer, msg, "move_party/日月神教--梅庄"} =
               SectMaster.recruit_gate?(nil, dongfang, danqing)

      assert msg =~ "东方教主的弟子"

      # 丹青生：普通无门玩家 → any_min_skills（OR 内功门）不足被拒
      poor = student(%{family: nil, master_name: nil, exp: 60_000, skills: %{"sword" => 100}})

      assert {:error, reason} = SectMaster.recruit_gate?(nil, poor, danqing)
      assert reason =~ "本门的内功都没学好"

      # 丹青生：经验不足先报经验门
      low_exp = student(%{family: nil, master_name: nil, exp: 49_999, skills: %{}})
      assert {:error, reason} = SectMaster.recruit_gate?(nil, low_exp, danqing)
      assert reason =~ "经验太浅"

      # 丁坚：双向侠义门 —— 杀气过高被 max_shen 拒
      ding = mz(world, "丁坚", "keting").meta.apprentice

      too_righteous = student(%{family: nil, master_name: nil, exp: 0, shen: 1001, skills: %{}})

      assert {:error, reason} = SectMaster.recruit_gate?(nil, too_righteous, ding)
      assert reason =~ "不结交你这样的侠义之士"

      # 丁坚：杀气过低被 min_shen 拒
      too_evil = student(%{family: nil, master_name: nil, exp: 0, shen: -1001, skills: %{}})

      assert {:error, reason} = SectMaster.recruit_gate?(nil, too_evil, ding)
      assert reason =~ "不会结交名声不好之人"

      # 丁坚：杀气区间内通过
      ok_ding = student(%{family: nil, master_name: nil, exp: 0, shen: 0, skills: %{}})
      assert :ok = SectMaster.recruit_gate?(nil, ok_ding, ding)

      # 黑白子：defer_continue → 东方不败弟子拿到 ok_with_mark（通过后续门）
      heibai = mz(world, "黑白子", "houting").meta.apprentice

      dongfang2 =
        student(%{
          family: "日月神教",
          master_name: "东方不败",
          exp: 200_000,
          skills: %{"force" => 120}
        })

      assert {:ok_with_mark, _warn, "move_party/日月神教--梅庄"} =
               SectMaster.recruit_gate?(nil, dongfang2, heibai)

      # 黑白子：defer_continue 但内功不足 → error_with_mark（标记仍落盘）
      dongfang_low =
        student(%{
          family: "日月神教",
          master_name: "东方不败",
          exp: 200_000,
          skills: %{"force" => 119}
        })

      assert {:error_with_mark, reason, "move_party/日月神教--梅庄"} =
               SectMaster.recruit_gate?(nil, dongfang_low, heibai)

      # GAP #928：LPC 先说 defer 台词，再因内功不足被拒；两段都要回给玩家。
      assert reason =~ "原来是东方教主的弟子，收你"
      assert reason =~ "内功火候太差"
    end

    test "GAP 标记：物品类问询保留 GAP 编号，无 unimplemented 占位", %{world: world} do
      assert is_map(mz(world, "黑白子", "houting").meta.inquiries["玄铁棋盘"])

      huang = mz(world, "黄钟公", "xiaowu")
      assert is_map(huang.meta.inquiries["白玉瑶琴"])
      assert is_map(huang.meta.inquiries["绿玉洞箫"])

      # 5 名 NPC 均不得残留「裸 unimplemented」占位（未登记 GAP 编号的才是不合格）
      for {name, room} <- [
            {"丹青生", "huashi"},
            {"丁坚", "keting"},
            {"黑白子", "houting"},
            {"黄钟公", "xiaowu"},
            {"秃笔翁", "shushi"}
          ] do
        npc = mz(world, name, room)

        bad =
          Enum.filter(npc.meta.inquiries, fn {_k, v} ->
            is_binary(v) and String.contains?(v, "unimplemented") and
              not String.contains?(v, "GAP #")
          end)

        assert bad == [], "#{name} 有裸 unimplemented 占位（未登记 GAP）: #{inspect(bad)}"
      end
    end

    # ---- #866：sect_master_grant 无 msg_one 时走 masterd random(4) 默认演示文案 ----

    test "#866 一剑落九雁 无 msg_one，应走 default 演示文案路径", %{world: world} do
      liu = npc(world, "刘正风", "hengyang:furongfeng")
      assert liu, "刘正风应随世界加载"

      cfg = inquiry(liu, "一剑落九雁")
      assert cfg, "刘正风应能回答「一剑落九雁」"
      assert cfg["kind"] == "sect_master_grant"
      assert cfg["skill"] == "luoyan-jian"
      assert is_nil(cfg["msg_one"]), "一剑落九雁无 msg_one，应走 random(4) 默认演示文案"

      # 乱剑覆花 有 msg_one，不受影响
      luan_cfg = inquiry(liu, "乱剑覆花")

      assert is_binary(luan_cfg["msg_one"]) and byte_size(luan_cfg["msg_one"]) > 0,
             "乱剑覆花有私定 msg_one"
    end

    # ---- #867：刘正风 startroom + init() 吹曲/叹息 ----

    test "#867 刘正风 startroom 已解析", %{world: world} do
      liu = npc(world, "刘正风", "hengyang:furongfeng")
      assert liu, "刘正风应随世界加载"
      assert liu.meta.startroom == "hengyang:furongfeng"
    end

    test "#867 刘正风 init()：在 startroom 且未战斗 → 吹笑傲江湖", %{world: world} do
      liu = npc(world, "刘正风", "hengyang:furongfeng")
      assert liu

      result = NpcInit.init(liu, %{})
      assert match?({:vision, _}, result), "在 startroom 且未战斗应返回 {:vision, text}"
      assert elem(result, 1) =~ "笑傲江湖", "应播报吹《笑傲江湖》"
    end

    test "#867 刘正风 init()：在战斗中 → :skip", %{world: world} do
      liu = npc(world, "刘正风", "hengyang:furongfeng")
      assert liu

      fighting_liu = %{
        liu
        | meta: %{liu.meta | combat: %Combat{enemies: [%{id: "player:1"}]}}
      }

      result = NpcInit.init(fighting_liu, %{})
      assert result == :skip, "战斗中应返回 :skip"
    end

    test "#867 刘正风 init()：不在 startroom 且未战斗 → 叹息", %{world: world} do
      liu = npc(world, "刘正风", "hengyang:furongfeng")
      assert liu

      # 把 room_id 改成非 startroom 的房间
      away_liu = %{liu | room_id: "hengyang:tianzhu"}
      result = NpcInit.init(away_liu, %{})
      assert match?({:vision, _}, result)
      assert elem(result, 1) =~ "叹了口气", "不在 startroom 时应播报叹息"
    end
  end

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

  describe "桃花岛 UCL 数据回填（Task #903）" do
    defp tao(world, name, room_id) do
      character = npc(world, name, room_id)
      assert character, "#{name} 应随世界加载（#{room_id}）"
      character
    end

    defp grant_count(character) do
      Enum.count(character.meta.inquiries || %{}, fn {_key, value} ->
        is_map(value) and Map.get(value, "kind") == "sect_master_grant"
      end)
    end

    defp tao_student(opts) do
      %{
        meta: %{
          stats: %{
            shen: Keyword.get(opts, :shen, 0),
            combat_exp: Keyword.get(opts, :exp, 0),
            int: Keyword.get(opts, :int, 30)
          },
          marks: Keyword.get(opts, :marks, %{}),
          env: %{},
          family: Keyword.get(opts, :family),
          vitals: %{max_neili: 0}
        }
      }
    end

    defp tao_player(overrides) do
      %{
        family: "桃花岛",
        skills: %{},
        gongxian: 0,
        shen: 0,
        marks: %{},
        max_neili: 0,
        performs: MapSet.new()
      }
      |> Map.merge(overrides)
    end

    @tag taohua: true
    test "7 名桃花岛 NPC：teach / grants / chat / apply / 战斗属性零误删", %{world: world} do
      rows = [
        {"陈玄风", "huanghe:shidong", nil, 0, 2_000_000, 16_000},
        {"冯默风", "taohua:tao_in", 14, 1, 800_000, 4_500},
        {"黄药师", "taohua:dating", 34, 13, 4_000_000, 7_000},
        {"陆乘风", "guiyun:shufang", 16, 2, 1_000_000, 5_000},
        {"梅超风", "huanghe:shidong", nil, 1, 1_800_000, 5_000},
        {"曲灵风", "taohua:shufang", 14, 1, 1_000_000, 5_000},
        {"黄蓉", "xiangyang:guofuhuayuan", 27, 0, 3_000_000, 5_500}
      ]

      for {name, room, skill_count, grants, exp, neili} <- rows do
        character = tao(world, name, room)

        assert character.meta.chat_chance_combat == 120, "#{name} chat_chance_combat"
        assert character.meta.chat_msg_combat != [], "#{name} chat_msg_combat"
        assert grant_count(character) == grants, "#{name} grants"

        assert character.meta.stats.combat_exp == exp, "#{name} combat_exp"
        assert character.meta.vitals.max_neili == neili, "#{name} max_neili"

        if is_integer(skill_count) do
          assert character.meta.teach.family == "桃花岛", "#{name} teach.family"

          assert map_size(character.meta.teach.teach_skills) == skill_count,
                 "#{name} teach_skills 应为 #{skill_count}"

          for {skill, conf} <- character.meta.teach.teach_skills do
            assert is_integer(conf.max) and conf.max > 0,
                   "#{name}/#{skill} 的 max 被 loader 归零（UCL 必须写 { max = N gongxian = 0 }）"

            assert conf.gongxian == 0, "#{name}/#{skill} gongxian"
          end
        end
      end

      feng = tao(world, "冯默风", "taohua:tao_in").meta.teach.teach_skills
      assert feng["force"] == %{max: 180, gongxian: 0}
      assert feng["luoying-xinfa"] == %{max: 180, gongxian: 0}
      assert feng["canglang-zhi"] == %{max: 140, gongxian: 0}

      huang = tao(world, "黄药师", "taohua:dating").meta.teach.teach_skills
      assert huang["bibo-shengong"] == %{max: 340, gongxian: 0}
      assert huang["qimen-wuxing"] == %{max: 350, gongxian: 0}
      assert huang["chuixiao-jifa"] == %{max: 400, gongxian: 0}

      lu = tao(world, "陆乘风", "guiyun:shufang").meta.teach.teach_skills
      assert lu["force"] == %{max: 200, gongxian: 0}
      assert lu["calligraphy"] == %{max: 160, gongxian: 0}

      qu = tao(world, "曲灵风", "taohua:shufang").meta.teach.teach_skills
      assert qu["finger"] == %{max: 200, gongxian: 0}
      assert qu["pikong-zhang"] == %{max: 180, gongxian: 0}

      rong = tao(world, "黄蓉", "xiangyang:guofuhuayuan").meta.teach.teach_skills
      assert rong["qimen-wuxing"] == %{max: 280, gongxian: 0}
      assert rong["dagou-bang"] == %{max: 240, gongxian: 0}
      assert rong["cooking"] == %{max: 280, gongxian: 0}

      for {name, room} <- [
            {"陈玄风", "huanghe:shidong"},
            {"黄药师", "taohua:dating"},
            {"梅超风", "huanghe:shidong"},
            {"黄蓉", "xiangyang:guofuhuayuan"}
          ] do
        apply = tao(world, name, room).meta.combat_config.apply

        assert {apply.damage, apply.unarmed_damage, apply.armor, apply.attack} ==
                 {100, 100, 200, 0},
               "#{name} apply"
      end
    end

    @tag taohua: true
    test "18 条绝招问询：perform_id / 贡献 / min_levels 与 LPC 逐条一致", %{world: world} do
      rows = [
        {"冯默风", "taohua:tao_in", "碧浪滔天", "canglang-zhi/tao", 50, 2},
        {"陆乘风", "guiyun:shufang", "披星戴月", "pikong-zhang/dai", 80, 2},
        {"陆乘风", "guiyun:shufang", "狂风绝技", "xuanfeng-tui/kuang", 300, 3},
        {"曲灵风", "taohua:shufang", "随波逐流", "luoying-shenjian/sui", 120, 2},
        {"黄药师", "taohua:dating", "奇门五转", "luoying-shenzhang/zhuan", 350, 3},
        {"黄药师", "taohua:dating", "兰花拂穴", "lanhua-shou/fu", 300, 3},
        {"黄药师", "taohua:dating", "影落飞花", "lanhua-shou/fei", 400, 2},
        {"黄药师", "taohua:dating", "天外清音", "yuxiao-jian/tian", 350, 2},
        {"黄药师", "taohua:dating", "天地情长", "yuxiao-jian/qing", 400, 2},
        {"黄药师", "taohua:dating", "碧海潮生", "yuxiao-jian/bihai", 1000, 3},
        {"黄药师", "taohua:dating", "定昆仑", "tanzhi-shentong/ding", 450, 3},
        {"黄药师", "taohua:dating", "啸沧海", "tanzhi-shentong/xiao", 800, 3},
        {"黄药师", "taohua:dating", "破九域", "tanzhi-shentong/po", 1300, 3},
        {"黄药师", "taohua:dating", "转乾坤", "tanzhi-shentong/zhuan", 2200, 3},
        {"黄药师", "taohua:dating", "九阴神指", "jiuyin-shengong/zhi", 0, 4},
        {"黄药师", "taohua:dating", "九阴神手", "jiuyin-shengong/shou", 0, 4},
        {"黄药师", "taohua:dating", "九阴神掌", "jiuyin-shengong/zhang", 0, 4},
        {"梅超风", "huanghe:shidong", "九阴神爪", "jiuyin-shengong/zhua", 0, 4}
      ]

      assert length(rows) == 18

      for {name, room, key, perform, gongxian, levels} <- rows do
        cfg = inquiry(tao(world, name, room), key)
        assert is_map(cfg), "#{name}/#{key} 应为 map"
        assert cfg["kind"] == "sect_master_grant", "#{key} kind"
        assert cfg["perform_id"] == perform, "#{key} perform_id"
        assert cfg["min_gongxian"] == gongxian, "#{key} min_gongxian"
        assert cfg["cost_gongxian"] == gongxian, "#{key} cost_gongxian"
        assert map_size(cfg["min_levels"]) == levels, "#{key} min_levels"
        assert is_list(cfg["level_order"]) and cfg["level_order"] != [], "#{key} level_order"
      end

      huang = tao(world, "黄药师", "taohua:dating")

      for key <- ["九阴神指", "九阴神手", "九阴神掌"] do
        cfg = inquiry(huang, key)
        assert cfg["no_family_check"] in [true, "true"], "#{key} 必须跳过同门门"
        assert is_binary(cfg["required_mark"]), "#{key} required_mark"
        assert cfg["min_max_neili"] == 5000, "#{key} min_max_neili"
      end

      mei = inquiry(tao(world, "梅超风", "huanghe:shidong"), "九阴神爪")
      assert mei["no_family_check"] in [true, "true"]
      assert mei["required_mark"] == "can_learn/jiuyin-shengong/zhua"
      assert mei["min_max_neili"] == 5500

      bihai = inquiry(huang, "碧海潮生")
      assert map_size(bihai["any_min_skills"]) == 3

      po = inquiry(huang, "破九域")["improve_skills"]
      assert length(po) == 5
      assert Enum.count(po, &(&1 == "throwing")) == 2

      zhuan = inquiry(huang, "转乾坤")["improve_skills"]
      assert length(zhuan) == 10
      assert Enum.count(zhuan, &(&1 == "qimen-wuxing")) == 3
      assert Enum.count(zhuan, &(&1 == "finger")) == 3
      assert Enum.count(zhuan, &(&1 == "tanzhi-shentong")) == 3

      # 未落地机制必须带 GAP 编号，禁止裸露 unimplemented。
      for {name, room, keys, gap} <- [
            {"冯默风", "taohua:tao_in", ["学艺", "投师", "拜师", "带我过迷阵，否则弄死你，信不信？"], "GAP #911"},
            {"黄药师", "taohua:dating", ["桃花药理", "箫谱", "旋风扫叶腿", "玉箫", "河图", "洛书", "离岛"], "GAP #"},
            {"曲灵风", "taohua:shufang", ["河图", "洛书"], "GAP #908"}
          ] do
        character = tao(world, name, room)

        for key <- keys do
          assert is_map(inquiry(character, key)),
                 "#{name}/#{key} 应登记 #{gap}"
        end
      end
    end

    @tag taohua: true
    test "收徒门配置：feng/lu/qu 只认黄药师指派标记，huang 有悟性/侠义/经验分支", %{world: world} do
      for {name, room, master} <- [
            {"冯默风", "taohua:tao_in", "冯默风"},
            {"陆乘风", "guiyun:shufang", "陆乘风"},
            {"曲灵风", "taohua:shufang", "曲灵风"}
          ] do
        gate = tao(world, name, room).meta.apprentice

        assert gate.gate_order == "lpc_taohua", "#{name} gate_order"
        assert gate.permit_recruit == true, "#{name} permit_recruit"
        assert gate.master_mark == "taohua/master", "#{name} master_mark"
        assert gate.master_name == master, "#{name} master_name"
        assert gate.delete_mark_on_accept == true, "#{name} delete_mark_on_accept"
        assert gate.taohua_shen_gate == false, "#{name} 不应有侠义门"
        assert gate.master_absent_msg == "我可不敢擅自收徒，你还是找家师黄岛主吧！"
        assert gate.master_reject_msg == "家师不是让你拜%master%的吗？你怎么来找我来了？"
        assert gate.master_accept_msg == "好吧，既然家师有令，我就收下你了，不过要好好遵守桃花岛的规矩。"
        assert gate.betray_sect_deny == "亏你还有脸回桃花岛？滚！"
        assert gate.betray_times_deny == "阁下不忠不信，我最痛恨你这种人了。"
        assert gate.other_family_deny == "你既有了名师指点，还来我们桃花岛做什么？"
      end

      huang = tao(world, "黄药师", "taohua:dating").meta.apprentice

      assert huang.gate_order == "lpc_taohua"
      assert huang.hard_min_int == 25
      assert huang.int_deny == "我不收资质差的弟子，您请回吧！"
      assert huang.min_shen == -10_000 and huang.max_shen == 10_000
      assert huang.taohua_shen_gate == true
      assert huang.shen_deny == "我不与成名人物打交道，您请回吧！"
      assert huang.exp_defer_max == 400_000
      assert huang.defer_masters == ["冯默风", "陆乘风", "曲灵风"]
      assert huang.defer_family == "桃花岛"
      assert huang.accept_msg == "很好，很好。"

      for {name, room, msg} <- [
            {"陈玄风", "huanghe:shidong", "少烦我，快滚！"},
            {"梅超风", "huanghe:shidong", "滚开！"},
            {"黄蓉", "xiangyang:guofuhuayuan", "现在国难当头，我哪里有时间收徒啊。"}
          ] do
        gate = tao(world, name, room).meta.apprentice
        assert gate.deny_all == true, "#{name} deny_all"
        assert gate.deny_msg == msg, "#{name} deny_msg"
      end
    end

    @tag taohua: true
    test "门控联验：冯默风认指派标记，负侠义玩家不被缺省 min_shen 误拒", %{world: world} do
      gate = tao(world, "冯默风", "taohua:tao_in").meta.apprentice

      assert {:error, "我可不敢擅自收徒，你还是找家师黄岛主吧！\n"} =
               SectMaster.recruit_gate?(nil, tao_student(shen: -5_000, exp: 100_000), gate)

      mismatch = tao_student(marks: %{"taohua/master" => "曲灵风"})
      assert {:error, "家师不是让你拜曲灵风的吗？你怎么来找我来了？\n"} = SectMaster.recruit_gate?(nil, mismatch, gate)

      matched = tao_student(shen: -5_000, marks: %{"taohua/master" => "冯默风"})

      assert {:ok, "好吧，既然家师有令，我就收下你了，不过要好好遵守桃花岛的规矩。\n"} =
               SectMaster.recruit_gate?(nil, matched, gate)
    end

    @tag taohua: true
    test "门控联验：黄药师悟性/侠义硬门、低经验随机指派、高经验直收", %{world: world} do
      gate = tao(world, "黄药师", "taohua:dating").meta.apprentice

      assert {:error, "我不收资质差的弟子，您请回吧！\n"} =
               SectMaster.recruit_gate?(nil, tao_student(int: 24, exp: 500_000), gate)

      assert {:error, "我不与成名人物打交道，您请回吧！\n"} =
               SectMaster.recruit_gate?(nil, tao_student(shen: 10_001, exp: 500_000), gate)

      marked = tao_student(exp: 100_000, marks: %{"taohua/master" => "陆乘风"}, family: nil)

      assert {:error, "不是让你和陆乘风学艺吗？你怎么回事？\n"} = SectMaster.recruit_gate?(nil, marked, gate)

      disciple = tao_student(exp: 100_000, family: %{name: "桃花岛", master_name: "冯默风"})

      assert {:error, "你好好跟冯默风学艺，水平到了老夫自然会亲自点拨你。\n"} =
               SectMaster.recruit_gate?(nil, disciple, gate)

      case SectMaster.recruit_gate?(nil, tao_student(exp: 399_999), gate) do
        {:defer, reason, {"taohua/master", master}} ->
          assert master in ["冯默风", "陆乘风", "曲灵风"]
          assert String.contains?(reason, master)

        other ->
          flunk("低经验分支应返回 {:defer, reason, {mark, master}}，实际 #{inspect(other)}")
      end

      assert {:ok, "很好，很好。\n"} = SectMaster.recruit_gate?(nil, tao_student(exp: 400_000), gate)
    end

    @tag taohua: true
    test "门控联验：九阴四招标记门/无同门门、碧海潮生三选一、level_order 顺序", %{world: world} do
      huang = tao(world, "黄药师", "taohua:dating")

      zhi_cfg = inquiry(huang, "九阴神指")

      qualified =
        tao_player(%{
          family: "少林派",
          marks: %{"can_learn/jiuyin-shengong/zhi" => 1},
          skills: %{
            "jiuyin-shengong" => 300,
            "finger" => 300,
            "force" => 300,
            "martial-cognize" => 300
          },
          max_neili: 6000
        })

      assert {:ok, "jiuyin-shengong/zhi", 0} =
               SectMaster.inquiry_grant(qualified, %{family: "桃花岛"}, zhi_cfg)

      assert {:error, "我与阁下毫无瓜葛，为何有此一问？"} =
               SectMaster.inquiry_grant(%{qualified | marks: %{}}, %{family: "桃花岛"}, zhi_cfg)

      bihai_cfg = inquiry(huang, "碧海潮生")

      # any_min_skills 的 inline map 是 atom 键；有一门 yuxiao-jian 即应通过 OR 门，
      # 落到逐技能等级门（若键未归一，会误报「一样都没学」）。
      one_skill =
        tao_player(%{
          skills: %{"yuxiao-jian" => 1},
          gongxian: 1000
        })

      assert {:error, "你碧波神功的修为不够，学不了这一招。"} =
               SectMaster.inquiry_grant(one_skill, %{family: "桃花岛"}, bihai_cfg)

      qimen_cfg = inquiry(huang, "奇门五转")

      ordered =
        tao_player(%{
          skills: %{"force" => 100, "luoying-shenzhang" => 50, "qimen-wuxing" => 120},
          gongxian: 350
        })

      assert {:error, "你的内功火候尚需提高，练好了再来吧。"} =
               SectMaster.inquiry_grant(ordered, %{family: "桃花岛"}, qimen_cfg)
    end
  end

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

  describe "铁掌帮 UCL 数据回填与门控（Task #921/#923）" do
    defp tz(world, name, room), do: npc(world, name, room)

    defp tz_zone(world, key) do
      zone = Enum.find(world.zones, &(&1.id == "tiezhang"))
      Map.get(zone.characters || %{}, key)
    end

    defp tz_student(opts) do
      family = if opts[:family], do: %{name: opts[:family]}, else: %{}

      family =
        if opts[:master_name], do: Map.put(family, :master_name, opts[:master_name]), else: family

      %{
        meta: %{
          family: family,
          stats: %{
            shen: Keyword.get(opts, :shen, 0),
            combat_exp: Keyword.get(opts, :exp, 0),
            skills: Keyword.get(opts, :skills, %{})
          },
          # #925 顾炎武学费门：teachable? 从 meta.coins 读学生铜钱。
          coins: Keyword.get(opts, :coins, 0)
        }
      }
    end

    defp tz_player(opts) do
      %{
        family: "铁掌帮",
        skills: Map.get(opts, :skills, %{}),
        gongxian: Map.get(opts, :gongxian, 0),
        shen: Map.get(opts, :shen, 0),
        max_neili: Map.get(opts, :max_neili, 0),
        performs: MapSet.new()
      }
      |> Map.merge(opts)
    end

    @tag tiezhang: true
    test "三师父 teach/apprentice/绝招问询与静态数据完整回填", %{world: world} do
      fen = tz(world, "司徒焚", "tiezhang:guangchang")
      ren = tz(world, "裘千仞", "tiezhang:wztang")
      zhang = tz(world, "裘千丈", "tiezhang:guajia")

      for npc <- [fen, ren, zhang] do
        assert npc, "LPC 静态放置的师父必须随世界加载"
        assert npc.meta.teach.family == "铁掌帮"

        for {skill, %{max: max}} <- npc.meta.teach.teach_skills do
          assert max > 0, "#{npc.name} 的 #{skill} 不能静默落成 max=0"
        end

        gate = npc.meta.apprentice
        assert gate.permit_recruit == true
        assert gate.allow_families == ["绝情谷"]
        assert gate.allow_master_name == "裘千尺"
        assert gate.defer_family == "绝情谷"
        assert gate.defer_master_name == "裘千尺"
        assert gate.defer_mark == "绝情谷--铁掌帮"
        assert gate.no_min_shen == true

        assert npc.meta.chat_chance_combat == 120
        assert length(npc.meta.chat_msg_combat) >= 4
      end

      assert map_size(fen.meta.teach.teach_skills) == 15
      assert map_size(ren.meta.teach.teach_skills) == 18
      assert map_size(zhang.meta.teach.teach_skills) == 14

      assert zhang.meta.teach.no_teach_deny["tie-zhang"] ==
               "嘿嘿嘿，这玩意不厉害，我的通臂六合掌才是武林绝学，你还是用心练这个吧。"

      assert fen.meta.inquiries["血浪滔天"]["perform_id"] == "tiexue-dao/xue"
      assert length(ren.meta.inquiries |> Map.keys() |> Enum.filter(&is_binary/1)) >= 18

      for {name, perform} <- [
            {"掌心雷", "tie-zhang/lei"},
            {"九穹绝刹掌", "tie-zhang/juesha"},
            {"龙影掌", "tie-zhang/long"},
            {"五指刀", "tie-zhang/dao"},
            {"阴阳磨", "tie-zhang/yin"},
            {"春雷炸空", "tianlei-dao/zha"},
            {"五雷连闪", "tianlei-dao/shan"}
          ] do
        cfg = ren.meta.inquiries[name]
        assert cfg["kind"] == "sect_master_grant", "#{name} 应为绝招问询"
        assert cfg["perform_id"] == perform
        assert cfg["gate_order"] == "lpc_masterd"
      end

      assert ren.meta.inquiries["掌心雷"]["msg_one"] =~ "大厅内一张青石桌应声而碎！"
      assert ren.meta.inquiries["九穹绝刹掌"]["msg_one"] =~ "双掌幻出漫天掌影"

      assert zhang.meta.inquiries["孤雁出群"]["perform_id"] == "tongbi-zhang/chu"
      assert zhang.meta.inquiries["皓月惊空"]["perform_id"] == "guyue-chan/jing"
      assert zhang.meta.inquiries["龙飞势"]["perform_id"] == "feilong-zhang/fei"

      # 原有静态问询/战斗/携带数据不得被回填覆盖
      assert fen.meta.stats.combat_exp == 2_000_000
      assert ren.meta.inquiries["裘千尺"] == "三妹下嫁到绝情谷去了，你问这个有什么事吗？"

      for key <- ["历练", "历炼", "锻炼"] do
        cfg = ren.meta.inquiries[key]
        assert cfg["kind"] == "quest_lilian"
        assert cfg["family"] == "铁掌帮"
        assert cfg["npc_shen_type"] == -1
        assert cfg["min_combat_exp"] == 50_000
        assert cfg["min_score"] == 100
      end

      assert zhang.meta.inquiries["here"] =~ "铁掌帮的总坛所在"
      assert zhang.meta.engage.fight.accept == false
    end

    @tag tiezhang: true
    test "收徒门序：司徒焚 defer 直返，裘千仞/裘千丈 defer 后继续", %{world: world} do
      fen = tz(world, "司徒焚", "tiezhang:guangchang").meta.apprentice
      ren = tz(world, "裘千仞", "tiezhang:wztang").meta.apprentice
      zhang = tz(world, "裘千丈", "tiezhang:guajia").meta.apprentice

      qianchi =
        tz_student(
          family: "绝情谷",
          master_name: "裘千尺",
          shen: -100_000,
          exp: 900_000,
          skills: %{"force" => 300, "strike" => 300}
        )

      assert {:defer, msg, "绝情谷--铁掌帮"} = SectMaster.recruit_gate?(nil, qianchi, fen)
      assert msg =~ "你还是直接去找帮主吧"

      assert {:ok_with_mark, warning, "绝情谷--铁掌帮"} = SectMaster.recruit_gate?(nil, qianchi, ren)

      assert warning =~ "且让我先看看你的能力"

      # 司徒焚：负神上界 → 经验 → force → strike（逐条原文）
      good = tz_student(shen: -10_000, exp: 140_000, skills: %{"force" => 60, "strike" => 40})

      assert :ok = SectMaster.recruit_gate?(nil, good, fen)

      assert {:error, "你这样心慈手软可不行。\n"} =
               SectMaster.recruit_gate?(
                 nil,
                 %{good | meta: put_in(good.meta.stats.shen, -9_999)},
                 fen
               )

      assert {:error, "你这点能力怎能成大器，还是练练再来吧！\n"} =
               SectMaster.recruit_gate?(
                 nil,
                 tz_student(shen: -10_000, exp: 139_999, skills: %{}),
                 fen
               )

      assert {:error, "学武之人最讲究内功精纯，我看你下的工夫还不够呀。\n"} =
               SectMaster.recruit_gate?(
                 nil,
                 tz_student(
                   shen: -10_000,
                   exp: 140_000,
                   skills: %{"force" => 59, "strike" => 40}
                 ),
                 fen
               )

      # 裘千丈只有 shen > 0 一条硬门
      assert :ok = SectMaster.recruit_gate?(nil, tz_student(shen: 0, exp: 0, skills: %{}), zhang)

      assert {:error, "他妈的！爷爷我最恨你这样心慈手软的小王八蛋！。\n"} =
               SectMaster.recruit_gate?(nil, tz_student(shen: 1, exp: 0, skills: %{}), zhang)

      assert ren.delete_mark_on_accept == true
      assert zhang.delete_mark_on_accept != true
    end

    @tag tiezhang: true
    test "GAP #928：defer_continue 被后续门槛拒绝时保留先行台词", %{world: world} do
      ren = tz(world, "裘千仞", "tiezhang:wztang").meta.apprentice

      qianchi_low_force =
        tz_student(
          family: "绝情谷",
          master_name: "裘千尺",
          shen: -100_000,
          exp: 900_000,
          skills: %{"force" => 219, "strike" => 160}
        )

      assert {:error_with_mark, reason, "绝情谷--铁掌帮"} =
               SectMaster.recruit_gate?(nil, qianchi_low_force, ren)

      assert reason =~ "原来是三妹的后裔"
      assert reason =~ "要学我的铁掌绝技，内功非精纯不可"
    end

    @tag tiezhang: true
    test "GAP #925：顾炎武 recognize 学费档按 literate 严格大于阈值", %{world: world} do
      gu = tz_zone(world, :gu)
      assert gu, "tiezhang:gu 应加载"
      recognize = gu.meta.teach.recognize

      assert recognize.tuition_skill == "literate"
      assert recognize.tuition_mark == "mark/顾"
      assert recognize.tuition_tiers == [{29, 100}, {59, 500}, {89, 1000}, {119, 5000}]

      # literate == 29 仍落默认 50 文；== 30 才进 100 文档。
      assert {:unlock, "", nil, effects29} =
               SectMaster.teachable?(
                 gu,
                 tz_student(skills: %{"literate" => 29}, coins: 50),
                 "literate"
               )

      assert effects29 == [
               {:delete_temp, "mark/顾"},
               {:pay_coins, 50},
               {:set_temp, "mark/顾", 1}
             ]

      assert {:unlock, "", nil, effects120} =
               SectMaster.teachable?(
                 gu,
                 tz_student(skills: %{"literate" => 120}, coins: 5_000),
                 "literate"
               )

      assert effects120 == [
               {:delete_temp, "mark/顾"},
               {:pay_coins, 5_000},
               {:set_temp, "mark/顾", 1}
             ]
    end

    @tag tiezhang: true
    test "GAP #925：学费不足只提示并删 temp 标记，不阻断授艺", %{world: world} do
      gu = tz_zone(world, :gu)

      assert {:unlock, fee, nil, effects} =
               SectMaster.teachable?(
                 gu,
                 tz_student(skills: %{"literate" => 30}, coins: 99),
                 "literate"
               )

      assert fee == "你现在的学费是每次一两白银，请备好零钱。\n"
      assert effects == [{:delete_temp, "mark/顾"}]
    end

    @tag tiezhang: true
    test "masterd 门序：穿心锥逐条拒绝文案与主技能/轻功/内力链", %{world: world} do
      cfg = tz(world, "司徒焚", "tiezhang:guangchang").meta.inquiries["穿心锥"]
      npc = %{family: "铁掌帮"}

      qualified =
        tz_player(%{
          skills: %{"chuanxin-zhang" => 100, "force" => 150, "dodge" => 220},
          shen: -18_000,
          gongxian: 200,
          max_neili: 200
        })

      assert {:ok, "chuanxin-zhang/zhui", 200} = SectMaster.inquiry_grant(qualified, npc, cfg)

      assert {:error, "大侠与我铁掌帮素无渊源，不知此话从何说起。"} =
               SectMaster.inquiry_grant(qualified, %{family: "绝情谷"}, cfg)

      assert {:error, "这招你不是已经会了么，还缠着我做甚？\n"} =
               SectMaster.inquiry_grant(
                 Map.put(qualified, :performs, MapSet.new(["chuanxin-zhang/zhui"])),
                 npc,
                 cfg
               )

      assert {:error, "哼！像你这样的心慈手软之辈，又能干成什么大事？"} =
               SectMaster.inquiry_grant(Map.put(qualified, :shen, -17_999), npc, cfg)

      assert {:error, "你为铁掌帮作出的贡献不够，这招暂时还不能传你。"} =
               SectMaster.inquiry_grant(Map.put(qualified, :gongxian, 199), npc, cfg)

      assert {:error, "你连穿心掌都未曾学过，何谈绝招可言？"} =
               SectMaster.inquiry_grant(Map.put(qualified, :skills, %{}), npc, cfg)

      assert {:error, "你对穿心掌的了解还不够，尚且无法领悟此招。\n"} =
               SectMaster.inquiry_grant(
                 Map.put(qualified, :skills, %{
                   "chuanxin-zhang" => 99,
                   "force" => 150,
                   "dodge" => 220
                 }),
                 npc,
                 cfg
               )

      assert {:error, "你目前的轻功火候不足，下去练练再来吧。\n"} =
               SectMaster.inquiry_grant(
                 tz_player(%{
                   skills: %{"chuanxin-zhang" => 100, "force" => 150, "dodge" => 219},
                   shen: -18_000,
                   gongxian: 200,
                   max_neili: 200
                 }),
                 npc,
                 cfg
               )

      assert {:error, "你现在的内力修为不足，修炼高点再来吧。\n"} =
               SectMaster.inquiry_grant(Map.put(qualified, :max_neili, 199), npc, cfg)
    end

    @tag tiezhang: true
    test "顾炎武：三条函数式问询替换为静态文案与字帖发放，literate 授课保留" do
      # LPC gu.c 无静态房间放置；直接解析 tiezhang.ucl 定义（同鸠摩智批处理方式）。
      raw = Elias.parse(File.read!("data/world/tiezhang.ucl"))
      gu = Loader.parse_character(%Zone{id: "tiezhang"}, :gu, raw.characters[:gu], %{}) |> elem(1)
      assert gu

      assert gu.meta.inquiries["岳武穆"] =~ "岳武穆名飞字鹏举"
      assert gu.meta.inquiries["武穆遗书"] =~ "此书偷走"

      jiannan = gu.meta.inquiries["上官剑南"]
      assert jiannan["kind"] == "give_item"
      assert jiannan["item"] == "tiezhang:zitie"
      assert jiannan["unique"] in [true, "true"]
      assert jiannan["success"] =~ "老朽这里有一幅字帖送给你"

      assert gu.meta.teach.teach_skills["literate"] == %{max: 200, gongxian: 0}
      assert {gu.meta.combat_config.apply.attack, gu.meta.combat_config.apply.damage} == {10, 5}
    end
  end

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
