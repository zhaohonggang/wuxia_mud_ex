defmodule Kantele.Combat.Fighter do
  @moduledoc """
  参战一方的战斗数据快照（纯数据，供 Engine 公式使用）

  对应 LPC do_attack/3 中通过 query_entire_dbase/query_temp 拿到的双方数据
  """

  defstruct [
    :id,
    :name,
    :pid,
    :room_id,
    :str,
    :dex,
    :con,
    :int,
    :combat_exp,
    :skills,
    # LPC `query_skill("sword")` / `query_skill("dodge")` 等**基本**技能原始等级
    # （不含 `enable` 映射叠加）。`skills` 是「有效等级」（usage 键已叠加特技），
    # 少数 `hit_ob` 的门（如 yuenv-jian 的 `sword*3/5 + random(sword) < dodge`）
    # 读的是基本技能，故另存一份原始表。
    :raw_skills,
    :mapped,
    :applies,
    :busy,
    :jiali,
    :neili,
    :max_neili,
    # LPC `me->query("qi"/"eff_qi"/"max_qi")`：xuedao-dafa 的 `hit_ob` 按
    # 「已损气血比例」算临时攻/伤加成，故攻击方快照必须带三项气血。
    :qi,
    :eff_qi,
    :max_qi,
    :shen,
    :no_kill,
    # LPC `me->query_temp("is_attacking")`：`hit_ob` 里「再打一轮」类技能
    # （liumai-shenjian / liuyang-zhang / xuedao-dafa …）用它防止追加攻击
    # 无限递归（`COMBAT_D->do_attack` 重入自身 `hit_ob`）。
    :is_attacking,
    # LPC `me->query_temp("action_flag")`：出招位（`combatd.c:1369/1383` 只在
    # `fight()` 的第二击前 set 1、打完 delete）。liumai-shenjian / six-finger /
    # rulai-zhang 的 `hit_ob` 用它限定「只在双招的第二击触发」。
    # 该字段由 `AttackPlan` 建模的双招/组合拳路径写入第二击快照，首击恒为 0。
    :action_flag,
    # LPC `me->query("gender")`（wudu-shenzhang 的「非女性」门）与
    # `userp(me)`（shenlong-baiwei 仅 NPC 生效）需要的基础快照字段。
    :gender,
    :is_npc,
    # LPC `query("character")`（人格）：`query_max_craze()` 按此返回
    # 5000/4000/6000，qishang-quan 的自伤分支据此决定是否 `improve_craze`。
    :alignment,
    :attack_skill,
    :weapon_name,
    :weapon_skill_type,
    :marks,
    :freezing_buff,
    :family_name,
    # LPC `query("snake_poison")`（inherit/char/snake.c）：蛇咬命中回调
    # 读这张毒液表（level/perhit/remain/supply），普通角色为 nil。
    :snake_poison,
    # LPC `query_skill_prepared(usage)`（**不是** `query_skill_prepare()` 组合键）：
    # 某用法当前预备的绝招，EX 的 `Stats.prepared/1`。jiasha-fumogong 的
    # `hit_ob` 据此判定（`query_skill_prepared("unarmed")`）。
    :prepared,
    # LPC `query_temp("handing")`：手持的投掷物（金蛇锥），按武器快照同形；
    # 副手兵刃名对应 `query_temp("secondary_weapon")`。
    :handing,
    :secondary_weapon_name,
    # LPC `query_temp(key)` 整表快照：绝招临时标记（如
    # `daojian-guizhen/max_pfm`）须在攻击方进程写、防守方进程的 hit_ob 读。
    :temp,
    # 狂怒体系（`Kantele.Combat.Craze`）：
    # `:craze` = LPC `query_craze()`（`meta.damage.craze`），
    # `:jianu` = LPC `query("jianu")`（`meta.env[:jianu]`，pique 命令设置）。
    # 两者被 `damage_calc` 的主加伤（combatd.c:684-696）与
    # `baihua_cuoquan.hit_ob` 的前置加伤（baihua-cuoquan.c:281）读取。
    :craze,
    :jianu
  ]

  def new() do
    %__MODULE__{
      id: nil,
      name: "",
      pid: nil,
      room_id: nil,
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      combat_exp: 0,
      skills: %{},
      raw_skills: %{},
      mapped: %{},
      applies: %{},
      busy: 0,
      jiali: 0,
      neili: 0,
      max_neili: 0,
      qi: 0,
      eff_qi: 0,
      max_qi: 0,
      shen: 0,
      no_kill: false,
      is_attacking: false,
      action_flag: 0,
      gender: nil,
      is_npc: false,
      alignment: nil,
      attack_skill: "unarmed",
      weapon_name: nil,
      weapon_skill_type: nil,
      marks: %{},
      freezing_buff: false,
      family_name: nil,
      snake_poison: nil,
      prepared: %{},
      handing: nil,
      secondary_weapon_name: nil,
      temp: %{},
      craze: 0,
      jianu: 0
    }
  end

  @doc """
  从角色结构构建战斗快照（只依赖 meta：房间侧裁剪副本同样可用）

  武器决定攻击技能类型（LPC reset_action：weapon->skill_type，否则 unarmed）。
  技能等级按 LPC query_skill 展开为有效等级：基本 + enable 映射的特技，
  攻/防/闪避判定全程使用有效等级（对照 combatd.c skill_power 的入参）。
  """
  def from_character(character) do
    stats = character.meta.stats
    combat = character.meta.combat

    applies = Kantele.Character.Combat.effective_applies(combat)
    weapon = Kantele.Character.Combat.weapon(combat)

    # LPC `combatd.c#fight()` / `reset_action()`：持械时武器 skill_type 优先，
    # 空手则读 `query_skill_prepare()` 的组合键（EX 的 `Stats.prepared/1`，
    # 需过滤掉 D4 预备绝招键），再按 `action_flag` 选当前出招位。
    {attack_skill, _second_attack_skill} =
      Kantele.Combat.AttackPlan.attack_types(%{
        prepared: Kantele.Character.Stats.prepared(stats),
        weapon_skill_type: weapon && Map.get(weapon, :skill_type),
        action_flag: temp_int(character, "action_flag")
      })

    %__MODULE__{
      id: character.id,
      name: character.name,
      pid: character.pid,
      room_id: character.room_id,
      str: Map.get(stats, :str, 0),
      dex: Map.get(stats, :dex, 0),
      con: Map.get(stats, :con, 0),
      int: Map.get(stats, :int, 0),
      combat_exp: Map.get(stats, :combat_exp, 0),
      skills: effective_skills(stats),
      raw_skills: Map.get(stats, :skills) || %{},
      mapped: Map.get(stats, :mapped) || %{},
      applies: applies,
      busy: combat.busy,
      jiali: combat.jiali,
      # NPC 快照常用精简 vitals（如 `%{neili: 0}`），而 Vitals 结构里所有字段都在。
      # 用 Map.get 兼容两种形状：缺 max_neili 时按 0，不再抛 KeyError 打断 yitian 结算。
      neili: Map.get(character.meta.vitals, :neili, 0),
      max_neili: Map.get(character.meta.vitals, :max_neili, 0),
      # LPC `query("qi")` / `query("eff_qi")` / `query("max_qi")`：
      # xuedao-dafa 的 `hit_ob` 按已损气血比例算追加攻/伤，故一并快照。
      qi: Map.get(character.meta.vitals, :qi, 0),
      eff_qi: Map.get(character.meta.vitals, :eff_qi, 0),
      max_qi: Map.get(character.meta.vitals, :max_qi, 0),
      # LPC `me->query("shen")`：正邪值。少数技能招式表用它算动态伤害
      # （qingyun-bian 的 `damage = shen / 1500`）。
      shen: Map.get(stats, :shen) || 0,
      no_kill: no_kill?(character),
      # LPC `query_temp("is_attacking")`：追加攻击期间为真，`hit_ob` 据此不再递归。
      is_attacking: temp_flag(character, "is_attacking"),
      # LPC `query_temp("action_flag")`：出招位（0 = 首击，1 = 双招第二击）
      action_flag: temp_int(character, "action_flag"),
      # LPC `query("gender")`：DB gender 由 Records.apply_to_character 写进 meta.env；
      # 旧存档也可能落在 meta.gender。未设时保持 nil（等价 LPC 返回 0，`!= "女性"` 为真）。
      gender: gender_of(character),
      # LPC `userp(me)`：NonPlayerMeta 即 NPC。
      is_npc: match?(%Kantele.Character.NonPlayerMeta{}, character.meta),
      alignment: Map.get(character.meta, :character),
      attack_skill: attack_skill,
      weapon_name: weapon && Map.get(weapon, :name),
      # LPC `query_action(me, weapon)` 里少数技能按 `weapon->query("skill_type")` 分表
      # （如 never-defeated 的 `switch (weapon ? weapon->query("skill_type") : "default")`），
      # 所以这里存**原始** skill_type（不套 attack_skill 的 `pin → sword` 归一）
      weapon_skill_type: weapon && Map.get(weapon, :skill_type),
      # LPC `me->query("can_learn/xxx/...")` 权限位：少数技能据此换招式表
      # （dugu-jiujian 的 `can_learn/dugu-jiujian/nothing` → 无招表 action2）
      marks: Map.get(character.meta, :marks) || %{},
      # LPC `query_temp("freezing")`：寒冰真气运功后挂的 `freezing` buff（combatd
      # :707 / hanbing-zhenqi.c 的 `hit_ob` 门控）。快照携带，便于跨进程在命中结算里判门。
      freezing_buff: Enum.any?(combat.buffs, &(&1.key == "freezing")),
      # LPC `me->query("family/family_name")`：qiankun-danuoyi 的
      # `query_effect_parry` 只对明教弟子生效，故快照必须带门派名。
      family_name: family_name_of(character),
      # LPC `query("snake_poison")` 是斜杠键仓库（snake_poison/level ...），
      # 由 UCL `env = [ { key = ... value = ... } ]` 落在 meta.env。
      snake_poison: snake_poison_of(character),
      prepared: Kantele.Character.Stats.prepared(stats),
      handing: Map.get(combat.equipped, :handing),
      secondary_weapon_name:
        case Map.get(combat.equipped, :secondary_weapon) do
          nil -> nil
          snapshot -> Map.get(snapshot, :name)
        end,
      temp: Map.get(character.meta, :temp) || %{},
      # 狂怒体系：`query_craze()` 与 `query("jianu")`（见 `Kantele.Combat.Craze`）
      craze: Kantele.Combat.Craze.current(character),
      jianu: Kantele.Combat.Craze.jianu(character)
    }
  end

  defp snake_poison_of(%{meta: %{env: env}}) when is_map(env) do
    poison =
      Enum.reduce(env, %{}, fn
        {"snake_poison/" <> key, value}, acc -> Map.put(acc, key, value)
        _, acc -> acc
      end)

    if map_size(poison) > 0, do: poison, else: nil
  end

  defp snake_poison_of(_), do: nil

  # LPC `me->query("family/family_name")`；无门派时 LPC 返回 0，nil 判定等价。
  defp family_name_of(%{meta: %{family: family}}) when is_map(family),
    do: Map.get(family, :name) || Map.get(family, "name")

  defp family_name_of(_character), do: nil

  # LPC `me->query("gender")`：Records.apply_to_character 写 meta.env["gender"]，
  # 旧存档可能只有 meta.gender；都没有时返回 nil（LPC 未设定时 query() 为 0）。
  defp gender_of(%{meta: meta}) when is_map(meta) do
    env = Map.get(meta, :env) || %{}

    cond do
      is_map(env) and is_binary(Map.get(env, "gender")) -> Map.get(env, "gender")
      is_map(env) and is_binary(Map.get(env, :gender)) -> Map.get(env, :gender)
      true -> Map.get(meta, :gender)
    end
  end

  defp gender_of(_character), do: nil

  # 有效等级展开：每个映射用法叠加特技等级（sword+liuxin-jian、parry+liuxin-jian、
  # force+liuxi-neigong……）。无映射的 NPC 快照原样保留。
  defp effective_skills(%{skills: skills, mapped: mapped}) do
    Enum.reduce(mapped, skills, fn {usage, special_id}, acc ->
      special = Map.get(acc, special_id, 0)

      Map.update(acc, usage, special, &(&1 + special))
    end)
  end

  defp no_kill?(%{meta: %{combat_config: %{no_kill: no_kill}}}) when not is_nil(no_kill),
    do: no_kill

  defp no_kill?(_), do: false

  # LPC `query_temp(key)`：临时变量表落在 `meta.temp`（`Records` 存盘时不持久化）。
  # 缺失、非 map、或值为 nil/0/false 时一律视为假（与 LPC `if (query_temp(...))` 同义）。
  defp temp_flag(%{meta: meta}, key) when is_map(meta) do
    case Map.get(meta, :temp) do
      temp when is_map(temp) -> Map.get(temp, key) not in [nil, false, 0]
      _ -> false
    end
  end

  defp temp_flag(_character, _key), do: false

  # LPC `query_temp(key)` 的整数形态（缺失/非数值按 0）
  defp temp_int(%{meta: meta}, key) when is_map(meta) do
    case Map.get(meta, :temp) do
      temp when is_map(temp) ->
        case Map.get(temp, key) do
          n when is_integer(n) -> n
          _ -> 0
        end

      _ ->
        0
    end
  end

  defp temp_int(_character, _key), do: 0
