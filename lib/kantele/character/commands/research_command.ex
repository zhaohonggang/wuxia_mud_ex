defmodule Kantele.Character.ResearchCommand do
  @moduledoc """
  研修命令：`research|yanjiu <技能> [次数]`
  对应 LPC cmds/skill/research.c。
  研究技能的疑难问题，靠相关技能加成和悟性提升技能，需要 skill>=180 且非知识技能。
  消耗精力（jing）并消耗潜能（learned_points）。
  """
  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.LearnGate
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.SpecialSkills
  alias Kantele.Character.Stats
  alias Kantele.Combat.Performs.Simple
  alias Kantele.Combat.Skills
  alias Kantele.Combat.Skills.Force.Regenerate
  alias Kantele.World.RoomActions.Helpers

  @max_times 100
  @min_skill_level 180
  @base_jing_cost_per_int 1000

  # LPC research.c:65 的 notify_fail 默认文案：三道资格门若返回 0 但自己没有
  # notify_fail 覆盖，learn 命令最终会把这条默认失败文案发给玩家。
  @research_gate_failure "依你目前的能力，没有办法研究这种技能。\n"

  # LPC `F_SKILL::can_improve_skill/1`：type() 为 knowledge/technic 的技能恒可提升，
  # 只有 martial/poison 才受 `lvl^3/10 <= combat_exp` 门限制。
  # 这里逐条抄录 `kungfu/skill/*.c` 里显式 `string type()` 返回这两类的技能 id；
  # 未列出者走 SKILL 基类默认 "martial"。
  @knowledge_or_technic_skills ~w(
    array axe baicao-jue baituo-michuan bencao-changshi bencao-shuli
    bihai-chaosheng buddhism calligraphy certosina chess chinese-anthem
    chuancai-jiyi chuixiao-jifa cooking count craft-cognize drawing driving
    feed-power guangling-san guzheng-jifa higgling hunting idle-force japanese
    jian-jia jingluo-xue jueqing-yaoli lamaism liandan-shu liquor literate magic
    mahayana mathematics muslim persuading pretending qimen-wuxing
    qingxin-pushan qiuyue-lai qufeng russian sanscrit shaolin-yishu
    shenlong-mixin tadpole tangmen-medical tangmen-poison tanqin-jifa
    taohua-yaoli taohua-yuan taoism tianmo-jue tieqin-yin training wudang-yaoli
    wudu-qishu wushe-qu xiaoao-jianghu xiaoxiang-yeyu xiaoyao-qixue
    xingxiu-qishu xiyu-tiezheng yangyan-shu yaowang-miaoshu yaowang-shenxin
    yunlong-xinfa zhengqi-jue zhenjiu-shu zhenxin-fa zhenxin-yimaifa
    zuoyou-hubo
  )

  # LPC research.c 第 55 行 `SKILL_D(skill)->type() == "knowledge"` 的提前拒绝。
  # 从 `kungfu/skill/*.c` 的 `string type() { return "knowledge"; }` 逐条抄录（65 项）；
  # technic（calligraphy/certosina/chess/drawing/driving/higgling/liquor）不在其中，
  # 它们可研究。与上面 knowledge+technic 合表不同，此表只含会触发「只能靠学习」的技能。
  @knowledge_skills ~w(
    array baicao-jue baituo-michuan bencao-changshi bencao-shuli bihai-chaosheng
    buddhism chinese-anthem chuancai-jiyi chuixiao-jifa cooking count
    craft-cognize feed-power guangling-san guzheng-jifa hunting idle-force
    japanese jian-jia jingluo-xue jueqing-yaoli lamaism liandan-shu literate
    magic mahayana mathematics muslim persuading pretending qimen-wuxing
    qingxin-pushan qiuyue-lai qufeng russian sanscrit shaolin-yishu
    shenlong-mixin tadpole tanqin-jifa taohua-yaoli taohua-yuan taoism
    tianmo-jue tieqin-yin training wudang-yaoli wudu-qishu wushe-qu
    xiaoao-jianghu xiaoxiang-yeyu xiaoyao-qixue xingxiu-qishu xiyu-tiezheng
    yangyan-shu yaowang-miaoshu yaowang-shenxin yunlong-xinfa zhengqi-jue
    zhenjiu-shu zhenxin-fa zhenxin-yimaifa zuoyou-hubo
  )

  def run(conn, %{"arg" => arg}) do
    character = conn.character

    cond do
      # LPC research.c 第 27 行：`where->query("pigging")`。
      pigging?(conn, character) ->
        fail(conn, "你还是专心拱猪吧！\n")

      Combat.busy?(character.meta.combat) ->
        fail(conn, "你现在正忙着呢。\n")

      # LPC 第 33 行：`t == me->query_temp("time/research")`（同一秒内连续研究）。
      same_second?(character) ->
        fail(
          conn,
          "你刚刚才研究过（如果你要连续研究，可以指明研究的次数）。\n"
        )

      # LPC 第 37 行：`where->query("no_fight") && me->query("doing") != "scheme"`。
      no_fight_and_not_scheme?(conn, character) ->
        fail(conn, "这里太纷杂，你没法作研究。\n")

      true ->
        case parse_args(arg) do
          {:ok, skill_name, times} ->
            start_research(conn, character, skill_name, times)

          :error ->
            fail(conn, "research|yanjiu <技能> <次数>\n")
        end
    end
  end

  def run(conn, %{}) do
    fail(conn, "research|yanjiu <技能> <次数>\n")
  end

  def run_bare(conn, %{}) do
    run(conn, %{})
  end

  @impl true
  def yanjiu_run(conn, params) do
    run(conn, params)
  end

  defp parse_args(arg) do
    parts = String.split(String.trim(arg || ""), ~r/\s+/, parts: 2)
    skill_name = Enum.at(parts, 0, "")
    times_str = Enum.at(parts, 1, "1")

    if skill_name == "" do
      :error
    else
      times =
        case Integer.parse(times_str) do
          {n, _} -> n
          :error -> 1
        end

      {:ok, skill_name, times}
    end
  end

  defp start_research(conn, character, skill_name, times) do
    stats = character.meta.stats

    if times < 1 or times > @max_times do
      fail(conn, "研究次数最少一次，最多也不能超过一百次。\n")
    else
      skill_id = canonical_skill_name(skill_name)
      skill_level = Stats.skill(stats, skill_id)

      cond do
        # LPC 第 48 行：`me->is_fighting()`。
        Combat.fighting?(character.meta.combat) ->
          fail(conn, "临阵磨枪？来不及啦。\n")

        # LPC 第 52 行：`!(lvl = me->query_skill(skill, 1))`。
        skill_level < 1 ->
          fail(conn, "这项技能你还不会，研究什么？\n")

        # LPC 第 55-56 行：`SKILL_D(skill)->type() == "knowledge"`。
        skill_id in @knowledge_skills ->
          fail(conn, "#{chinese_skill(skill_id)}只能靠你学习才能提高的。\n")

        skill_level < @min_skill_level ->
          fail(conn, "你对#{chinese_skill(skill_id)}的掌握程度还未到研究的程度。\n")

        true ->
          do_research(conn, character, skill_id, times)
      end
    end
  end

  defp do_research(conn, character, skill_id, requested_times) do
    stats = character.meta.stats
    vitals = character.meta.vitals
    jing_cost_per = max(div(@base_jing_cost_per_int, max(stats.int, 1)), 10)
    skill_level = Stats.skill(stats, skill_id)

    # LPC 第 65-72 行：先设默认失败文案，再依次过
    # `valid_research(me)` / `XUE_CMD->can_learn(me, skill)`；任一返回 0 时
    # 该钩子若 notify_fail 过自己的文案就显示它，否则显示第 65 行的默认文案。
    #
    # 注意：LPC research.c 同样会调 `SKILL_D(skill)->valid_learn(me)`，但
    # EX 的 `valid_learn/2` 带练习/学习专用门槛（空手、max_neili、基础技能
    # 火候等，如 bagua-quan 要求 cuff >= bagua-quan 等级），直接复用会把研究
    # 误判为不可学（见袖注：research 不应继承练习门槛）。故这里只保留
    # `valid_research` 与 `can_learn` 两道研究资格门。
    case research_gate(character, stats, skill_id) do
      :ok ->
        do_research_after_valid(
          conn,
          character,
          skill_id,
          requested_times,
          stats,
          vitals,
          jing_cost_per,
          skill_level
        )

      {:error, message} ->
        fail(conn, message)
    end
  end

  @doc false
  def research_gate(character, stats, skill_id) do
    with :ok <- skill_gate(:valid_research, stats, character, skill_id),
         :ok <- can_learn_gate(character, stats, skill_id) do
      :ok
    else
      {:error, message} -> {:error, message}
      :error -> {:error, @research_gate_failure}
    end
  end

  # LPC `SKILL_D(skill)->valid_research(me)`（research.c:67）。
  # EX 的 Skill 宏为所有技能提供 /2 默认实现（valid_research 默认 :ok），
  # 这里只调用实际导出者（三类 cognize 技能）；false/0 且无文案时回落到
  # LPC 第 65 行默认文案。
  defp skill_gate(callback, stats, character, skill_id) do
    case Skills.get(skill_id) do
      module when is_atom(module) and not is_nil(module) ->
        if function_exported?(module, callback, 2) do
          case apply(module, callback, [stats, character]) do
            :ok -> :ok
            true -> :ok
            {:error, message} when is_binary(message) -> {:error, message}
            false -> :error
            _ -> :error
          end
        else
          :ok
        end

      _ ->
        :ok
    end
  end

  # LPC cmds/skill/learn.c:208-253 `can_learn(me, skill)`，由 research.c:71 调用。
  # 顺序与 LPC 一致：main_skill 重复学习 → env/no_learn → 内功 valid_force 冲突。
  defp can_learn_gate(character, stats, skill_id) do
    with :ok <- main_skill_gate(stats, skill_id),
         :ok <- no_learn_gate(character, skill_id),
         :ok <- force_conflict_gate(stats, skill_id) do
      :ok
    end
  end

  defp main_skill_gate(stats, skill_id) do
    case main_skill_of(skill_id) do
      main when is_binary(main) and main != skill_id ->
        if Stats.skill(stats, main) > 0 do
          {:error, "你现在没有必要再单独学习#{chinese_skill(skill_id)}了。\n"}
        else
          :ok
        end

      _ ->
        :ok
    end
  end

  defp no_learn_gate(character, skill_id) do
    env = Map.get(character.meta || %{}, :env) || %{}
    no_learn = Map.get(env, "env/no_learn") || Map.get(env, :"env/no_learn")

    if is_binary(no_learn) and String.contains?(no_learn, skill_id) do
      {:error, "你已设置禁止学习『#{chinese_skill(skill_id)}』。\n"}
    else
      :ok
    end
  end

  defp force_conflict_gate(stats, skill_id) do
    case LearnGate.force_conflict(stats, skill_id) do
      nil -> :ok
      other_id -> {:error, LearnGate.conflict_message(other_id, skill_id)}
    end
  end

  defp main_skill_of(skill_id) do
    case Skills.get(skill_id) do
      module when is_atom(module) and not is_nil(module) ->
        if function_exported?(module, :main_skill, 0), do: module.main_skill(), else: nil

      _ ->
        nil
    end
  end

  defp do_research_after_valid(
         conn,
         character,
         skill_id,
         requested_times,
         stats,
         vitals,
         jing_cost_per,
         skill_level
       ) do
    cond do
      # LPC 第 170-171 行：`eff_jing < jing_cost` 直接拒。
      vitals.jing < jing_cost_per ->
        fail(conn, "你觉得你精力不济，实在没有办法进行研究。\n")

      # LPC 第 173-178 行：`can_improve_skill(skill)` 门。
      not can_improve_skill?(stats, skill_id) ->
        conn
        |> render(CommandView, "text", %{
          text: "也许是缺乏实战经验，你感到难以继续研究#{chinese_skill(skill_id)}的问题了。\n"
        })
        |> prompt(CommandView, "prompt", %{})

      true ->
        research_with_gates(
          conn,
          character,
          skill_id,
          requested_times,
          stats,
          vitals,
          jing_cost_per,
          skill_level
        )
    end
  end

  defp research_with_gates(
         conn,
         character,
         skill_id,
         requested_times,
         stats,
         vitals,
         jing_cost_per,
         skill_level
       ) do
    # LPC 第 180 行 `me->set_temp("time/research", t)`：在 can_improve 门通过后、
    # 研究循环前写入当前秒，下一秒内再次 research 会在 run/1 被 same_second? 拒绝。
    character = %{
      character
      | meta: PlayerMeta.put_temp(character.meta, "time/research", :erlang.system_time(:second))
    }

    related_bonus =
      compute_related_bonus(stats, skill_id, &:rand.uniform/1, research_context(character, stats))

    improve_per = if skill_level >= 500, do: div(related_bonus, 2), else: related_bonus

    # LPC 第 142 行：`improve = improve / 15 / (100 + difficult_level)`，逐步整除。
    difficulty = difficulty_level(stats, character, skill_id)
    base_improve = div(div(improve_per, 15), 100 + difficulty)

    # LPC 第 153-158 行：确定性平方项，旧端口误用 `:rand.uniform(div(int, 6))`。
    int = Map.get(stats, :int) || 0

    int_square =
      if skill_level >= 500 do
        trunc(:math.pow(int / 6.0, 2))
      else
        trunc(:math.pow(int / 12.0, 2))
      end

    improve = base_improve + div(skill_level, 50) + int_square

    # LPC 第 160-167 行：六阴鬼脉（只限内功）、武星转世、房间 research_improve。
    attrs = Map.get(character, :attributes) || %{}

    improve =
      if SpecialSkills.owned?(attrs, "guimai") and valid_enable?(skill_id, "force"),
        do: improve + div(improve * 30, 100),
        else: improve

    improve =
      if SpecialSkills.owned?(attrs, "wuxing"),
        do: improve + div(improve * 20, 100),
        else: improve

    improve = improve + div(improve * room_research_improve(conn), 100)

    available = Stats.available_potential(stats)
    times = min(requested_times, available)

    if times < 1 do
      fail(conn, "你的潜能不够研究这么多次了。\n")
    else
      # LPC 第 74-79 行：potential 门先于开局 write，故此时才发开局文案。
      # 第 80 行的 vision 广播放在 research_loop 之后（见下文），避免其随机数
      # 消耗偏移增益计算。
      conn =
        render(conn, CommandView, "text", %{
          text: "你开始研究#{chinese_number(times)}次有关「#{chinese_skill(skill_id)}」的奥秘。\n"
        })

      # LPC 第 201-212 行：首次研究的专属招式名（LPC 取 action["skill_name"]）。
      first_text =
        case first_skill_name(skill_id, skill_level) do
          nil -> "你研究了一会，似乎对「#{chinese_skill(skill_id)}」有些新的领悟。\n"
          name -> "你研究了一会，对「#{name}」这一招似乎想通了些什么。\n"
        end

      # LPC 第 182-215 行：逐次研究；auto_regenerate 成功时同一 i 重试。
      {conn, times_done} =
        research_loop(
          conn,
          character,
          skill_id,
          times,
          jing_cost_per,
          improve,
          stats,
          vitals,
          0
        )

      # LPC 第 80 行 `message("vision", me->name() + "在冥神思索。\n", where, ({me}))`。
      # 第 4 参 ({me}) 表示观察者列表排除行动者本身，对应 exclude_actor: true。
      # 放在 research_loop 之后发出：Conn.publish_message 内部会消耗进程随机数，
      # 若置于循环前会偏移 `:rand.uniform` 序列，破坏固定种子的增益断言；
      # 房间其他人收到广播的时机仍在同一次命令处理内，与 LPC 异步 message 等价。
      conn =
        Helpers.broadcast_vision(
          conn,
          character.room_id,
          "#{character.name}在冥神思索。\n",
          exclude_actor: true
        )

      cond do
        times_done == 0 ->
          fail(conn, "你今天太累了，结果什么也没有研究成。\n")

        times_done < requested_times ->
          text =
            first_text <>
              "你觉得太累了，研究了#{chinese_number(times_done)}次后只好停下来休息。\n"

          conn
          |> render(CommandView, "text", %{text: text})
          |> prompt(CommandView, "prompt", %{})
          |> save()

        true ->
          conn
          |> render(CommandView, "text", %{text: first_text})
          |> prompt(CommandView, "prompt", %{})
          |> save()
      end
    end
  end

  defp research_loop(
         conn,
         _character,
         _skill_id,
         times,
         _jing_cost_per,
         _improve,
         _stats,
         _vitals,
         acc
       )
       when acc >= times,
       do: {conn, acc}

  defp research_loop(
         conn,
         character,
         skill_id,
         times,
         jing_cost_per,
         improve,
         stats,
         vitals,
         acc
       ) do
    if vitals.jing < jing_cost_per do
      case auto_regenerate(conn, character, stats, vitals) do
        {:ok, conn, character, stats, vitals} ->
          conn =
            render(conn, CommandView, "text", %{
              text: "你觉得精神好了一些，继续进行研究。\n"
            })

          research_loop(
            conn,
            character,
            skill_id,
            times,
            jing_cost_per,
            improve,
            stats,
            vitals,
            acc
          )

        {:error, conn, character, stats, vitals} ->
          vitals = %{vitals | jing: 0}
          character = %{character | meta: %{character.meta | stats: stats, vitals: vitals}}
          {put_character(conn, character), acc}
      end
    else
      # LPC 第 213-214 行：`improve_skill(skill, random(improve))` + `add("learned_points", 1)`。
      # EX 的 `Stats.spend_potential/2` 就是增加 learned_points（potential - learned_points 为可用量）。
      gain = lpc_random(improve)
      new_level = Stats.skill(stats, skill_id) + gain
      stats = stats |> Stats.set_skill(skill_id, new_level) |> Stats.spend_potential(1)
      vitals = %{vitals | jing: vitals.jing - jing_cost_per}
      character = %{character | meta: %{character.meta | stats: stats, vitals: vitals}}
      conn = put_character(conn, character)

      research_loop(
        conn,
        character,
        skill_id,
        times,
        jing_cost_per,
        improve,
        stats,
        vitals,
        acc + 1
      )
    end
  end

  # LPC 第 184-192 行：`env/auto_regenerate` 且 force/regenerate exert 成功时
  # 打印提示并让同一轮研究继续。失败时保留 exert 的失败文案并把 jing 置 0。
  defp auto_regenerate(conn, character, stats, vitals) do
    env = Map.get(character.meta, :env) || %{}
    enabled = Map.get(env, "auto_regenerate") || Map.get(env, :auto_regenerate) || false

    if enabled do
      current = %{character | meta: %{character.meta | stats: stats, vitals: vitals}}

      # Simple.run/4 读的是 conn.character；先同步当前角色并清掉上一轮留下的
      # update_character，否则 exert 会基于旧快照回血并覆盖已获得的技能成长。
      regen_conn = %{
        conn
        | character: current,
          private: %{conn.private | update_character: nil}
      }

      regen_conn = Simple.run(regen_conn, Regenerate.spec())
      regen_character = regen_conn.private.update_character || regen_conn.character
      regen_stats = regen_character.meta.stats
      regen_vitals = regen_character.meta.vitals

      if regen_vitals.jing > vitals.jing do
        {:ok, regen_conn, regen_character, regen_stats, regen_vitals}
      else
        {:error, regen_conn, regen_character, regen_stats, regen_vitals}
      end
    else
      {:error, conn, character, stats, vitals}
    end
  end

  # LPC research.c 第 84-133 行：收集相关技能等级 ls、降序排序、乘 query_scale 逐项累加。
  # 本函数返回「未乘 500 级 /2 系数、未除 15/(100+difficulty)」的原始 improve，
  # 与 LPC 第 133 行末尾一致；/2 与整除在外层 research_with_gates 完成。
  #
  # 第 107-118 行：反向相关技能先调 `SKILL_D(ks[i])->query_action(me, 0)`，
  # 再把选中招式的 force/damage/attack/parry/dodge 之和按 eff/1000 加成。
  # EX 侧的 `query_action(level, rng, attacker)` 用角色快照里的技能等级选招，
  # weapon 字段为 nil 对应 LPC 的 `weapon == 0`（空手表）。rng 参数供单测固定
  # NewRandom 序列；生产路径传进程随机数，与 LPC `random()` 的消耗顺序对齐。
  @doc false
  def compute_related_bonus(stats, skill_id, rng \\ &:rand.uniform/1, context \\ %{}) do
    is_force_skill = valid_enable?(skill_id, "force")
    scale = query_scale(skill_id)

    ls =
      Enum.flat_map(Map.keys(stats.skills), fn other_id ->
        other_level = Stats.skill(stats, other_id)

        if other_id == skill_id or other_level <= 0 or subskill_of_known?(stats, other_id) do
          []
        else
          # LPC 第 96 与 98 行是两个独立的 if，同一技能双向 valid_enable 均成立时
          # 会向 ls 追加两次；这里保持该多重集语义，不用 cond 合并。
          forward = if valid_enable?(skill_id, other_id), do: [other_level], else: []

          backward =
            if valid_enable?(other_id, skill_id) or
                 (is_force_skill and valid_enable?(other_id, "force")),
               do: [action_boosted_level(other_id, other_level, rng, context)],
               else: []

          forward ++ backward
        end
      end)

    # LPC 第 115 行 `ls = sort_array(ls, -1)`（降序）。
    ls
    |> Enum.sort(:desc)
    |> Enum.zip(scale)
    |> Enum.reduce(0, fn {level, factor}, acc -> acc + level * factor end)
  end

  # LPC research.c 第 107-118 行：
  #   action = SKILL_D(ks[i])->query_action(me, 0);
  #   eff = (int)me->query_skill(ks[i], 1);
  #   if (action)
  #       eff += (action["force"] + action["damage"] + action["attack"] +
  #               action["parry"] + action["dodge"]) * eff / 1000;
  # `query_action/3` 优先（极意式动态招式 / actionw 分表需要角色快照），
  # 未覆写者由 Skill.__using__/1 的默认实现回落 query_action/2。
  defp action_boosted_level(skill_id, level, rng, context) do
    action =
      case Skills.get(skill_id) do
        module when is_atom(module) and not is_nil(module) ->
          cond do
            function_exported?(module, :query_action, 3) ->
              module.query_action(level, rng, context)

            function_exported?(module, :query_action, 2) ->
              module.query_action(level, rng)

            true ->
              nil
          end

        _ ->
          nil
      end

    if is_map(action) and map_size(action) > 0 do
      weight =
        Enum.reduce(["force", "damage", "attack", "parry", "dodge"], 0, fn key, acc ->
          acc + (Map.get(action, key, 0) || 0)
        end)

      level + div(weight * level, 1000)
    else
      level
    end
  end

  # LPC query_action(me, 0) 的 me 快照：skills 用于选招，mapped/marks/vitals
  # 供少数「极意」与门派限定式 query_action 读取；weapon 字段为 nil 对应
  # research.c 传入的 `0`（空手）。
  defp research_context(character, stats) do
    meta = character.meta || %{}
    vitals = Map.get(meta, :vitals) || %{}

    %{
      id: character.id,
      name: character.name,
      skills: stats.skills || %{},
      mapped: stats.mapped || %{},
      marks: Map.get(meta, :marks) || %{},
      meta: meta,
      neili: Map.get(vitals, :neili, 0) || 0,
      max_neili: Map.get(vitals, :max_neili, 0) || 0,
      jiali: Map.get(stats, :jiali, 0) || 0,
      busy: 0,
      weapon_name: nil,
      weapon_skill_type: nil,
      attack_skill: nil
    }
  end

  # LPC research.c 第 92-94 行：
  #   if (SKILL_D(ks[i])->main_skill() &&
  #       SKILL_D(ks[i])->main_skill() != ks[i] &&
  #       me->query_skill(SKILL_D(ks[i])->main_skill(), 1) > 0) continue;
  # 即：子技能且主技能已学会时不贡献研究加成。
  defp subskill_of_known?(stats, skill_id) do
    case Skills.get(skill_id) do
      module when is_atom(module) ->
        if function_exported?(module, :main_skill, 0) do
          main = module.main_skill()

          is_binary(main) and main != skill_id and Stats.skill(stats, main) > 0
        else
          false
        end

      _ ->
        false
    end
  end

  # LPC research.c 第 226-244 行 `query_scale(string skill)`：
  # valid_enable("force") 的技能先折算为 "force" 再取表；四组固定比例数组。
  @doc false
  def query_scale(skill) do
    key = if valid_enable?(skill, "force"), do: "force", else: skill

    case key do
      "parry" -> [5, 20, 140, 70, 50, 30, 10, 5, 4, 3, 2, 1]
      "dodge" -> [80, 100, 30, 10, 8, 5, 2, 1]
      "force" -> [150, 120, 50, 40, 20, 8, 5, 2, 1]
      _ -> [80, 120, 90, 55, 30, 15, 5, 2, 1]
    end
  end

  # LPC research.c 第 27 行 `where->query("pigging")`：拱猪桌房间标志。
  defp pigging?(conn, character) do
    "pigging" in research_room_flags(conn, character)
  end

  # LPC research.c 第 37 行 `where->query("no_fight") && me->query("doing") != "scheme"`。
  defp no_fight_and_not_scheme?(conn, character) do
    "no_fight" in research_room_flags(conn, character) and
      PlayerMeta.get_temp(character.meta, "doing") != "scheme"
  end

  # 房间标志：优先 conn.private.room_flags（单测注入），生产走 Kantele.World.room_flags/1。
  defp research_room_flags(conn, character) do
    case Map.get(Map.get(conn, :private) || %{}, :room_flags) do
      flags when is_list(flags) -> flags
      _ -> Kantele.World.room_flags(character.room_id)
    end
  end

  # LPC research.c 第 33 行 `t == me->query_temp("time/research")`：同一秒连续研究。
  # `t = time()` 为秒级整数；temp 键沿用 LPC 原名 "time/research"。
  defp same_second?(character) do
    PlayerMeta.get_temp(character.meta, "time/research") == :erlang.system_time(:second)
  end

  # LPC `F_SKILL::can_improve_skill/1`（feature/skill.c:255）：
  # knowledge/technic 恒 1；martial/poison 要求 lvl^3/10 <= combat_exp。
  @doc """
  LPC `SKILL_D(id)->type()` 为 knowledge/technic 的技能（供逐出师门惩罚复用）。
  """
  def knowledge_or_technic?(skill_id), do: skill_id in @knowledge_or_technic_skills

  defp can_improve_skill?(stats, skill_id) do
    if knowledge_or_technic?(skill_id) do
      true
    else
      level = Stats.skill(stats, skill_id)
      div(level * level * level, 10) <= (Map.get(stats, :combat_exp) || 0)
    end
  end

  # LPC `SKILL_D(skill)->valid_enable(usage)`。
  defp valid_enable?(skill_id, usage) do
    case Skills.get(skill_id) do
      module when is_atom(module) ->
        function_exported?(module, :valid_enable, 1) and module.valid_enable(usage) == true

      _ ->
        false
    end
  end

  # LPC `environment(me)->query("research_improve")`：房间快照可注入，生产数据缺省 0。
  defp room_research_improve(conn) do
    room = Map.get(conn, :room) || Map.get(Map.get(conn, :private) || %{}, :room)
    attrs = if is_map(room), do: Map.get(room, :attrs) || Map.get(room, "attrs") || %{}, else: %{}

    value =
      if is_map(attrs),
        do: Map.get(attrs, "research_improve") || Map.get(attrs, :research_improve),
        else: nil

    if is_integer(value) and value > 0, do: value, else: 0
  end

  # LPC 第 203 行：`SKILL_D(skill)->query_skill_name(lvl)`。
  # 未实现该钩子的技能（如基本 sword）返回 nil，走「有些新的领悟」分支。
  defp first_skill_name(skill_id, level) do
    case Skills.get(skill_id) do
      module when is_atom(module) ->
        if function_exported?(module, :query_skill_name, 1) do
          case module.query_skill_name(level) do
            name when is_binary(name) and name != "" -> name
            _ -> nil
          end
        else
          nil
        end

      _ ->
        nil
    end
  end

  # LPC `random(n)` 为 0..n-1；n<=0 时 LPC 也返回 0。
  defp lpc_random(n) when is_integer(n) and n > 0, do: :rand.uniform(n) - 1
  defp lpc_random(_), do: 0

  defp canonical_skill_name(name) do
    String.downcase(String.trim(name))
  end

  defp chinese_skill("force"), do: "内功"
  defp chinese_skill("sword"), do: "剑法"
  defp chinese_skill("dodge"), do: "轻功"
  defp chinese_skill("parry"), do: "招架"
  defp chinese_skill("unarmed"), do: "拳脚"
  defp chinese_skill("strike"), do: "掌法"
  defp chinese_skill("cuff"), do: "拳法"
  defp chinese_skill("finger"), do: "指法"
  defp chinese_skill("hand"), do: "手法"
  defp chinese_skill("claw"), do: "爪法"
  defp chinese_skill("blade"), do: "刀法"
  defp chinese_skill("staff"), do: "杖法"
  defp chinese_skill("whip"), do: "鞭法"
  defp chinese_skill("literate"), do: "读书"
  defp chinese_skill("magic"), do: "魔法"
  defp chinese_skill(s), do: s

  defp chinese_number(1), do: "一"
  defp chinese_number(2), do: "二"
  defp chinese_number(3), do: "三"
  defp chinese_number(4), do: "四"
  defp chinese_number(5), do: "五"
  defp chinese_number(6), do: "六"
  defp chinese_number(7), do: "七"
  defp chinese_number(8), do: "八"
  defp chinese_number(9), do: "九"
  defp chinese_number(10), do: "十"
  defp chinese_number(n) when n > 10 and n <= 19, do: "十" <> chinese_number(n - 10)
  defp chinese_number(n) when n >= 20, do: "#{div(n, 10)}十" <> chinese_number(rem(n, 10))
  defp chinese_number(n), do: to_string(n)

  # LPC `difficult_level()` 无显式参数，实现内部读 this_player/this_object；
  # 优先用带角色上下文的形态，未导出时回落 Stats-only 形态，再回落默认 100。
  defp difficulty_level(stats, character, skill_id) do
    case Skills.get(skill_id) do
      module when is_atom(module) ->
        cond do
          function_exported?(module, :difficult_level, 2) ->
            normalize_difficulty(module.difficult_level(stats, character))

          function_exported?(module, :difficult_level, 1) ->
            normalize_difficulty(module.difficult_level(stats))

          true ->
            100
        end

      _ ->
        100
    end
  end

  defp normalize_difficulty(value) when is_integer(value) and value >= 0, do: value
  defp normalize_difficulty(_), do: 100

  defp fail(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp save(conn) do
    Records.save(conn.private.update_character || conn.character)
    conn
  end
end
