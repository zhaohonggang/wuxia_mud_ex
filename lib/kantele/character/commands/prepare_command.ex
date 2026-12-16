defmodule Kantele.Character.PrepareCommand do
  @moduledoc """
  组合拳术与预备绝招：`prepare` / `bei` / `备招`

  两轨共用一张 `Stats.prepared` 表（usage → id），来源须分清：

  1. 组合拳术（对照 LPC `cmds/skill/prepare.c`，LPC 真身）：
     - 六种拳脚 usage（finger/hand/cuff/claw/strike/unarmed）→ 技能 id，
       对应 LPC `feature/skill.c` 的 `skill_prepare` 表；战斗由
       `Kantele.Combat.AttackPlan.combination/1` 按六 usage 过滤消费，
       NPC 数据 UCL `prepared = { ... }` 块同属此轨（loader `parse_prepared`）。
     - 守卫序照 LPC main/2（见 `run/2` 流水线）：映射表为空硬门 →
       none/`?`/裸列表分支在硬门之后 → 双段「已有一种」拒 → 技能名经
       `query_skill_mapped` 反查解包 → 已练校验（raw）→ `valid_combine` →
       按映射反查种类 → 种类须在六类内；单段在 pmap=1 时须过
       `valid_combine` 对现有组合；`sizeof(pmap) >= 2` 前置拒。
     - 组合合法性：本命令走 `Kantele.Combat.SkillCombos.valid_combine?/2`
       （LPC `SKILL_D(skill)->valid_combine(other)` 的回填表，91 技能、
       103 条有向关系），与 D4 轨的 `prepare_skill/2` 回调无关。
     - `reset_action()` 在 EX 无独立落点：战斗管线每击按当前 prepared
       重派生出招位，准备/取消下次攻击自然生效（与 enable 同注记）。
  2. 预备绝招（EX 自创扩展面，LPC 无此轨）：
     - `prepare <技能> <绝招>` 预备、`prepare <技能> none` 取消该技能预备、
       `prepare <技能>` 查看该技能预备状态。键为其他 usage →
       `"技能/招式"` perform_id，由 `PerformCommand` 的
       `{:prepared, usage}` gates 把关。LPC 无此命令形态与存储面，此轨
       作为 EX 扩展面保留（moduledoc 与 GAP 注记差异），双段形态以
       「两词均非组合段」切入，不与组合轨冲突。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Stats
  alias Kantele.Combat.SkillCombos
  alias Kantele.Combat.Skills

  @valid_types %{
    "claw" => "爪法",
    "cuff" => "拳法",
    "finger" => "指法",
    "hand" => "手法",
    "strike" => "掌法",
    "unarmed" => "拳脚"
  }

  # 与 enable_command 同源的本地表（CHINESE_D 全局词典面待建模，未命中回落 id）
  @skill_chinese %{
    "force" => "内功",
    "sword" => "剑法",
    "blade" => "刀法",
    "staff" => "杖法",
    "whip" => "鞭法",
    "club" => "棍法",
    "hammer" => "锤法",
    "spear" => "枪法",
    "dagger" => "短兵",
    "throwing" => "暗器",
    "finger" => "指法",
    "claw" => "爪法",
    "hand" => "手法",
    "cuff" => "拳法",
    "strike" => "掌法",
    "leg" => "腿法",
    "unarmed" => "拳脚",
    "dodge" => "轻功",
    "parry" => "招架",
    "magic" => "法术",
    "medical" => "医术",
    "poison" => "毒技",
    "cooking" => "厨艺",
    "literate" => "读书",
    "lance" => "枪法",
    "fist" => "拳法",
    "liuxin-jian" => "柳心剑法",
    "liuxi-neigong" => "柳溪内功",
    "martial-cognize" => "武学修养"
  }

  # D4 绝招预备轨的用法推断域（沿既有实现，不动）
  @usages ~w(sword blade whip staff club hammer spear finger hand cuff claw strike unarmed force parry dodge)

  def run(conn, params) do
    character = current(conn)
    tokens = params |> Map.get("action", "") |> String.trim() |> String.split()
    dispatch_tokens(conn, character, tokens)
  end

  defp dispatch_tokens(conn, character, tokens) do
    case tokens do
      [] -> guard_smap(conn, character, &list_combinations/2)
      ["?"] -> list_types(conn)
      ["none"] -> guard_smap(conn, character, &clear_all/2)
      _ -> dispatch_args(conn, character, tokens)
    end
  end

  defp dispatch_args(conn, character, tokens) do
    stats = character.meta.stats

    case tokens do
      _ when length(tokens) >= 3 -> format_guard(conn, stats)
      [arg1, arg2] -> prepare_two(conn, character, stats, arg1, arg2)
      [arg1] -> prepare_one(conn, character, stats, arg1)
    end
  end

  # ===== LPC 序 1：smap 硬门（仅裸列表 / none / 组合路径触发；? 与 D4 轨在门外） =====

  defp guard_smap(conn, character, fun) do
    if map_size(character.meta.stats.mapped || %{}) == 0 do
      fail(conn, "你现在没有使用任何有效特殊技能。\n")
    else
      fun.(conn, character)
    end
  end

  # ===== 裸列表（LPC: pmap 空 → notify_fail；逐六类过滤 query_skill 非零） =====

  defp list_combinations(conn, character) do
    stats = character.meta.stats
    prepared = combos_of(stats)

    if map_size(prepared) == 0 do
      fail(conn, "你现在没有组合任何特殊拳术技能。\n")
    else
      lines =
        @valid_types
        |> Enum.filter(fn {usage, _name} ->
          Stats.skill(stats, usage) != 0 and Map.has_key?(prepared, usage)
        end)
        |> Enum.map(fn {usage, name} ->
          "  #{name} (#{usage})   #{chinese_skill(prepared[usage])}\n"
        end)

      render_text(conn, "以下是你目前组合中的特殊拳术技能。\n" <> Enum.join(lines))
    end
  end

  # ===== ? 种类表（LPC: 按 usage id strcmp 排序） =====

  defp list_types(conn) do
    lines =
      @valid_types
      |> Enum.sort_by(fn {usage, _name} -> usage end)
      |> Enum.map(fn {usage, name} -> "  #{name} (#{usage})\n" end)

    render_text(conn, "以下是可以使用特殊拳术技能的种类：\n" <> Enum.join(lines))
  end

  # ===== none：pmap 空拒；否则逐键取消（LPC: prepare_skill(usage) 无二参） =====

  defp clear_all(conn, character) do
    stats = character.meta.stats
    prepared = combos_of(stats)

    if map_size(prepared) == 0 do
      fail(conn, "你现在没有组合任何特殊拳术技能。\n")
    else
      new_stats =
        Enum.reduce(Map.keys(prepared), stats, fn usage, s ->
          Stats.unprepare_perform(s, usage)
        end)

      new_character = %{character | meta: %{character.meta | stats: new_stats}}

      conn
      |> put_character(new_character)
      |> render_text("取消全部技能准备。\n")
    end
  end

  # ===== 双段（LPC: sscanf 两段分支，两词均为技能名） =====

  defp prepare_two(conn, character, stats, arg1, arg2) do
    combos = combos_of(stats)

    cond do
      # LPC 序：sizeof(pmap) >= 2 前置拒（prepare.c:76-77，在两段判之前）
      map_size(combos) >= 2 ->
        fail(conn, "你现在已经组合了两种特殊技能。\n")

      d4_two?(stats, arg1, arg2) ->
        try_prepare_skill(conn, character, arg1, arg2)

      map_size(combos) == 1 ->
        fail(conn, "你已准备有一种技能了。\n")

      # 映射表为空硬门（LPC prepare.c:26-27 前置判定；EX 放在组合轨执行前——
      # D4 轨在门外：D4 双段不经映射表；组合键非空时 mapped 必非空，硬门不可达）
      map_size(stats.mapped || %{}) == 0 ->
        fail(conn, "你现在没有使用任何有效特殊技能。\n")

      true ->
        combine_two(conn, character, stats, arg1, arg2)
    end
  end

  defp combine_two(conn, character, stats, arg1, arg2) do
    {basic1, skill1} = unwrap_mapped(stats, arg1)
    {basic2, skill2} = unwrap_mapped(stats, arg2)

    cond do
      Stats.skill(stats, skill1) < 1 or Stats.skill(stats, skill2) < 1 ->
        fail(conn, "你至少不会这两种技能其中之一。\n")

      not SkillCombos.valid_combine?(skill1, skill2) ->
        fail(conn, "这两种拳术技能不能组合。\n")

      true ->
        check_usages(conn, character, stats, basic1, skill1, basic2, skill2)
    end
  end

  defp check_usages(conn, character, stats, basic1, skill1, basic2, skill2) do
    basic1 = basic1 || find_usage_by_mapped(stats, skill1)
    basic2 = basic2 || find_usage_by_mapped(stats, skill2)

    cond do
      is_nil(basic1) or is_nil(basic2) ->
        fail(conn, "这两种拳术尚未激发或目前不能准备。\n")

      not Map.has_key?(@valid_types, basic1) ->
        fail(conn, "#{chinese_skill(skill1)}这种技能不需要准备。\n")

      not Map.has_key?(@valid_types, basic2) ->
        fail(conn, "#{chinese_skill(skill2)}这种技能不需要准备。\n")

      true ->
        apply_combine_two(conn, character, stats, basic1, skill1, basic2, skill2)
    end
  end

  defp apply_combine_two(conn, character, stats, basic1, skill1, basic2, skill2) do
    new_prepared =
      stats
      |> Stats.prepared()
      |> Map.put(basic1, skill1)
      |> Map.put(basic2, skill2)

    new_character = %{
      character
      | meta: %{character.meta | stats: %{stats | prepared: new_prepared}}
    }

    conn
    |> put_character(new_character)
    |> render_text("完成技能准备。\n")
  end

  # ===== 单段（LPC: sscanf 一段分支；D4 查看在硬门之外） =====

  defp prepare_one(conn, character, stats, arg1) do
    combos = combos_of(stats)

    cond do
      map_size(combos) >= 2 ->
        fail(conn, "你现在已经组合了两种特殊技能。\n")

      d4_one?(stats, arg1) ->
        try_show_skill_prepare(conn, character, arg1)

      map_size(stats.mapped || %{}) == 0 ->
        fail(conn, "你现在没有使用任何有效特殊技能。\n")

      true ->
        combine_one(conn, character, stats, combos, arg1)
    end
  end

  defp combine_one(conn, character, stats, combos, arg1) do
    {basic, skill} = unwrap_mapped(stats, arg1)

    cond do
      Stats.skill(stats, skill) < 1 ->
        fail(conn, "你不会这种技能。\n")

      map_size(combos) == 1 and
          not SkillCombos.valid_combine?(skill, combos |> Map.values() |> hd()) ->
        fail(conn, "这种技能不能於你现有技能组合。\n")

      true ->
        basic = basic || find_usage_by_mapped(stats, skill)

        cond do
          is_nil(basic) ->
            fail(conn, "这种技能尚未激发或目前不能准备。\n")

          not Map.has_key?(@valid_types, basic) ->
            fail(conn, "#{chinese_skill(skill)}这种技能不需要准备。\n")

          true ->
            new_prepared = Map.put(Stats.prepared(stats), basic, skill)

            new_character = %{
              character
              | meta: %{character.meta | stats: %{stats | prepared: new_prepared}}
            }

            conn
            |> put_character(new_character)
            |> render_text("完成技能准备。\n")
        end
    end
  end

  # ===== 映射解包（LPC: query_skill_mapped(arg) 有则 basic=arg, arg=mapped 值） =====

  defp unwrap_mapped(stats, arg) do
    case Stats.mapped(stats, arg) do
      nil -> {nil, arg}
      mapped -> {arg, mapped}
    end
  end

  # 按「已映射技能 id」反查种类（LPC 108-115 循环；以 @valid_types 键序无关，
  # 仅取首命中——同一技能映射到多个种类在数据上不应发生，命中顺序不影响语义）
  defp find_usage_by_mapped(stats, skill_id) do
    Enum.find_value(@valid_types, fn {usage, _name} ->
      if Stats.mapped(stats, usage) == skill_id, do: usage
    end)
  end

  # ===== D4 绝招预备轨（EX 扩展面，形态判定：与组合段不冲突） =====

  # 双段切入 D4：首词为其绝招名（或 none 确能取消）且该技能未被激发为组合候选
  # ——与 LPC 两段分支的区分点：LPC 两段恒走组合轨（技能名参与映射解包/valid_combine
  # 校验）；EX 仅在第二词确为该技能绝招名/none 时切入 D4，其余双段走组合轨
  # （组合键非空时 LPC 走组合轨，EX 双段须保持组合轨优先；详见文件末附录）
  defp d4_two?(stats, arg1, arg2) do
    combo_candidate?(stats, arg1) == false and
      d4_perform_candidate?(arg1, arg2)
  end

  # 该技能当前是否可走组合轨（已被激发到任一 usage，或已练且属六类用法面）
  defp combo_candidate?(stats, arg1) do
    mapped_to = Stats.mapped(stats, arg1)

    cond do
      is_binary(mapped_to) -> true
      Enum.any?(Map.keys(@valid_types), &(Stats.mapped(stats, &1) == arg1)) -> true
      true -> false
    end
  end

  defp d4_perform_candidate?(skill, arg2) do
    case Skills.get(skill) do
      nil -> false
      module -> arg2 == "none" or Map.has_key?(safe_perform_list(module), arg2)
    end
  end

  defp safe_perform_list(module) do
    if Code.ensure_loaded?(module) and function_exported?(module, :perform_list, 0) do
      module.perform_list() || %{}
    else
      %{}
    end
  end

  # 单段切入 D4 查看：词为已知技能、非种类名、且未被激发为组合候选
  # （已被激发到 usage 的技能名走组合单段——与 LPC 单段一致）
  defp d4_one?(stats, arg1) do
    not Map.has_key?(@valid_types, arg1) and Skills.known?(arg1) and
      not combo_candidate?(stats, arg1)
  end

  defp try_prepare_skill(conn, character, skill, arg2) do
    if arg2 == "none" do
      clear_skill_preparation(conn, character, skill, character.meta.stats)
    else
      with_module(conn, character, skill, arg2)
    end
  end

  defp with_module(conn, character, skill, arg2) do
    case Skills.get(skill) do
      nil -> fail(conn, "该技能未实装绝招列表。\n")
      module -> perform_gate(conn, character, skill, arg2, module)
    end
  end

  defp perform_gate(conn, character, skill, arg2, module) do
    case module.prepare_skill(skill, character) do
      :ok -> finish_perform_prepare(conn, character, skill, arg2, module)
      {:error, reason} -> fail(conn, reason)
    end
  end

  defp finish_perform_prepare(conn, character, skill, arg2, module) do
    case Map.get(module.perform_list(), arg2) do
      nil ->
        fail(conn, "该技能没有名为 #{arg2} 的绝招。\n")

      _perform_module ->
        usage = infer_usage_from_skill(skill)

        case Stats.prepare_perform(character.meta.stats, usage, "#{skill}/#{arg2}") do
          {:ok, new_stats} ->
            new_character = %{character | meta: %{character.meta | stats: new_stats}}

            conn
            |> put_character(new_character)
            |> render_text("预备成功：#{usage} -> #{arg2}\n")

          {:error, reason} ->
            fail(conn, reason)
        end
    end
  end

  defp clear_skill_preparation(conn, character, skill, stats) do
    new_stats =
      stats
      |> Stats.prepared()
      |> Enum.filter(fn {_usage, perform_id} ->
        is_binary(perform_id) and String.starts_with?(perform_id, "#{skill}/")
      end)
      |> Enum.reduce(stats, fn {usage, _perform_id}, s -> Stats.unprepare_perform(s, usage) end)

    new_character = %{character | meta: %{character.meta | stats: new_stats}}

    conn
    |> put_character(new_character)
    |> render_text("已取消 #{skill} 的预备。\n")
  end

  defp try_show_skill_prepare(conn, character, skill) do
    stats = character.meta.stats
    prepared = Stats.prepared(stats)

    skill_prepared =
      Enum.filter(prepared, fn {_usage, perform_id} ->
        is_binary(perform_id) and String.starts_with?(perform_id, "#{skill}/")
      end)

    text =
      if skill_prepared == [] do
        "技能 #{skill} 当前没有预备任何绝招。\n"
      else
        lines =
          Enum.map(skill_prepared, fn {usage, perform_id} ->
            "  #{usage}: #{perform_id}"
          end)

        "技能 #{skill} 当前预备的绝招：\n" <> Enum.join(lines, "\n") <> "\n"
      end

    render_text(conn, text)
  end

  defp infer_usage_from_skill(skill) do
    case Skills.get(skill) do
      nil ->
        "sword"

      module ->
        case Enum.find(@usages, &valid_enable?(module, &1)) do
          nil -> "sword"
          usage -> usage
        end
    end
  end

  defp valid_enable?(module, usage) do
    Code.ensure_loaded?(module) and function_exported?(module, :valid_enable, 1) and
      module.valid_enable(usage)
  end

  # ===== 共通 =====

  # LPC 序：sizeof(pmap) >= 2 在 sscanf >= 3 格式判定之前（prepare.c:76-82）
  defp format_guard(conn, stats) do
    if combo_size(stats) >= 2 do
      fail(conn, "你现在已经组合了两种特殊技能。\n")
    else
      fail(conn, "指令格式：prepare|bei [<技能名称一>|<技能名称二>]\n")
    end
  end

  # 组合轨键计数（仅六类，避免与 D4 绝招键混算）
  defp combo_size(stats) do
    stats
    |> Stats.prepared()
    |> Map.take(Map.keys(@valid_types))
    |> map_size()
  end

  # 组合轨键子表（守卫与 none 的 LPC pmap 口径）
  defp combos_of(stats) do
    stats
    |> Stats.prepared()
    |> Map.take(Map.keys(@valid_types))
  end

  defp chinese_skill(skill_id), do: Map.get(@skill_chinese, skill_id, skill_id)

  defp current(conn), do: conn.private.update_character || conn.character

  defp render_text(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp fail(conn, text), do: render_text(conn, text)

  # 附录（与 LPC 的差异面，仅 D4 轨与硬门位置）：
  # 1. smap 硬门位置：LPC `prepare.c:26-27` 在全部参数分支之前无差别判定
  #    （连 `?` 与 `none` 都在门内）——但 EX 的 `?` 是信息查询、人设空映射时
  #    旧实现已放行且与 enable 的 `?` 通行口径一致，故 `?` 置于门外、裸列表与
  #    none 置于门内、组合路径置于门内、D4 轨置于门外。此为有意的模型差异，
  #    已在 GAP 注记；若后续要求逐字对齐 LPC 门位置，只需把 list_types 前置到
  #    run/2 的门前判定即可（tokens 为 ["?"] 时先过门）。
  # 2. D4 轨切入条件（双段）：仅当首词非组合候选（未被激发到任何 usage）
  #    且第二词确为该技能的绝招名（或 none）时才切入 D4，其余双段恒走组合轨
  #    ——避免 D4 语法劫持技能名词、且与 LPC 两段语义（恒组合轨）在形态上最接近；
  #    组合键 pmap>=2 前置拒与 pmap==1「已准备一种」拒仍先于切入判定（LPC 序，
  #    prepare.c:76-87），故玩家已组合满/已组合一种时双段必走组合轨被拒路径。
  #    单段查看同理：词为已知技能但已被激发者走组合单段，未激发者走 D4 查看。
  # 3. 裸列表在 pmap 非空但六类过滤后为空时，LPC 输出标题在前、零行尾随
  #    （循环零命中仍 write(msg)），EX 同形（join 空串后仅标题）。
end
