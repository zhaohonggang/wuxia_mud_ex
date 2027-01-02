defmodule Kantele.World.InquirySectMastersTest6_part2 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_6.exs 的第 2 个 describe，避免单文件过大导致容器 OOM。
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
end
