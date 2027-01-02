defmodule Kantele.World.InquirySectMastersTest6_part7 do
  @moduledoc """
  拆自 inquiry_sect_masters_test_6.exs 的第 7 个 describe，避免单文件过大导致容器 OOM。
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

      assert {:error, "这招你不是已经会了么，还缠着我做甚？"} =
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
end