end

defmodule Kantele.Combat.Round do
  @moduledoc """
  一轮攻击的结算结果（伤害尚未结算进气血）

  `segments` 为带 `$N/$n/$l/$w` 占位符的文案片段，按序拼接后由
  `Kantele.Combat.Messages.interpolate/2` 替换为真实名字

  `conditions` 是本轮命中要在**防守方**身上落的持续状态
  （`[{cnd, para}]`，对应 LPC `victim->affect_by(cnd, para)`），由
  `Kantele.Character.Events.CombatEvent` 在结算时落到防守方 session。

  `plain_damage` / `victim_neili` / `attacker_neili` 来自 `hit_ob` 的可选第 4 元素
  `extra`（对应 LPC `receive_damage("qi", n)` / `victim->add("neili", -n)` /
  `me->add("neili", -n)`）。三者都由 `CombatEvent` 在结算时落地：前两项作用于
  防守方（本进程），`attacker_neili` 经 `combat/attacker-cost` 回传攻击方进程。
  """

  defstruct [
    :outcome,
    :action,
    :limb,
    :damage,
    :wounded,
    :jiali_spent,
    segments: [],
    counter_damage: 0,
    conditions: [],
    # hit_ob 第 4 元素 `extra` 的三项引擎级效果（见 `Skill.hit_ob/5` 文档）：
    # 无创伤气血伤害 / 防守方内力削减 / 攻击方内力自耗
    plain_damage: 0,
    victim_neili: 0,
    attacker_neili: 0,
    # LPC `me->start_busy(n)` 且不伴随追加 do_attack 的情形（jinshe-jian）
    attacker_busy: 0,
    # LPC `me->receive_wound("qi", n)` / `me->receive_heal("qi", n)`（qishang-quan）
    attacker_wound: 0,
    attacker_heal: 0,
    # LPC `me->improve_craze(n)`（qishang-quan 的自伤分支）
    attacker_craze: 0,
    # LPC `me->cost_craze(n)`（combatd.c:687/693 的狂怒加伤消耗）：
    # 与上面的 `attacker_craze`（improve 方向）分列，避免正负混淆。
    # 同样经 `combat/attacker-cost` 回传攻击方进程扣减。
    attacker_craze_cost: 0,
    # LPC `tell_object(me, msg)`：只发给攻击方自己的私有文案（qishang-quan）
    attacker_msg: nil,
    # LPC `victim->receive_wound("jing", n)`：削减防守方 max_jing（非当前 jing）
    victim_jing_wound: 0,
    # LPC `weap->move(environment(me))`：卸下防守方主手武器（含掉落回房间）
    disarm: false,
    # LPC `hit_ob` 内直接调用 `COMBAT_D->do_attack(me, victim, …)` 的追加攻击。
    # 引擎自身不能重入结算（伤害落地在 CombatEvent），故这里只把「要再打几轮、
    # 期间叠加多少 apply/attack|damage、攻击方忙几轮、耗多少内力」交回给
    # CombatEvent 逐轮重放。每项形状见 `normalize_extra_attacks/1`。
    extra_attacks: []
  ]
