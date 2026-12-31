defmodule Kantele.World.InquirySectMastersTest3 do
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

  describe "武当派 教学门控回填（Task #930 / GAP #789-791 · 9 NPC）" do
    # ---- 收徒门控：wudang_recruit_gate 5 档 profile ----

    defp wudang_student(overrides \\ %{}) do
      base = %{
        meta: %{
          family: %{name: "武当派", master_id: nil, master_name: nil},
          family_name: "武当派",
          stats: %{
            combat_exp: 1_000_000,
            shen: 100_000,
            int: 40,
            skills: %{"wudang-xinfa" => 200, "taoism" => 200}
          }
        }
      }

      apply_student(base, overrides)
    end

    defp apply_student(student, overrides) do
      Enum.reduce(overrides, student, fn
        {:meta, meta}, acc ->
          %{acc | meta: deep_merge(Map.get(acc, :meta), meta)}

        {:stats, stats}, acc ->
          %{acc | meta: %{acc.meta | stats: deep_merge(acc.meta.stats, stats)}}

        {k, v}, acc ->
          Map.put(acc, k, v)
      end)
    end

    defp deep_merge(a, b) when is_map(a) and is_map(b) do
      Map.merge(a, b, fn _k, av, bv ->
        if is_map(av) and is_map(bv), do: deep_merge(av, bv), else: bv
      end)
    end

    defp deep_merge(_a, b), do: b

    defp teacher_with(config) do
      %{meta: %{apprentice: config}}
    end

    test "zhang profile：xinfa120 先判 → xinfa_deny 逐字" do
      cfg = %{
        gate_order: "lpc_wudang",
        recruit_profile: "zhang",
        permit_recruit: true,
        min_shen: 80_000,
        min_exp: 500_000,
        hard_min_int: 32,
        min_skills: %{"wudang-xinfa" => 120, "taoism" => 120},
        xinfa_deny: "我武当派乃内家武功，最重视内功心法。%respect%是否还应该在武当心法上多下点功夫？"
      }

      weak = wudang_student(%{stats: %{skills: %{"wudang-xinfa" => 119, "taoism" => 200}}})

      assert {:error, reason} = SectMaster.recruit_gate?(teacher_with(cfg), weak)
      assert reason =~ "我武当派乃内家武功，最重视内功心法。"
      assert reason =~ "武当心法上多下点功夫"
      refute reason =~ "大侠"
    end

    test "zhang profile：int 硬门（hard_min_int=32）→ int_deny 逐字" do
      cfg = %{
        gate_order: "lpc_wudang",
        recruit_profile: "zhang",
        permit_recruit: true,
        min_shen: 80_000,
        min_exp: 500_000,
        hard_min_int: 32,
        min_skills: %{"wudang-xinfa" => 120, "taoism" => 120},
        int_deny: "我武当派武功极需靠自己领悟。要能达到炉火纯青之境，体质什么的倒是无关紧要，悟性却是半点也马虎不得。%respect%的悟性还大有潜力可挖，还是请回吧。"
      }

      low_int =
        wudang_student(%{
          stats: %{
            int: 31,
            combat_exp: 1_000_000,
            shen: 100_000,
            skills: %{"wudang-xinfa" => 200, "taoism" => 200}
          }
        })

      assert {:error, reason} = SectMaster.recruit_gate?(teacher_with(cfg), low_int)
      assert reason =~ "悟性却是半点也马虎不得"
    end

    test "zhang profile：全达标 → :ok" do
      cfg = %{
        gate_order: "lpc_wudang",
        recruit_profile: "zhang",
        permit_recruit: true,
        min_shen: 80_000,
        min_exp: 500_000,
        hard_min_int: 32,
        min_skills: %{"wudang-xinfa" => 120, "taoism" => 120}
      }

      good =
        wudang_student(%{
          stats: %{
            int: 40,
            combat_exp: 600_000,
            shen: 90_000,
            skills: %{"wudang-xinfa" => 120, "taoism" => 120}
          }
        })

      assert :ok = SectMaster.recruit_gate?(teacher_with(cfg), good)
    end

    test "shan profile：int30 硬门先于 shen → int_deny「铁划银钩」" do
      cfg = %{
        gate_order: "lpc_wudang",
        recruit_profile: "shan",
        permit_recruit: true,
        hard_min_int: 30,
        min_shen: 8000,
        min_skills: %{"wudang-xinfa" => 70, "taoism" => 70},
        int_deny: "你的资质还没到铁划银钩的境界，收你也是白搭。"
      }

      low_int =
        wudang_student(%{
          stats: %{int: 29, shen: 100_000, skills: %{"wudang-xinfa" => 200, "taoism" => 200}}
        })

      assert {:error, reason} = SectMaster.recruit_gate?(teacher_with(cfg), low_int)
      assert reason =~ "你的资质还没到铁划银钩的境界，收你也是白搭。"
    end

    test "yan profile：pre xinfa30 提示太极神功 → pre_xinfa_deny" do
      cfg = %{
        gate_order: "lpc_wudang",
        recruit_profile: "yan",
        permit_recruit: true,
        min_shen: 10_000,
        pre_min_skills: %{"wudang-xinfa" => 30},
        min_skills: %{"wudang-xinfa" => 70, "taoism" => 70},
        pre_xinfa_deny: "我武当派乃内家武功，最重视内功心法。%respect%是否还应该在太极神功上多下点功夫？"
      }

      low =
        wudang_student(%{
          stats: %{shen: 100_000, skills: %{"wudang-xinfa" => 29, "taoism" => 200}}
        })

      assert {:error, reason} = SectMaster.recruit_gate?(teacher_with(cfg), low)
      assert reason =~ "我武当派乃内家武功，最重视内功心法。"
      assert reason =~ "太极神功上多下点功夫"
    end

    test "guxu profile：shen>=0 即过；负神拒 → shen_deny" do
      cfg = %{
        gate_order: "lpc_wudang",
        recruit_profile: "guxu",
        permit_recruit: true,
        min_shen: 0,
        shen_deny: "我武当乃是堂堂名门正派，对弟子要求极严。在德行方面，%respect%是否还做得不够？"
      }

      evil =
        wudang_student(%{stats: %{shen: -1, skills: %{"wudang-xinfa" => 200, "taoism" => 200}}})

      assert {:error, reason} = SectMaster.recruit_gate?(teacher_with(cfg), evil)
      assert reason =~ "我武当乃是堂堂名门正派，对弟子要求极严。"
      assert reason =~ "德行方面"

      good =
        wudang_student(%{stats: %{shen: 0, skills: %{"wudang-xinfa" => 200, "taoism" => 200}}})

      assert :ok = SectMaster.recruit_gate?(teacher_with(cfg), good)
    end

    test "standard profile（mo）：shen5000 → xinfa50 → taoism50，taoism deny 带「做」" do
      cfg = %{
        gate_order: "lpc_wudang",
        recruit_profile: "standard",
        permit_recruit: true,
        min_shen: 5000,
        min_skills: %{"wudang-xinfa" => 50, "taoism" => 50},
        taoism_deny: "习武是为了强身健体，一味的练武是不可取的做！我看你还需要在修身养性方面多锻炼锻炼，以提高你的道德心法。"
      }

      low_tao =
        wudang_student(%{
          stats: %{shen: 100_000, skills: %{"wudang-xinfa" => 200, "taoism" => 49}}
        })

      assert {:error, reason} = SectMaster.recruit_gate?(teacher_with(cfg), low_tao)
      assert reason =~ "不可取的做"
    end

    test "apprentice 配置经 loader 归一：permit/profile/各 deny 逐字落地", %{world: world} do
      zhang =
        Enum.find(world.characters, fn c ->
          c.name == "张三丰" and c.room_id == "wudang:xiaoyuan"
        end)

      # 用真实加载数据验证配置字段存在
      cfg = zhang.meta.apprentice
      assert cfg.gate_order == "lpc_wudang"
      assert cfg.recruit_profile == "zhang"
      assert cfg.permit_recruit == true
      assert cfg.hard_min_int == 32
      assert cfg.min_shen == 80_000
      assert cfg.min_exp == 500_000
      assert cfg.min_skills == %{"wudang-xinfa" => 120, "taoism" => 120}
      assert cfg.xinfa_deny =~ "最重视内功心法"
      assert cfg.int_deny =~ "悟性却是半点也马虎不得"
      assert cfg.accept_msg =~ "又觅得一个可塑之才"
    end

    # Task #1624 复核：武当 guxu/shan/xi/yin 四位的 `apprentice` 块在
    # `data/world/wudang.ucl`（zone 文件，room_characters 实际加载源）中早已存在，
    # `clone_lib.ucl` 的角色模板不含它们。此处按加载结果逐字段核对，防止后续回归。
    test "武当 4 位 apprentice 门控经 loader 归一（guxu/shan/xi/yin，Task #1624）", %{world: world} do
      find = fn name -> Enum.find(world.characters, &(&1.name == name)) end

      guxu = find.("谷虚道长")
      assert guxu, "谷虚道长应随世界加载"
      assert guxu.meta.apprentice.gate_order == "lpc_wudang"
      assert guxu.meta.apprentice.recruit_profile == "guxu"
      assert guxu.meta.apprentice.permit_recruit == true
      assert guxu.meta.apprentice.min_shen == 0
      assert guxu.meta.apprentice.shen_deny =~ "堂堂名门正派"
      assert guxu.meta.apprentice.accept_msg =~ "勿忘行善"

      shan = find.("张翠山")
      assert shan, "张翠山应随世界加载"
      assert shan.meta.apprentice.gate_order == "lpc_wudang"
      assert shan.meta.apprentice.recruit_profile == "shan"
      assert shan.meta.apprentice.permit_recruit == true
      assert shan.meta.apprentice.hard_min_int == 30
      assert shan.meta.apprentice.min_shen == 8000
      assert shan.meta.apprentice.min_skills == %{"wudang-xinfa" => 70, "taoism" => 70}
      assert shan.meta.apprentice.int_deny =~ "铁划银钩"
      # 注：LPC shan.c 收徒后不 set("class")，但 wudang.ucl 写了 class = "taoist"；
      # 属既有数据多余应用，已记录在案（不改数据，避免影响既有存档职业）。

      xi = find.("张松溪")
      assert xi, "张松溪应随世界加载"
      assert xi.meta.apprentice.gate_order == "lpc_wudang"
      assert xi.meta.apprentice.recruit_profile == "standard"
      assert xi.meta.apprentice.permit_recruit == true
      assert xi.meta.apprentice.min_shen == 8000
      assert xi.meta.apprentice.min_skills == %{"wudang-xinfa" => 60, "taoism" => 60}
      assert xi.meta.apprentice.class == "taoist"

      yin = find.("殷梨亭")
      assert yin, "殷梨亭应随世界加载"
      assert yin.meta.apprentice.gate_order == "lpc_wudang"
      assert yin.meta.apprentice.recruit_profile == "standard"
      assert yin.meta.apprentice.min_shen == 8000
      assert yin.meta.apprentice.min_skills == %{"wudang-xinfa" => 70, "taoism" => 70}
      assert yin.meta.apprentice.class == "taoist"
    end

    # Task #1627 复核：莫声谷等 8 位的落位来自 zone 文件（wudang.ucl / kaifeng.ucl）
    # 的 room_characters（点号形式 characters.<id>.id），而非 clone_lib.ucl 模板。
    # 按「名字 + room_id」逐位锁定，防止后续只查模板或只按名字定位造成误判。
    test "武当 8 位 room_id 落位经 loader 加载（Task #1627）", %{world: world} do
      expected = [
        {"谷虚道长", "wudang:sanqingdian"},
        {"莫声谷", "wudang:nanyanfeng"},
        {"张翠山", "wudang:jiejianyan"},
        {"宋远桥", "wudang:sanqingdian"},
        {"张松溪", "wudang:donglang1"},
        {"俞岱岩", "wudang:gaotai"},
        {"殷梨亭", "wudang:caolianfang"},
        {"陆菲青", "kaifeng:road4"}
      ]

      for {name, room_id} <- expected do
        assert npc(world, name, room_id), "#{name} 应随世界加载（#{room_id}）"
      end
    end

    # ---- 九阳功 no_teach unlock + 问询链 ----

    test "张三丰：wudang-jiuyang no_teach 为 master_only unlock map（GAP #789）", %{world: world} do
      zhang =
        Enum.find(world.characters, fn c ->
          c.name == "张三丰" and c.room_id == "wudang:xiaoyuan"
        end)

      unlock = zhang.meta.teach.no_teach_unlock["wudang-jiuyang"]
      assert unlock
      assert unlock.master_only == true
      assert unlock.max_skill_level == 180
      assert unlock.min_shen == 0
      assert unlock.unlock_on_exp == false
      assert unlock.not_master_deny =~ "素不相识"
      assert unlock.master_deny =~ "就算是我的弟子也不传授"
      assert unlock.maxed_deny =~ "自己研究吧"
      assert unlock.shen_deny =~ "改过自新"
    end

    test "张三丰：九阳功 4 问询词（觉远/九阳真经/九阳神功/武当九阳功）走 wudang_jiuyang handler", %{world: world} do
      zhang =
        Enum.find(world.characters, fn c ->
          c.name == "张三丰" and c.room_id == "wudang:xiaoyuan"
        end)

      for key <- ["觉远", "九阳真经", "九阳神功", "武当九阳功"] do
        cfg = zhang.meta.inquiries[key]
        assert cfg["kind"] == "wudang_jiuyang", "#{key} 应为 wudang_jiuyang"
        assert cfg["wudang_mark"] == "can_learn/jiuyang-shengong/wudang"
        assert cfg["kunlun_mark"] == "can_learn/jiuyang-shengong/kunlun"
        assert cfg["shaolin_mark"] == "can_learn/jiuyang-shengong/shaolin"
        assert cfg["say_one"] =~ "当年还送经书予觉远大师"
        assert cfg["say_two"] =~ "大恩不言谢"
        assert cfg["say_three"] =~ "将这套九阳功传授于你"
      end
    end

    test "张三丰：真武剑 give_item（master_id + min_shen 60000 + 逐字 deny）", %{world: world} do
      zhang =
        Enum.find(world.characters, fn c ->
          c.name == "张三丰" and c.room_id == "wudang:xiaoyuan"
        end)

      jian = zhang.meta.inquiries["真武剑"]
      assert jian["kind"] == "give_item"
      assert jian["item"] == "clone_lib:zhenwu"
      assert jian["unique"] == "true"
      assert jian["family"] == "武当派"
      assert jian["master_id"] == "true"
      assert jian["min_shen"] == 60_000
      assert jian["family_deny"] =~ "镇派之宝"
      assert jian["master_deny"] =~ "只有我的弟子才能用真武剑"
      assert jian["min_shen_deny"] =~ "行侠仗义的事情做得不够"
      assert jian["already"] =~ "不是在你的手中么"
    end

    test "张三丰：chat_chance_combat 120 + 13 actions", %{world: world} do
      zhang =
        Enum.find(world.characters, fn c ->
          c.name == "张三丰" and c.room_id == "wudang:xiaoyuan"
        end)

      assert zhang.meta.chat_chance_combat == 120
      assert length(zhang.meta.chat_msg_combat) == 13
      assert "sword.zhenwu" in zhang.meta.chat_msg_combat
      assert "unarmed.yin" in zhang.meta.chat_msg_combat
    end

    # ---- 道德经 book_count / count / exhausted ----

    test "谷虚道长：book_count=1 + give_item count + exhausted，无 unique", %{world: world} do
      guxu =
        Enum.find(world.characters, fn c ->
          c.name == "谷虚道长" and c.room_id == "wudang:sanqingdian"
        end)

      assert guxu.meta.inquiry_state == %{"book_count" => 1}
      book = guxu.meta.inquiries["道德经"]
      assert book["kind"] == "give_item"
      assert book["item"] == "clone_lib:daodejing_i"
      assert book["count"] == "book_count"
      assert book["unique"] == "false"
      assert book["exhausted"] =~ "你来晚了"
      assert book["family"] == "武当派"
    end

    test "清虚道长：book_count=1 + daodejing_ii + chat", %{world: world} do
      qingxu =
        Enum.find(world.characters, fn c ->
          c.name == "清虚道长" and c.room_id == "wudang:chaotiangong"
        end)

      assert qingxu.meta.inquiry_state == %{"book_count" => 1}
      book = qingxu.meta.inquiries["道德经"]
      assert book["item"] == "clone_lib:daodejing_ii"
      assert book["count"] == "book_count"
      assert qingxu.meta.chat_chance_combat == 120
    end

    # ---- coagents ----

    test "张翠山/张松溪 coagents 助战配置（song yuanqiao / yu lianzhou）", %{world: world} do
      shan =
        Enum.find(world.characters, fn c ->
          c.name == "张翠山" and c.room_id == "wudang:jiejianyan"
        end)

      xi =
        Enum.find(world.characters, fn c ->
          c.name == "张松溪" and c.room_id == "wudang:donglang1"
        end)

      assert [%{"id" => "song yuanqiao", "startroom" => "wudang:sanqingdian"}] =
               shan.meta.coagents

      assert [
               %{"id" => "yu lianzhou", "startroom" => "wudang:houyuan"},
               %{"id" => "song yuanqiao", "startroom" => "wudang:sanqingdian"}
             ] = xi.meta.coagents
    end

    # ---- clone_lib NPC：mo/song/yan ----

    test "莫声谷：apprentice standard profile + chat 11 actions", %{world: world} do
      mo = Enum.find(world.characters, fn c -> c.name == "莫声谷" end)

      assert mo
      assert mo.meta.apprentice.recruit_profile == "standard"
      assert mo.meta.apprentice.permit_recruit == true
      assert mo.meta.apprentice.min_shen == 5000
      assert mo.meta.chat_chance_combat == 120
      assert length(mo.meta.chat_msg_combat) == 11
    end

    test "宋远桥：apprentice standard + book_count + coagents + 太极十三式 give_item", %{world: world} do
      song = Enum.find(world.characters, fn c -> c.name == "宋远桥" end)

      assert song
      assert song.meta.apprentice.recruit_profile == "standard"
      assert song.meta.apprentice.min_shen == 25_000
      assert song.meta.apprentice.min_exp == 300_000
      assert song.meta.inquiry_state == %{"book_count" => 1}

      book = song.meta.inquiries["太极十三式"]
      assert book["kind"] == "give_item"
      assert book["item"] == "clone_lib:force_book"
      assert book["count"] == "book_count"

      assert [%{"id" => "yu lianzhou", "startroom" => "wudang:houyuan"}] = song.meta.coagents
    end

    test "俞岱岩：apprentice yan profile + pre_min_skills + chat", %{world: world} do
      yan = Enum.find(world.characters, fn c -> c.name == "俞岱岩" end)

      assert yan
      assert yan.meta.apprentice.recruit_profile == "yan"
      assert yan.meta.apprentice.permit_recruit == true
      assert yan.meta.apprentice.pre_min_skills == %{"wudang-xinfa" => 30}
      assert yan.meta.apprentice.pre_xinfa_deny =~ "太极神功"
      assert yan.meta.chat_chance_combat == 120
    end

    test "宋青书：周芷若 hostile（emote + say + kill_ob）+ chat", %{world: world} do
      song = Enum.find(world.characters, fn c -> c.name == "宋青书" end)

      assert song
      zhou = song.meta.inquiries["周芷若"]
      assert zhou["kind"] == "hostile"
      assert zhou["emote"] == "哼了一声"
      assert zhou["say"] == "true"
      assert zhou["message"] =~ "敢直呼芷若的名字"
      assert song.meta.chat_chance_combat == 120
    end
  end

end
