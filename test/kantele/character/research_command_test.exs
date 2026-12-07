defmodule Kantele.Character.ResearchCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.ResearchCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat
  alias Kantele.Combat.Skills

  @seed {1, 2, 3}

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      max_jing: Keyword.get(opts, :max_jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000)
    }

    stats = %Stats{
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{"sword" => 200}),
      combat_exp: Keyword.get(opts, :combat_exp, 100_000_000),
      potential: Keyword.get(opts, :potential, 100),
      learned_points: Keyword.get(opts, :learned_points, 0)
    }

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, Combat.new()),
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp conn_for(player, opts) do
    conn = build_conn(player)

    case Keyword.get(opts, :room) do
      nil -> conn
      room -> %{conn | private: %{conn.private | room: room}}
    end
  end

  # LPC `random(n)` 与 EX `:rand.uniform(n)` 都按进程随机种子取值；
  # 先算期望值再重置同一种子，可精确断言 gain 而不是仅断言范围。
  defp seeded_gain(improve, seed \\ @seed) do
    :rand.seed(:exsss, seed)
    expected = if improve > 0, do: :rand.uniform(improve) - 1, else: 0
    :rand.seed(:exsss, seed)
    expected
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp updated_meta(conn), do: (conn.private.update_character || conn.character).meta

  # 从频道变更队列取出 vision 广播文本（Helpers.broadcast_vision 的产物）
  defp vision_text(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{topic: Kalevala.Event.Message, data: data}, _opts,
       _fun} ->
        [data.text]

      _ ->
        []
    end)
    |> Enum.join("")
  end

  describe "路由解析" do
    test "research 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("research sword 1")
      assert parsed.module == ResearchCommand
      assert parsed.params["arg"] == "sword 1"
    end

    test "research 裸命令" do
      {:ok, parsed} = Kantele.Character.Commands.parse("research")
      assert parsed.module == ResearchCommand
    end

    test "yanjiu 路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("yanjiu sword")
      assert parsed.module == ResearchCommand
      assert parsed.function == :yanjiu_run
      assert parsed.params["arg"] == "sword"
    end

    test "yanjiu 带次数" do
      {:ok, parsed} = Kantele.Character.Commands.parse("yanjiu sword 5")
      assert parsed.module == ResearchCommand
      assert parsed.params["arg"] == "sword 5"
    end
  end

  describe "research 命令" do
    test "技能等级不足时提示" do
      p = player(skills: %{"sword" => 100})
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 1"})
      assert output_text(conn) =~ "研究"
    end

    test "无参数时提示用法" do
      conn = ResearchCommand.run(build_conn(player()), %{})
      assert output_text(conn) =~ "research"
    end

    test "潜能耗尽时提示" do
      p = player(skills: %{"sword" => 200}, potential: 10, learned_points: 10)
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 5"})
      assert output_text(conn) =~ "潜能"
    end

    test "can_improve_skill 实战经验门拒绝研究" do
      p = player(skills: %{"sword" => 200}, combat_exp: 0)
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 1"})

      assert output_text(conn) =~ "缺乏实战经验"
      assert Stats.skill(updated_meta(conn).stats, "sword") == 200
    end

    test "eff_jing 低于单次消耗时按 LPC 直接拒绝" do
      p = player(skills: %{"sword" => 200}, jing: 5)
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 10"})

      assert output_text(conn) =~ "精力不济"
      assert Stats.skill(updated_meta(conn).stats, "sword") == 200
    end

    test "精力只够一次时中途停止并把 jing 清零" do
      p = player(skills: %{"sword" => 200}, jing: 60)
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 3"})
      meta = updated_meta(conn)

      assert output_text(conn) =~ "累了"
      assert meta.vitals.jing == 0
      assert meta.stats.learned_points == 1
    end

    test "improve 被 random(improve) 消费而非固定 +1" do
      # sword 200 / int 20 / related 0 / difficulty 100：
      # improve = 0 + div(200, 50) + trunc((20/12)^2) = 4 + 2 = 6
      p = player(skills: %{"sword" => 200}, jing: 2000)
      base_conn = build_conn(p)
      expected_gain = seeded_gain(6)

      conn = ResearchCommand.run(base_conn, %{"arg" => "sword 1"})
      meta = updated_meta(conn)

      assert Stats.skill(meta.stats, "sword") == 200 + expected_gain
      assert meta.stats.learned_points == 1
      assert meta.vitals.jing == 1950
      assert output_text(conn) =~ "有些新的领悟"
    end

    test "悟性平方项按 lvl=499/500 分支精确计算" do
      # 499: div(499,50) + trunc((12/12)^2) = 9 + 1 = 10
      # 500: div(500,50) + trunc((12/6)^2)  = 10 + 4 = 14
      p499 = player(skills: %{"sword" => 499}, int: 12)
      conn499_base = build_conn(p499)
      gain_499 = seeded_gain(10)
      conn499 = ResearchCommand.run(conn499_base, %{"arg" => "sword 1"})
      assert Stats.skill(updated_meta(conn499).stats, "sword") == 499 + gain_499

      p500 = player(skills: %{"sword" => 500}, int: 12)
      conn500_base = build_conn(p500)
      gain_500 = seeded_gain(14)
      conn500 = ResearchCommand.run(conn500_base, %{"arg" => "sword 1"})
      assert Stats.skill(updated_meta(conn500).stats, "sword") == 500 + gain_500
    end

    test "guimai / wuxing / 房间 research_improve 依次叠加" do
      # force 200 / int 20：base = 4 + 2 = 6
      # guimai(+30%) -> 7；wuxing(+20%) -> 8；room(+100%) -> 16
      attrs = %{
        "special_skill/guimai" => true,
        "special_skill/wuxing" => true
      }

      p = player(skills: %{"force" => 200}, attributes: attrs)
      base_conn = conn_for(p, room: %{attrs: %{"research_improve" => 100}})
      expected_gain = seeded_gain(16)

      conn = ResearchCommand.run(base_conn, %{"arg" => "force 1"})

      assert Stats.skill(updated_meta(conn).stats, "force") == 200 + expected_gain
    end

    test "guimai 只对 valid_enable(force) 的技能生效" do
      # sword 不 valid_enable("force")：improve 仍为 4
      p = player(skills: %{"sword" => 200}, attributes: %{"special_skill/guimai" => true})
      base_conn = build_conn(p)
      expected_gain = seeded_gain(6)

      conn = ResearchCommand.run(base_conn, %{"arg" => "sword 1"})
      assert Stats.skill(updated_meta(conn).stats, "sword") == 200 + expected_gain
    end

    test "首次研究输出 query_skill_name 招式名" do
      p = player(skills: %{"bagua-quan" => 200})
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "bagua-quan 1"})
      skill_name = Skills.get("bagua-quan").query_skill_name(200)

      assert is_binary(skill_name)
      assert output_text(conn) =~ "对「#{skill_name}」这一招"
    end

    test "auto_regenerate 成功时同一次研究继续" do
      p =
        player(
          skills: %{"sword" => 200, "force" => 200},
          jing: 60,
          max_jing: 200,
          neili: 9000,
          env: %{"auto_regenerate" => 1}
        )

      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 2"})
      meta = updated_meta(conn)
      text = output_text(conn)

      assert text =~ "继续进行研究"
      refute text =~ "累了"
      assert meta.stats.learned_points == 2
      assert meta.vitals.jing == 150
    end
  end

  describe "research.c 前置门（Task #1689 第1步）" do
    test "rooms pigging 标志拒绝" do
      p = player(skills: %{"sword" => 200})
      conn = build_conn(p)
      conn = %{conn | private: Map.put(conn.private, :room_flags, ["pigging"])}

      conn = ResearchCommand.run(conn, %{"arg" => "sword 1"})
      assert output_text(conn) =~ "你还是专心拱猪吧！"
    end

    test "同一秒连续研究拒绝" do
      p = player(skills: %{"sword" => 200})
      meta = PlayerMeta.put_temp(p.meta, "time/research", :erlang.system_time(:second))
      p = %{p | meta: meta}

      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 1"})
      assert output_text(conn) =~ "你刚刚才研究过"
    end

    test "no_fight 房间且 doing != scheme 拒绝" do
      p = player(skills: %{"sword" => 200})
      conn = build_conn(p)
      conn = %{conn | private: Map.put(conn.private, :room_flags, ["no_fight"])}

      conn = ResearchCommand.run(conn, %{"arg" => "sword 1"})
      assert output_text(conn) =~ "这里太纷杂，你没法作研究。"
    end

    test "no_fight 房间但 doing == scheme 放行" do
      p = player(skills: %{"sword" => 200})
      meta = PlayerMeta.put_temp(p.meta, "doing", "scheme")
      conn = build_conn(%{p | meta: meta})
      conn = %{conn | private: Map.put(conn.private, :room_flags, ["no_fight"])}

      conn = ResearchCommand.run(conn, %{"arg" => "sword 1"})
      refute output_text(conn) =~ "这里太纷杂"
    end

    test "战斗中拒绝" do
      combat = %{Combat.new() | enemies: [%{id: "npc-1"}]}
      p = player(skills: %{"sword" => 200}, combat: combat)

      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 1"})
      assert output_text(conn) =~ "临阵磨枪？来不及啦。"
    end

    test "技能不会时拒绝" do
      p = player(skills: %{"sword" => 200})
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "unarmed 1"})
      assert output_text(conn) =~ "这项技能你还不会，研究什么？"
    end

    test "knowledge 类型技能提前拒绝" do
      p = player(skills: %{"literate" => 200})
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "literate 1"})
      assert output_text(conn) =~ "读书只能靠你学习才能提高的。"
    end

    test "technic 类型技能可研究（不被 knowledge 门拦）" do
      p = player(skills: %{"calligraphy" => 200})
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "calligraphy 1"})
      refute output_text(conn) =~ "只能靠你学习才能提高的。"
    end

    test "研究成功后写入 time/research" do
      p = player(skills: %{"sword" => 200})
      before = :erlang.system_time(:second)

      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 1"})
      stored = PlayerMeta.get_temp(updated_meta(conn), "time/research")

      assert is_integer(stored)
      assert stored >= before
    end
  end

  describe "research.c 资格门控（Task #1689 第2步：valid_research / can_learn）" do
    test "valid_research 拒绝三类 cognize 技能研究" do
      for skill_id <- ~w(culture-cognize martial-cognize technic-cognize) do
        p = player(skills: %{skill_id => 200})
        conn = ResearchCommand.run(build_conn(p), %{"arg" => "#{skill_id} 1"})
        assert output_text(conn) =~ "无法通过研究提升"
      end
    end

    test "can_learn：主技能已学会时子技能不再单独研究" do
      # bagua-zhang 的 main_skill 是 baihua-cuoquan；主技能已会时子技能不贡献/不重复研究
      p = player(skills: %{"bagua-zhang" => 200, "baihua-cuoquan" => 100})
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "bagua-zhang 1"})
      assert output_text(conn) =~ "没有必要再单独学习"
    end

    test "can_learn：env/no_learn 禁止学习的技能拒绝研究" do
      p = player(skills: %{"sword" => 200}, env: %{"env/no_learn" => "sword"})
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 1"})
      assert output_text(conn) =~ "禁止学习"
    end

    test "can_learn：内功 valid_force 冲突拒绝研究" do
      # zixia-shengong 的 valid_force 不包含 bagua-xinfa，已学 bagua-xinfa 时研究 zixia-shengong 冲突
      p = player(skills: %{"bagua-xinfa" => 100, "zixia-shengong" => 200})
      conn = ResearchCommand.run(build_conn(p), %{"arg" => "zixia-shengong 1"})
      assert output_text(conn) =~ "冲突不已，根本没办法并存"
    end
  end

  describe "research.c 开局文案与 vision（Task #1689 第2步）" do
    test "开局文案给玩家本人（chinese_number + to_chinese）" do
      p = player(skills: %{"sword" => 200})

      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 3"})
      assert output_text(conn) =~ "你开始研究三次有关「剑法」的奥秘。"
    end

    test "vision 广播给房间其他人且排除行动者" do
      p = player(skills: %{"sword" => 200})

      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 1"})
      assert vision_text(conn) =~ "张三在冥神思索。"
    end

    test "潜能耗尽时不发开局文案与 vision" do
      p = player(skills: %{"sword" => 200}, potential: 0, learned_points: 0)

      conn = ResearchCommand.run(build_conn(p), %{"arg" => "sword 1"})
      refute output_text(conn) =~ "你开始研究"
      refute vision_text(conn) =~ "在冥神思索"
    end
  end

  describe "research.c 相关技能计算（Task #1689 第3步）" do
    test "query_scale 四组表（force / parry / dodge / 默认）" do
      assert ResearchCommand.query_scale("force") == [150, 120, 50, 40, 20, 8, 5, 2, 1]
      assert ResearchCommand.query_scale("parry") == [5, 20, 140, 70, 50, 30, 10, 5, 4, 3, 2, 1]
      assert ResearchCommand.query_scale("dodge") == [80, 100, 30, 10, 8, 5, 2, 1]
      assert ResearchCommand.query_scale("sword") == [80, 120, 90, 55, 30, 15, 5, 2, 1]
    end

    test "valid_enable(\"force\") 的技能按 force 表取 scale" do
      assert ResearchCommand.query_scale("bagua-xinfa") ==
               ResearchCommand.query_scale("force")
    end

    test "双向 valid_enable 收集相关技能并乘 scale" do
      # 研究 force：bagua-xinfa 的 valid_enable("force") 为真 → 反向命中；
      # ls=[200]，scale[0]=150 → 200*150=30000。
      stats = %Stats{
        int: 20,
        skills: %{"force" => 200, "bagua-xinfa" => 200},
        combat_exp: 100_000_000
      }

      assert ResearchCommand.compute_related_bonus(stats, "force") == 30_000
    end

    test "无关技能不贡献（简单求和的旧行为已替换）" do
      stats = %Stats{
        int: 20,
        skills: %{"sword" => 200, "throwing" => 200},
        combat_exp: 100_000_000
      }

      # throwing 的 valid_enable("throwing") 为真，但研究 sword 时双向都不命中
      assert ResearchCommand.compute_related_bonus(stats, "sword") == 0
    end

    test "main_skill 已学会时跳过子技能（LPC 第92-94行）" do
      base = %Stats{int: 20, combat_exp: 100_000_000}
      rng = fn _ -> 1 end

      # bagua-zhang 的 main_skill 是 baihua-cuoquan；主技能未学会时子技能仍贡献。
      # 200 级 query_action 选中第 3 招，权重和 167：
      # eff = 200 + 167*200/1000 = 233；parry scale[0]=5 → 1165。
      stats_without_main = %{base | skills: %{"parry" => 200, "bagua-zhang" => 200}}
      assert ResearchCommand.compute_related_bonus(stats_without_main, "parry", rng) == 1165

      # 主技能已学会（>0）时子技能 bagua-zhang 被跳过；主技能 baihua-cuoquan
      # 自身 valid_enable("parry") 为真，100 级选中第 7 式、权重和 860 → eff=186。
      # ls=[186]，乘 parry scale[0]=5 → 930。
      stats_with_main = %{
        base
        | skills: %{"parry" => 200, "bagua-zhang" => 200, "baihua-cuoquan" => 100}
      }

      assert ResearchCommand.compute_related_bonus(stats_with_main, "parry", rng) == 930
    end

    test "query_action 选中招式的五项权重进入相关技能加成（LPC 第107-118行）" do
      stats = %Stats{
        int: 20,
        skills: %{"parry" => 200, "bagua-quan" => 200},
        combat_exp: 100_000_000
      }

      # rng 恒 1 → NewRandom(8) 取 index 2，权重和 191：
      # eff = 200 + 191*200/1000 = 238；parry scale[0]=5 → 1190。
      assert ResearchCommand.compute_related_bonus(stats, "parry", fn _ -> 1 end) == 1190
    end

    test "query_action 的不同随机选招改变加权加成" do
      stats = %Stats{
        int: 20,
        skills: %{"parry" => 200, "bagua-quan" => 200},
        combat_exp: 100_000_000
      }

      # rng 恒 15 → NewRandom(8) 取 index 7，权重和 482：
      # eff = 200 + 482*200/1000 = 296；parry scale[0]=5 → 1480。
      assert ResearchCommand.compute_related_bonus(stats, "parry", fn _ -> 15 end) == 1480
    end

    test "各门派代表技能的 main_skill 与 LPC 一致" do
      # LPC 66 个 main_skill() 实现的代表样本（覆盖 10 个不同返回值中的 5 个）
      expected = %{
        "bagua-zhang" => "baihua-cuoquan",
        "canhe-zhi" => "canhe-zhi",
        "lianhua-zhi" => "canhe-zhi",
        "guanchong-sword" => "six-finger",
        "emei-jiuyang" => "jiuyang-shengong"
      }

      Enum.each(expected, fn {skill_id, main} ->
        module = Skills.get(skill_id)

        assert is_atom(module) and function_exported?(module, :main_skill, 0),
               "#{skill_id} 缺少 main_skill/0"

        assert module.main_skill() == main, "#{skill_id} 的 main_skill 与 LPC 不一致"
      end)
    end
  end
end
