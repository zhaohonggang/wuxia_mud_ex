defmodule Kantele.World.InquirySectMastersTest6_part5 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_6.exs 的第 5 个 describe，避免单文件过大导致容器 OOM。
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
end
