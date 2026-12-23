defmodule Kantele.World.SectQuestTest do
  @moduledoc """
  师门任务接受派发（阶段 B）定向测试 —— 对应 LPC `adm/daemons/questd.c:474-799`
  与 `cmds/usr/quest.c:55-83`。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Util.TreeMap
  alias Kantele.World.SectQuest

  defp const_rng(n), do: fn _ -> n end

  defp player(overrides \\ []) do
    stats =
      Map.merge(
        %Stats{
          combat_exp: Keyword.get(overrides, :combat_exp, 200_000),
          score: Keyword.get(overrides, :score, 200),
          shen: Keyword.get(overrides, :shen, 0)
        },
        Keyword.get(overrides, :stats_map, %{})
      )

    env = Keyword.get(overrides, :env, %{family: %{family_name: "少林派"}})
    temp = Keyword.get(overrides, :temp, %{})

    %Kalevala.Character{
      id: Keyword.get(overrides, :id, "player-1"),
      name: Keyword.get(overrides, :name, "张三"),
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: env,
        temp: temp
      }
    }
  end

  defp master(overrides \\ []) do
    %{
      id: "shaolin_xuan_ci",
      name: "玄慈",
      family: "少林派",
      shen: 0,
      shen_type: 0,
      qi: 500,
      eff_qi: 500,
      max_qi: 500,
      busy?: false,
      fighting?: false,
      can_speak?: true
    }
    |> Map.merge(Map.new(overrides))
  end

  defp with_env(player, path, value) do
    env = TreeMap.set(player.meta.env, path, value)
    %{player | meta: %{player.meta | env: env}}
  end

  defp with_temp(player, key, value) do
    %{player | meta: %{player.meta | temp: Map.put(player.meta.temp, key, value)}}
  end

  describe "quest_limit / chinese_monthday" do
    test "ONE_DAY=1440，西域 3 天、其余 2 天，末尾 -1" do
      assert SectQuest.one_day() == 1440
      assert SectQuest.quest_limit(0, "大理一带") == 2 * 1440 - 1
      assert SectQuest.quest_limit(0, "西域") == 3 * 1440 - 1
      assert SectQuest.quest_limit(1440, "终南山") == 3 * 1440 - 1
    end

    test "chinese_monthday 输出中文月日" do
      # 2026-01-15 UTC+8
      assert SectQuest.chinese_monthday(1_768_483_200) =~ "月"
      assert SectQuest.chinese_monthday(1_768_483_200) =~ "日"
    end
  end

  describe "status/2" do
    test "无任务显示「你现在没有领任何任务！」" do
      assert SectQuest.status(player()) =~ "你现在没有领任何任务！"
    end

    test "kill 任务显示期限、目标、id、门派与出没地" do
      p =
        player()
        |> with_env([:quest_count], 3)
        |> with_env([:quest, :type], "kill")
        |> with_env([:quest, :master_name], "玄慈")
        |> with_env([:quest, :name], "恶徒甲")
        |> with_env([:quest, :id], "quest_target_abc")
        |> with_env([:quest, :family], "少林派")
        |> with_env([:quest, :place], "西域")
        |> with_env([:quest, :limit], 2 * 1440 - 1)

      text = SectQuest.status(p)
      assert text =~ "连续完成了 3 个"
      assert text =~ "玄慈吩咐你在"
      assert text =~ "割下恶徒甲(quest_target_abc)的人头，回少林派交差"
      assert text =~ "据说此人前不久曾经在西域出没"
    end

    test "letter 任务显示送信与回执文案" do
      p =
        player()
        |> with_env([:quest, :type], "letter")
        |> with_env([:quest, :master_name], "玄慈")
        |> with_env([:quest, :name], "收信人乙")
        |> with_env([:quest, :id], "quest_receiver_abc")
        |> with_env([:quest, :place], "关外")
        |> with_env([:quest, :limit], 2 * 1440 - 1)

      text = SectQuest.status(p)
      assert text =~ "把信件送到收信人乙(quest_receiver_abc)手中，取回执交差"
      assert text =~ "据说此人前不久曾经在关外出没"
    end
  end

  describe "accept/3 前置门" do
    test "门派不符拒绝；侠客盟无门派豁免" do
      assert {:error, :not_same_family, text} = SectQuest.accept(player(), master(family: "武当派"))
      assert text =~ "你又不是我们武当派的，来捣什么乱？"

      no_fam = %{player() | meta: %{player().meta | env: %{}}}
      assert {:error, :not_same_family, _} = SectQuest.accept(no_fam, master(family: "少林派"))

      no_fam_out = %{no_fam | meta: %{no_fam.meta | env: %{out_family: 1}}}

      assert {:ok, _} =
               SectQuest.accept(no_fam_out, master(family: "侠客盟"),
                 placement: %{place: "大理一带", room_id: "dali:northgate"},
                 rng: const_rng(2)
               )
    end

    test "quest_gift 待答门" do
      p = with_temp(player(), "quest_gift", %{item: "x"})
      assert {:error, :quest_gift_pending, text} = SectQuest.accept(p, master())
      assert text =~ "answer Y|N"
    end

    test "已有 quest：freequest / 他人师父 / kill 催交 / letter 催交" do
      p = with_env(player(), [:quest, :freequest], 1)
      assert {:error, :freequest, text} = SectQuest.accept(p, master())
      assert text =~ "你还是自己锻炼一段时间吧"

      p = with_env(player(), [:quest, :master_id], "other_master")
      assert {:error, :other_master, text} = SectQuest.accept(p, master())
      assert text =~ "哼了一声，没有理会"

      p =
        player()
        |> with_env([:quest, :master_id], "shaolin_xuan_ci")
        |> with_env([:quest, :type], "kill")
        |> with_env([:quest, :name], "恶徒甲")
        |> with_env([:quest, :limit], 2 * 1440 - 1)

      assert {:error, :quest_exists, text} = SectQuest.accept(p, master(), now: 500)
      assert text =~ "那家伙的人头呢"

      p = with_env(p, [:quest, :type], "letter")
      assert {:error, :quest_exists, text} = SectQuest.accept(p, master(), now: 500)
      assert text =~ "他的回执呢"
    end

    test "NPC 重伤门" do
      assert {:error, :master_wounded, text} =
               SectQuest.accept(player(), master(qi: 100, eff_qi: 100, max_qi: 500))

      assert text =~ "捂着胸口"
    end

    test "经验不足 10000 与 quest/assist 协助门" do
      assert {:error, :exp_too_low, text} = SectQuest.accept(player(combat_exp: 9_999), master())
      assert text =~ "就你那点水平"

      p = with_temp(player(), "quest/assist", "someone")
      assert {:error, :assisting, text} = SectQuest.accept(p, master())
      assert text =~ "先办妥了再说吧"
    end
  end

  describe "书信分支（combat_exp < 100000）" do
    test "score < 20 拒绝" do
      assert {:error, :score_too_low, text} =
               SectQuest.accept(player(combat_exp: 50_000, score: 19), master())

      assert text =~ "江湖阅历太差"
    end

    test "成功发信：quest/* 全字段 + spawn_opts + 引踪香可追踪" do
      p = player(combat_exp: 50_000, score: 30)

      assert {:ok, result} =
               SectQuest.accept(p, master(),
                 now: 1000,
                 placement: %{place: "关外", room_id: "guanwai:baihe"},
                 name: "收信人乙"
               )

      assert result.type == "letter"
      assert result.quest.type == "letter"
      assert result.quest.master_id == "shaolin_xuan_ci"
      assert result.quest.family == "少林派"
      assert result.quest.place == "关外"
      assert result.quest.limit == SectQuest.quest_limit(1000, "关外")
      assert String.starts_with?(result.quest.info, "letter_for_")
      assert result.spawn_opts.room_id == "guanwai:baihe"
      assert result.text =~ "这封信你帮我交到"
      assert result.text =~ "然后把回执带回来给我"
    end
  end

  describe "追杀分支（combat_exp >= 100000）" do
    test "未外出历练 / score<100 / 正邪冲突三门" do
      assert {:error, :need_lilian, text} =
               SectQuest.accept(player(combat_exp: 200_000), master())

      assert text =~ "待你外出历练段时间后再说吧"

      p = with_env(player(combat_exp: 200_000), [:out_family], 1)

      assert {:error, :score_too_low, text} =
               SectQuest.accept(
                 %{p | meta: %{p.meta | stats: %{p.meta.stats | score: 99}}},
                 master()
               )

      assert text =~ "增进些阅历"

      good_player = %{p | meta: %{p.meta | stats: %{p.meta.stats | score: 200, shen: 600}}}
      bad_player = %{p | meta: %{p.meta | stats: %{p.meta.stats | score: 200, shen: -600}}}

      assert {:error, :alignment_conflict, text} =
               SectQuest.accept(bad_player, master(shen: 600), now: 1000)

      assert text =~ "误入歧途"

      assert {:error, :alignment_conflict, text} =
               SectQuest.accept(good_player, master(shen_type: -1), now: 1000)

      assert text =~ "假仁假义"
    end

    test "正派师父生成 killed 目标 + quest/* 全字段 + 正邪对白 + 少林专属文案" do
      p =
        player(combat_exp: 200_000)
        |> with_env([:out_family], 1)

      assert {:ok, result} =
               SectQuest.accept(p, master(shen_type: 1),
                 now: 1000,
                 placement: %{place: "西域", room_id: "xiyu:shamo5"},
                 rng: const_rng(2),
                 name: "恶徒甲"
               )

      assert result.type == "kill"
      assert result.quest.type == "kill"
      assert result.quest.family == "少林派"
      assert result.quest.master_name == "玄慈"
      assert result.quest.master_id == "shaolin_xuan_ci"
      assert result.quest.name == result.spec.name
      assert result.quest.id == result.spec.id
      assert result.quest.place == "西域"
      assert result.quest.limit == SectQuest.quest_limit(1000, "西域")
      assert result.spawn_opts.combat_exp == 200_000
      assert result.spawn_opts.shen_align == :good
      assert result.text =~ "虽然我们出家人以慈悲为怀"
      assert result.text =~ "之前完成"
      assert result.vision =~ "小声的对$n吩咐着什么"
    end

    test "中立 / 邪派师父对白分支" do
      p =
        player(combat_exp: 200_000)
        |> with_env([:out_family], 1)

      opts = [
        now: 1000,
        placement: %{place: "大理一带", room_id: "dali:northgate"},
        rng: const_rng(2)
      ]

      assert {:ok, neutral} = SectQuest.accept(p, master(), opts)
      assert neutral.text =~ "我早就看"
      assert neutral.spawn_opts.shen_align == :neutral

      assert {:ok, bad} = SectQuest.accept(p, master(shen_type: -1), opts)
      assert bad.text =~ "所谓大侠屡次和我派作对"
      assert bad.spawn_opts.shen_align == :bad
    end

    test "level 由 quest/next_level + reborn 决定，apply 随之增强" do
      p =
        player(combat_exp: 200_000)
        |> with_env([:out_family], 1)
        |> with_env([:reborn, :count], 1)
        |> with_temp("quest/next_level", 2)

      assert {:ok, result} =
               SectQuest.accept(p, master(),
                 now: 1000,
                 placement: %{place: "终南山", room_id: "quanzhen:shanlu1"},
                 rng: const_rng(2)
               )

      # level = 2 + 1 = 3（CLAMP <= 3），apply armor = 100 + (10 + 3*15) = 155
      assert result.spec.level == 3
      assert result.spec.apply["armor"] == 155
      assert result.text =~ "这次任务凶险得紧"
    end

    test "逃逸重定位（level>0 && random(10)==1）更新 quest/place 与 spawn_opts" do
      p =
        player(combat_exp: 200_000)
        |> with_env([:out_family], 1)
        |> with_temp("quest/next_level", 1)

      # rng.(10) 第一次调用为 1（触发逃逸），后续用固定落点
      rng = fn
        10 -> 1
        3 -> 2
        _ -> 2
      end

      assert {:ok, result} =
               SectQuest.accept(p, master(),
                 now: 1000,
                 placement: %{place: "大理一带", room_id: "dali:northgate"},
                 flee_placement: %{place: "西域", room_id: "xiyu:shamo5"},
                 rng: rng
               )

      assert result.quest.place == "西域"
      assert result.spawn_opts.placement.room_id == "xiyu:shamo5"
      assert result.vision =~ "失踪了"
    end
  end

  describe "阶段 C 交付 / 取消 / 过期" do
    defp killed_player do
      player()
      |> with_env([:quest_count], 2)
      |> with_env([:quest, :type], "kill")
      |> with_env([:quest, :master_id], "shaolin_xuan_ci")
      |> with_env([:quest, :name], "恶徒甲")
      |> with_env([:quest, :id], "quest_target_abc")
      |> with_env([:quest, :level], 2)
      |> with_env([:quest, :limit], 1000)
      |> with_env([:quest, :notice], "die")
    end

    test "on_target_killed/2 仅匹配 quest/id 时打 quest/notice = die" do
      p = killed_player() |> with_env([:quest, :notice], nil)

      assert TreeMap.query(SectQuest.on_target_killed(p, "other").meta.env, [:quest, :notice]) ==
               nil

      marked = SectQuest.on_target_killed(p, "quest_target_abc")
      assert TreeMap.query(marked.meta.env, [:quest, :notice]) == "die"
    end

    test "deliver/3 门：无任务 / 他人师父 / 未击杀" do
      assert {:error, :no_quest, _} = SectQuest.deliver(player(), master())
      assert {:error, :other_master, _} = SectQuest.deliver(killed_player(), master(id: "other"))

      unkilled = with_env(killed_player(), [:quest, :notice], nil)
      assert {:error, :not_killed, text} = SectQuest.deliver(unkilled, master())
      assert text =~ "提头来见我"
    end

    test "deliver/3 按 quest/level 缩放奖励并递增 quest_count / next_level" do
      rng = const_rng(5)

      assert {:ok, result} = SectQuest.deliver(killed_player(), master(), rng: rng)

      # level 2：基础 exp=15+4=19 → *3/2 = 28；pot=9+4=13 → 19；weiwang=8+4=12 → 18；score=9+4=13 → 19
      assert result.rewards.exp == 28
      assert result.rewards.potential == 19
      assert result.rewards.weiwang == 18
      assert result.rewards.score == 19
      assert result.rewards.gongxian == 1
      assert result.quest_count == 3
      assert result.next_level == 3
      assert result.text =~ "满意的点头道：很好"
    end

    test "cancel/3 区分已击杀与放弃文案" do
      assert {:ok, %{text: text}} = SectQuest.cancel(killed_player(), master())
      assert text =~ "听说这人已经被杀了"

      abandoned = with_env(killed_player(), [:quest, :notice], nil)
      assert {:ok, %{text: text}} = SectQuest.cancel(abandoned, master())
      assert text =~ "你干不了就算了"
    end

    test "check_timeout/2 与 clear_quest_env/1" do
      assert :ok = SectQuest.check_timeout(player(), 1_000_000)
      assert {:expired, "quest_target_abc"} = SectQuest.check_timeout(killed_player(), 1_000_000)
      assert :ok = SectQuest.check_timeout(killed_player(), 0)

      cleared = SectQuest.clear_quest_env(killed_player())
      assert TreeMap.query(cleared.meta.env, [:quest]) == nil
      assert TreeMap.query(cleared.meta.env, [:quest_count]) == 2
    end
  end
end