end

defmodule Kantele.Combat.Engine do
  @moduledoc """
  战斗命中管线（严格对照 `adm/daemons/combatd.c` 的 do_attack/4）

  流程：

  1. 选择招式（映射特技的招式表按等级加权，对应 NewRandom）
  2. `skill_power/3` 计算攻防当量，AP/(AP+DP) 判定闪避
  3. 招架 PP 判定（持械差 ±10 delta；busy 时 dp/pp 除三）
  4. 命中：`(apply/damage + random)/2` 起底，加招式 damage%、加力 jiali、
     force 百分比与力量 bonus；护甲 `random(apply/armor)` 折算创伤
  5. 伤害/创伤封顶折算（>200、>400 两档）

  所有随机数经 `rng/1` 注入（默认 `:rand.uniform/1`），便于单元测试。
  """

  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Messages
  alias Kantele.Combat.Round
  alias Kantele.Combat.Skills

  @type rng :: (pos_integer() -> pos_integer())

  @doc "LPC random(n)：返回 0..n-1"
  @spec rand(rng(), non_neg_integer()) :: non_neg_integer()
  def rand(_rng, n) when n < 1, do: 0
  def rand(rng, n), do: rng.(n) - 1

  @doc """
  经验边际递减（valid_power/1）：超过阈值的部分大幅缩水
  """
  def valid_power(exp) when exp < 2_000_000, do: exp
  def valid_power(exp) when exp < 3_000_000, do: 2_000_000 + div(exp - 2_000_000, 10)
  def valid_power(exp), do: 2_000_000 + 100_000 + div(exp - 3_000_000, 20)

  @doc """
  技能当量（skill_power/3）：level³ 经验边际递减，再按属性 /30 放大

  - 等级 < 1 时退化为 exp/2 * 属性 / 30
  - apply 表的 attack/defense 直接加到等级上
  """
  def skill_power(%Fighter{} = fighter, skill, usage) do
    level = Map.get(fighter.skills, skill, 0) + Map.get(fighter.applies, usage, 0)

    attr =
      case usage do
        :attack -> fighter.str
        _ -> fighter.dex
      end

    cond do
      level < 1 ->
        div(div(valid_power(fighter.combat_exp), 2), 30) * attr

      level > 500 ->
        power = div(level, 10) * level * level
        div(power + valid_power(fighter.combat_exp), 30) * attr

      true ->
        power = div(level * level * level, 10)
        div(power + valid_power(fighter.combat_exp), 30) * attr
    end
  end

  @doc """
  攻击一轮（do_attack 的纯函数化），返回 `%Round{}`
  """
  def attack_round(%Fighter{} = attacker, %Fighter{} = victim, opts \\ []) do
    rng = Keyword.get(opts, :rng, &:rand.uniform/1)

    action = select_action(attacker)

    round = %Round{
      outcome: :hit,
      action: action,
      limb: Messages.random_limb(rng),
      damage: 0,
      wounded: 0,
      jiali_spent: 0,
      segments: ["\n" <> Map.get(action, "action") <> "！\n"]
    }

    ap = max(skill_power(attacker, attacker.attack_skill, :attack), 1)
    dp = defense_power(victim, "dodge", 0, rng, effect_dodge(victim))

    if rand(rng, ap + dp) < dp do
      # (3) AP/(AP+DP)：闪避成功；技能专属文案优先（LPC query_dodge_msg）。
      %{round | outcome: :dodge, segments: round.segments ++ [dodge_msg(victim, round.limb)]}
    else
      parry_check(attacker, victim, round, ap, rng)
    end
  end

  defp parry_check(attacker, victim, round, ap, rng) do
    pp =
      defense_power(
        victim,
        "parry",
        weapon_delta(attacker, victim),
        rng,
        effect_parry(victim)
      )

    if rand(rng, ap + pp) < pp do
      # (4) AP/(AP+PP)：招架成功；映射特技 / 基础 parry 文案优先（LPC query_parry_msg）。
      %{round | outcome: :parry, segments: round.segments ++ [parry_msg(victim)]}
    else
      # 命中成立：进入伤害计算（hit_ob 需 damage_bonus，故在 damage_calc 内调用）
      damage_calc(attacker, victim, round, rng)
    end
  end

  # 命中后调用攻击方映射特技的 hit_ob 钩子（LPC `me`=攻击方，combatd.c:816）。
  # 返回 `{追加创伤, 文案, 持续状态}`；无特技或未实现则 `{0, nil, []}`。
  #
  # 第 3 参按 LPC 原样传 `damage`（护甲折减之后、算出来的伤害）——LPC 源码里
  # 形参名写作 `damage_bonus` 属历史命名，实际入参是 `damage`（见 combatd.c:816
  # 与 707 两处调用的差异：707 是 force 技能，第 3 参才是 force bonus）。
  defp apply_hit_ob(attacker, victim, damage, rng) do
    mapped = Map.get(attacker.mapped, attacker.attack_skill)

    case mapped && Skills.get(mapped) do
      skill_module when is_atom(skill_module) ->
        if function_exported?(skill_module, :hit_ob, 5) do
          skill_module.hit_ob(
            Map.from_struct(attacker),
            Map.from_struct(victim),
            damage,
            0,
            rng
          )
          |> normalize_hit_ob()
        else
          empty_hit_ob()
        end

      _ ->
        empty_hit_ob()
    end
  end

  # 命中回调返回值归一化为 `{wound, msg, affects, extra}`：
  # 技能可回 2/3/4 元组（见 `Kantele.Combat.Skill.hit_ob/5` 文档）。
  defp normalize_hit_ob({wound, msg}) when is_integer(wound),
    do: {max(wound, 0), msg, [], %{}}

  defp normalize_hit_ob({wound, msg, affects}) when is_integer(wound),
    do: {max(wound, 0), msg, List.wrap(affects), %{}}

  defp normalize_hit_ob({wound, msg, affects, extra}) when is_integer(wound) and is_map(extra),
    do: {max(wound, 0), msg, List.wrap(affects), extra}

  defp normalize_hit_ob(_other), do: empty_hit_ob()

  defp empty_hit_ob(), do: {0, nil, [], %{}}

  # 攻击方内功（force 技能）命中回调（LPC `me`=攻击方，combatd.c:707）。
  # 仅当 `jiali>0 且 neili>jiali`（combatd.c:703）时触发；取攻击方映射的
  # force 技能（`attacker.mapped["force"]`）模块，调用其 `hit_ob/5`，返回
  # `{追加创伤, 文案, 持续状态}`，折叠方式与 `apply_hit_ob` 一致。
  # 无 force 技能 / 未实现 hit_ob 则返回 `{0, nil, []}`。
  defp apply_force_hit_ob(attacker, victim, damage, rng) do
    if attacker.jiali > 0 and attacker.neili > attacker.jiali do
      force_skill = Map.get(attacker.mapped, "force")

      case force_skill && Skills.get(force_skill) do
        skill_module when is_atom(skill_module) ->
          if function_exported?(skill_module, :hit_ob, 5) do
            skill_module.hit_ob(
              Map.from_struct(attacker),
              Map.from_struct(victim),
              damage,
              0,
              rng
            )
            |> normalize_hit_ob()
          else
            empty_hit_ob()
          end

        _ ->
          empty_hit_ob()
      end
    else
      empty_hit_ob()
    end
  end

  # 防守当量：busy 时除三（heart_beat 的 dp/3），下限 1。
  #
  # `effect_bonus` 对应 LPC 的两处被动加成：
  #   dodge: `dp += dp / 100 * SKILL_D(dodge_skill)->query_effect_dodge(...)`（combatd.c:561）
  #   parry: `pp += pp / 100 * SKILL_D(parry_skill)->query_effect_parry(...)`（combatd.c:636）
  # 无映射技能时恒为 0，因此旧的四参调用行为完全不变。
  defp defense_power(victim, skill, delta, _rng, effect_bonus) do
    power =
      victim
      |> skill_power(skill, :defense)
      |> Kernel.+(delta)

    power = power + div(power, 100) * effect_bonus

    power =
      case victim.busy > 0 do
        true -> div(power, 3)
        false -> power
      end

    max(power, 1)
  end

  # 防守方映射的 dodge 特技的被动闪避加成（combatd.c:559-562）。
  # 回调接收技能等级切片；缺省 / 未导出 / 非整数一律按 0 处理。
  defp effect_dodge(%Fighter{mapped: mapped, skills: skills}) do
    case Map.get(mapped, "dodge") && Skills.get(Map.get(mapped, "dodge")) do
      skill_module when is_atom(skill_module) ->
        if function_exported?(skill_module, :query_effect_dodge, 1) do
          case skill_module.query_effect_dodge(%{skills: skills}) do
            bonus when is_integer(bonus) and bonus >= 0 -> bonus
            _ -> 0
          end
        else
          0
        end

      _ ->
        0
    end
  end

  defp effect_dodge(_victim), do: 0

  # 防守方映射的 parry 特技的被动招架加成（combatd.c:634-636）。
  # 与 dodge 不同，LPC 钩子还读防守方武器/门派，故回调上下文带这些字段。
  # 缺省 / 未导出 / 非整数一律按 0 处理。
  defp effect_parry(%Fighter{} = victim) do
    skill_id = Map.get(victim.mapped, "parry")

    case skill_id && Skills.get(skill_id) do
      skill_module when is_atom(skill_module) ->
        if function_exported?(skill_module, :query_effect_parry, 1) do
          context = %{
            skills: victim.skills,
            weapon_name: victim.weapon_name,
            weapon_skill_type: victim.weapon_skill_type,
            family_name: victim.family_name
          }

          case skill_module.query_effect_parry(context) do
            bonus when is_integer(bonus) and bonus >= 0 -> bonus
            _ -> 0
          end
        else
          0
        end

      _ ->
        0
    end
  end

  defp effect_parry(_victim), do: 0

  # 闪避文案：防守方映射特技优先（combatd.c:590），未映射时回落到基础
  # `dodge` 技能（LPC `if (!dodge_skill) dodge_skill = "dodge"`），两者都
  # 不提供文案时才用引擎通用文案。
  defp dodge_msg(victim, limb) do
    dodge_hook_text(Map.get(victim.mapped, "dodge"), victim, limb) ||
      dodge_hook_text("dodge", victim, limb) ||
      Messages.dodge_msg()
  end

  # five-avoid 的 LPC 钩子用 `this_player()` 取等级再选招式文案，需要防守方上下文。
  # 优先用 arity 2 形态；其余 67+ 个技能仍走 arity 1 的 limb-only 形态。
  defp dodge_hook_text(nil, _victim, _limb), do: nil

  defp dodge_hook_text(skill_id, victim, limb) when is_binary(skill_id) do
    case Skills.get(skill_id) do
      module when is_atom(module) ->
        if function_exported?(module, :query_dodge_msg, 2) do
          case module.query_dodge_msg(limb, victim) do
            text when is_binary(text) and byte_size(text) > 0 -> text
            _ -> nil
          end
        else
          hook_text(module, :query_dodge_msg, [limb])
        end

      _ ->
        nil
    end
  end

  # 招架文案：映射特技优先，未给字符串时回落基础 `parry`（combatd.c:648-655）。
  # 入参为防守方是否持械（LPC `query_parry_msg(weapon2)`）。
  defp parry_msg(victim) do
    armed? = victim.weapon_name != nil

    hook_text(Map.get(victim.mapped, "parry"), :query_parry_msg, [armed?]) ||
      hook_text("parry", :query_parry_msg, [armed?]) ||
      Messages.parry_msg()
  end

  defp hook_text(nil, _fun, _args), do: nil

  defp hook_text(skill_id, fun, args) when is_binary(skill_id) do
    case Skills.get(skill_id) do
      module when is_atom(module) -> hook_text(module, fun, args)
      _ -> nil
    end
  end

  defp hook_text(module, fun, args) when is_atom(module) do
    if function_exported?(module, fun, length(args)) do
      case apply(module, fun, args) do
        text when is_binary(text) and byte_size(text) > 0 -> text
        _ -> nil
      end
    else
      nil
    end
  end

  # 空手对持械吃亏、持械对空手占优（combatd.c delta ±10）
  defp weapon_delta(attacker, victim) do
    case {attacker.weapon_name != nil, victim.weapon_name != nil} do
      {false, true} -> 10
      {true, false} -> -10
      _ -> 0
    end
  end

  # ---- (5) 命中后的伤害计算 ----

  defp damage_calc(attacker, victim, round, rng) do
    base = Map.get(attacker.applies, damage_key(attacker.attack_skill), 0)
    damage = div(base + rand(rng, base), 2)
    damage = damage + div(Map.get(round.action, "damage", 0) * damage, 100)

    # LPC：damage_bonus 以基础膂力起底，再加力(jiali)/招式 force%
    {jiali, jiali_spent} = jiali_bonus(attacker)
    base_bonus = attacker.str + jiali

    # LPC combatd.c:684-696 狂怒加伤：先 `cost_craze(jianu)`，再按剩余 craze
    # 与 `random(jianu+200) > 200` 掷出「暴怒」追加段。插在招式 `force%`
    # 之前（LPC 顺序：query_str → jianu → force hit_ob → force%）。
    {base_bonus, craze_cost, jianu_msg} = apply_jianu(attacker, base_bonus, rng)

    damage_bonus = force_bonus(round, base_bonus)

    damage =
      if damage_bonus > 0 do
        damage + div(damage_bonus + rand(rng, damage_bonus), 3)
      else
        damage
      end

    # 创伤 = 伤害减去 random(apply/armor)，约 1/2 概率生效（LPC random(3)==1 等），
    # 随后各自封顶
    armor = max(Map.get(victim.applies, :armor, 0), 0)

    {wounded, damage} = wound_split(damage - rand(rng, armor), damage, rng)

    # 攻击特技 hit_ob 钩子（LPC `me`=攻击方，combatd.c:816 第 3 参是 damage）：
    # 返回的追加创伤直接计入本次 wounded（对应 receive_wound("qi", …)），
    # `affects` 是本轮要在防守方身上落的持续状态（对应 affect_by）。
    {extra_wound, hit_msg, affects, hit_extra} = apply_hit_ob(attacker, victim, damage, rng)
    wounded = wounded + extra_wound

    # 攻击方内功（force）命中回调（LPC `me`=攻击方，combatd.c:707 第 3 参是
    # force bonus）。第 3 参传入本引擎的 `damage_bonus`（= force_bonus(str+jiali)，
    # 与 LPC 707 行的 force bonus 同义），供各 force 技能按其 `damage_bonus`
    # 门槛/公式判定。返回的 `{追加创伤, 文案, 持续状态}`：追加创伤直接计入
    # `wounded`（对应 LPC `receive_wound("qi", …)`），持续状态进 round.conditions。
    # 触发条件对齐 combatd.c:703：`jiali>0 且 neili>jiali`。
    # 冰封/冰冻类（freezing-force / hanbing-zhenqi）返回 {0, 文案, 状态}；
    # 九阳/九阴/龙象/太玄等返回各自额外创伤。
    {force_wound, force_msg, force_affects, force_extra} =
      apply_force_hit_ob(attacker, victim, damage_bonus, rng)

    wounded = wounded + force_wound

    # 攻击者根骨影响创伤（con 效果）
    wounded = wounded |> Kernel.-(div(wounded * (attacker.con - 10), 100)) |> max(0)

    # 高身法偶发卸掉整击伤害（dex 效果）
    damage =
      if rand(rng, 100) < div(attacker.dex - 10, 4) + 2 do
        0
      else
        damage
      end

    # 攻击特技 valid_damage 钩子（攻击方映射技能）
    {damage, atk_msg, atk_counter} =
      apply_valid_damage(attacker, victim, damage, round.action, rng)

    # 防守方招架/闪避映射技能的 valid_damage 钩子（LPC me=防守方）
    {damage, def_msg, def_counter} =
      apply_defender_valid_damage(attacker, victim, damage, round.action, rng)

    {counter_damage, counter_msg} =
      Enum.reduce([atk_counter, def_counter], {0, nil}, &accumulate_counter/2)

    segments =
      case damage > 0 do
        true ->
          round.segments ++
            [Messages.damage_msg(damage, Map.get(round.action, "damage_type"))]

        false ->
          round.segments ++ [Messages.no_damage_msg()]
      end

    segments = append_hook(segments, jianu_msg)
    segments = append_hook(segments, atk_msg)
    segments = append_hook(segments, hit_msg)
    segments = append_hook(segments, force_msg)
    segments = append_hook(segments, def_msg)
    segments = append_hook(segments, counter_msg)

    %Round{
      round
      | damage: damage,
        wounded: wounded,
        jiali_spent: jiali_spent,
        counter_damage: counter_damage,
        conditions: List.wrap(affects) ++ List.wrap(force_affects),
        plain_damage: extra_int(hit_extra, :plain_damage) + extra_int(force_extra, :plain_damage),
        victim_neili: extra_int(hit_extra, :victim_neili) + extra_int(force_extra, :victim_neili),
        victim_jing_wound:
          extra_int(hit_extra, :victim_jing_wound) + extra_int(force_extra, :victim_jing_wound),
        disarm: extra_flag(hit_extra, :victim_disarm) or extra_flag(force_extra, :victim_disarm),
        attacker_neili:
          extra_int(hit_extra, :attacker_neili) + extra_int(force_extra, :attacker_neili),
        attacker_busy:
          extra_int(hit_extra, :attacker_busy) + extra_int(force_extra, :attacker_busy),
        attacker_wound:
          extra_int(hit_extra, :attacker_wound) + extra_int(force_extra, :attacker_wound),
        attacker_heal:
          extra_int(hit_extra, :attacker_heal) + extra_int(force_extra, :attacker_heal),
        attacker_craze:
          extra_int(hit_extra, :attacker_craze) + extra_int(force_extra, :attacker_craze),
        attacker_craze_cost: craze_cost,
        attacker_msg:
          extra_text(hit_extra, :attacker_msg) || extra_text(force_extra, :attacker_msg),
        extra_attacks:
          normalize_extra_attacks(Map.get(hit_extra, :extra_attacks)) ++
            normalize_extra_attacks(Map.get(force_extra, :extra_attacks)),
        segments: segments
    }
  end

  # `hit_ob` 第 4 元素 `extra` 的 `:extra_attacks`（LPC `hit_ob` 内直接调
  # `COMBAT_D->do_attack` 的追加攻击）。允许单个 map 或 map 列表，每项归一为：
  #
  #   %{count: 轮数, attack: 临时 apply/attack, damage: 临时 apply/damage,
  #     busy: 攻击方 start_busy 轮数, neili: 攻击方内力自耗, victim_busy: bool}
  #
  # `count` 缺失或 ≤ 0 的项直接丢弃（等价于没有追加攻击）。
  defp normalize_extra_attacks(specs) when is_map(specs), do: normalize_extra_attacks([specs])

  defp normalize_extra_attacks(specs) when is_list(specs) do
    specs
    |> Enum.map(&normalize_extra_attack/1)
    |> Enum.reject(&is_nil/1)
  end

  defp normalize_extra_attacks(_specs), do: []

  defp normalize_extra_attack(spec) when is_map(spec) do
    case extra_int(spec, :count) do
      0 ->
        nil

      count ->
        %{
          count: count,
          attack: extra_int(spec, :attack),
          damage: extra_int(spec, :damage),
          busy: extra_int(spec, :busy),
          neili: extra_int(spec, :neili),
          victim_busy: extra_flag(spec, :victim_busy)
        }
    end
  end

  defp normalize_extra_attack(_spec), do: nil

  # `hit_ob` 第 4 元素 `extra` 里的整数值（缺失/非法按 0）
  defp extra_int(extra, key) when is_map(extra) do
    case Map.get(extra, key) do
      n when is_integer(n) and n > 0 -> n
      _ -> 0
    end
  end

  # `hit_ob` 第 4 元素 `extra` 里的私有文案（非 binary 视为缺失）
  defp extra_text(extra, key) when is_map(extra) do
    case Map.get(extra, key) do
      text when is_binary(text) and text != "" -> text
      _ -> nil
    end
  end

  defp extra_text(_extra, _key), do: nil

  # `hit_ob` 第 4 元素 `extra` 里的布尔开关（如 `:victim_disarm`）
  defp extra_flag(extra, key) when is_map(extra), do: Map.get(extra, key) in [true, 1]
  defp extra_flag(_extra, _key), do: false

  # 命中后调用攻击方映射特技的 valid_damage 钩子；无特技或未实现该回调则原样返回
  defp apply_valid_damage(attacker, victim, damage, action, rng) do
    mapped = Map.get(attacker.mapped, attacker.attack_skill)

    case mapped && Skills.get(mapped) do
      skill_module when is_atom(skill_module) ->
        if function_exported?(skill_module, :valid_damage, 5) do
          run_valid_damage(skill_module, attacker, victim, damage, action, rng)
        else
          {damage, nil, nil}
        end

      _ ->
        {damage, nil, nil}
    end
  end

  # 命中后调用防守方映射（招架/闪避）技能的 valid_damage 钩子（LPC me=防守方）；
  # 顺序折叠各技能返回的伤害修改、文案与反击
  defp apply_defender_valid_damage(attacker, victim, damage, action, rng) do
    mapped_ids =
      [Map.get(victim.mapped, "parry"), Map.get(victim.mapped, "dodge")]
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    Enum.reduce(mapped_ids, {damage, nil, nil}, fn skill_id, {dmg, msgs, counters} ->
      case Skills.get(skill_id) do
        skill_module when is_atom(skill_module) ->
          if function_exported?(skill_module, :valid_damage, 5) do
            {nd, m, c} = run_valid_damage(skill_module, attacker, victim, dmg, action, rng)
            {nd, join_msg(msgs, m), counters ++ List.wrap(c)}
          else
            {dmg, msgs, counters}
          end

        _ ->
          {dmg, msgs, counters}
      end
    end)
  end

  defp run_valid_damage(skill_module, attacker, victim, damage, action, rng) do
    a = Map.from_struct(attacker)
    v = Map.from_struct(victim)

    case skill_module.valid_damage(a, v, damage, action, rng) do
      {d, m} when is_integer(d) -> {d, m, nil}
      {d, m, c} when is_integer(d) -> {d, m, c}
      _ -> {damage, nil, nil}
    end
  end

  defp append_hook(segments, nil), do: segments
  defp append_hook(segments, msg) when is_binary(msg), do: segments ++ ["\n" <> msg]

  defp join_msg(nil, nil), do: nil
  defp join_msg(a, nil), do: a
  defp join_msg(nil, b), do: b
  defp join_msg(a, b), do: a <> "\n" <> b

  # Enum.reduce/3 的回调签名是 (element, acc)：element 为各侧返回的反击或 nil
  defp accumulate_counter(nil, {acc_d, acc_m}), do: {acc_d, acc_m}
  defp accumulate_counter({d, m}, {acc_d, acc_m}), do: {acc_d + d, join_msg(acc_m, m)}

  # 创伤概率门（LPC random(3)==1 或主动杀意下同样判定 ≈ 1/2）：掷中才结算创伤
  defp wound_split(raw_wound, damage, _rng) when raw_wound < 1, do: {0, cap(damage)}

  defp wound_split(raw_wound, damage, rng) do
    case rand(rng, 2) do
      0 -> {cap(raw_wound), cap(damage)}
      _ -> {0, cap(damage)}
    end
  end

  defp damage_key("unarmed"), do: :unarmed_damage
  defp damage_key(_skill), do: :damage

  # 加力：内力富余时以 jiali 点内力换取等量伤害加成
  defp jiali_bonus(attacker) do
    if attacker.jiali > 0 and attacker.neili > attacker.jiali do
      {attacker.jiali, attacker.jiali}
    else
      {0, 0}
    end
  end

  # 招式 force 字段按百分比放大 bonus（action["force"] 效果）
  defp force_bonus(round, damage_bonus) do
    case Map.get(round.action, "force", 0) do
      force when is_integer(force) and force > 0 ->
        damage_bonus + div(force * damage_bonus, 100)

      _ ->
        damage_bonus
    end
  end

  # 伤害封顶折算（>400 与 >200 两档）
  defp cap(value) when value > 400, do: div(value - 400, 4) + 300
  defp cap(value) when value > 200, do: div(value - 200, 2) + 200
  defp cap(value), do: value

  # ---- 狂怒加伤（LPC combatd.c:684-696）----

  # 暴怒文案（原 LPC 带 HIR/NOR 色码，本引擎统一剥色码，保留 $N/$n 占位）
  @jianu_msg_a "$N大喝一声，双目圆睁，一股凌厉的杀气油然而起！\n"
  @jianu_msg_b "$N奋不顾身的扑上前来，招招紧逼$n，毫不容情。\n"

  # LPC：
  #
  #   damage_bonus = me->query_str();
  #   if (my["jianu"])
  #   {
  #       damage_bonus += me->cost_craze(my["jianu"]);
  #       if (me->query_craze() > 1000 &&
  #           random(my["jianu"] + 200) > 200)
  #       {
  #           damage_info += random(2) ? A : B;
  #           me->cost_craze(200 + random(300));
  #           damage_bonus += my["jianu"] * 2;
  #       }
  #   }
  #
  # 三处随机严格同序：`random(jianu+200)` → （命中时）`random(2)` → `random(300)`。
  # `me->query_craze() > 1000` 判的是**第一次 cost_craze 之后**的剩余量。
  # 返回 `{新 damage_bonus, 本次有效消耗的 craze 总量, 暴怒文案 | nil}`。
  defp apply_jianu(%{jianu: jianu, craze: craze} = _attacker, damage_bonus, rng)
       when is_integer(jianu) and jianu > 0 do
    craze = if is_integer(craze) and craze > 0, do: craze, else: 0
    first = min(jianu, craze)
    remaining = craze - first
    damage_bonus = damage_bonus + first

    if remaining > 1000 and rand(rng, jianu + 200) > 200 do
      # LPC 次序：先 `random(2)` 选文案，再 `cost_craze(200 + random(300))`
      msg = if rand(rng, 2) == 0, do: @jianu_msg_a, else: @jianu_msg_b
      second = min(200 + rand(rng, 300), remaining)
      {damage_bonus + jianu * 2, first + second, msg}
    else
      {damage_bonus, first, nil}
    end
  end

  defp apply_jianu(_attacker, damage_bonus, _rng), do: {damage_bonus, 0, nil}

  # ---- 招式选择 ----

  @doc """
  选定本轮招式：优先用映射特技的招式表（query_action），否则用通用拳脚

  传 `attacker` 快照给 `query_action/3` —— LPC 的 `query_action(me, weapon)` 靠
  `weapon` 决定用哪张表（6 个「绝学内功」各有 `actionw`/`actionf` 两张）。
  未覆盖 `query_action/3` 的技能由宏默认实现回落到 `query_action/2`，行为不变。
  """
  def select_action(%Fighter{} = attacker) do
    mapped = Map.get(attacker.mapped, attacker.attack_skill)

    case mapped && Skills.get(mapped) do
      nil ->
        level = Map.get(attacker.skills, attacker.attack_skill, 0)
        Skills.DefaultActions.query_action(attacker.attack_skill, level)

      skill_module ->
        level = Map.get(attacker.skills, mapped, 0)
        skill_module.query_action(level, &:rand.uniform/1, attacker)
    end
  end

  # ---- 战斗状态机桩（对应 LPC combatd 入口） ----

  @doc """
  发起战斗（对应 LPC fight/2）：双方加入竞争者列表，启动心跳回合

  返回 `{:ok, attacker, victim}` 或 `{:error, reason}`
  """
  def fight(attacker, victim), do: {:ok, attacker, victim}

  @doc """
  自动战斗循环（对应 LPC auto_fight/3）：按类型持续出招直到条件满足

  `type`：`:attack` / `:flee` / `:guard` 等
  """
  def auto_fight(attacker, victim, type), do: {:ok, attacker, victim, type}

  @doc """
  战斗公告（对应 LPC announce/2）：昏迷、死亡、复活、击杀广播

  `event`：`:unconcious` | `:die` | `:revive` | `:kill`
  """
  def announce(event, data), do: {:ok, event, data}

  @doc """
  战斗提示信息（对应 LPC set_bhinfo/2）：如太极蓄力提示

  存入角色 temp 或 combat_config.bhinfo，供 prompt/状态栏读取
  """
  def set_bhinfo(character, message), do: character
end
