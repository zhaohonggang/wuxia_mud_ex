defmodule Kantele.Combat.Skill do
  @moduledoc """
  武学 behaviour（对应 LPC `inherit/skill/skill.c` 的契约点）

  招式表存数据（实现模块的 `@actions` module attribute），公式存代码。

  # 实现

      defmodule MySkill do
        use Kantele.Combat.Skill

        @actions [
          %{"action" => "...", "force" => 80, "attack" => 25, "dodge" => 10,
            "parry" => 15, "damage" => 8, "lvl" => 0,
            "damage_type" => "刺伤", "skill_name" => "杨柳依依"}
        ]

        def id, do: "my-skill"
        def valid_enable("sword"), do: true
        def valid_enable(_), do: false
      end

  招式表字段与 LPC 完全一致（八字段）：action/force/attack/dodge/parry/
  damage/lvl/damage_type/skill_name。
  """

  alias Kantele.Character.Stats

  @type rng :: (pos_integer() -> pos_integer())

  @callback id() :: String.t()

  @doc "是否可 enable 到某用法（valid_enable/1）"
  @callback valid_enable(String.t()) :: boolean()

  @doc """
  主技能 id（对应 LPC `string main_skill()`）。

  research.c 用它跳过子技能：`main_skill() && main_skill()!=ks[i] &&
  query_skill(main_skill(),1)>0` 时不让子技能贡献研究加成。
  默认 nil（非子技能）；66 个 LPC 技能定义了它，返回值见各模块。
  """
  @callback main_skill() :: String.t() | nil

  @doc """
  带角色上下文的 `valid_enable`（对应 LPC 里读 `this_player()` 的实现）

  极少数技能的 LPC `valid_enable` 依赖角色状态（如 `jiuyin-shengong` 的
  `me->query("reborn")`：未转世只能 enable 到 `force`）。`valid_enable/1`
  拿不到角色，故这类技能额外实现本回调；`EnableCommand` 优先调它，其余技能
  由宏默认实现回落到 `valid_enable/1`。
  """
  @callback valid_enable(String.t(), term()) :: boolean()

  @doc "学习门槛校验（valid_learn/1）"
  @callback valid_learn(Stats.t()) :: :ok | {:error, String.t()}

  @doc """
  带角色上下文的学习门槛校验（可选 valid_learn/2）

  LPC `valid_learn(object me)` 会读 `me` 的 `max_neili`（在 Vitals，不在 Stats）
  以及临时装备状态（空手检查）。引擎的 `valid_learn/1` 只拿到 `Stats`，
  故需要 `max_neili` / 装备判断的技能额外实现本回调；默认回落到 `valid_learn/1`
  （忽略角色上下文，与既有迁移一致）。`character` 为 `%{meta: %{vitals: vitals}}`
  形状的任意结构（学习事件传学徒的 vitals，练习命令传自身 character）。
  """
  @callback valid_learn(Stats.t(), term()) :: :ok | {:error, String.t()}

  @doc """
  研究门槛校验（valid_research/2，LPC research.c:67）

  LPC 全库只有 culture-cognize / martial-cognize / technic-cognize 覆写
  `int valid_research(object me)`，三者均无条件 `notify_fail` 拒绝研究。
  其余技能沿用基类默认放行；默认实现返回 `:ok`。
  """
  @callback valid_research(Stats.t(), term()) :: :ok | {:error, String.t()}

  @doc """
  内功共存校验（valid_force/1，b5/P10）

  入参为另一门内功的 skill id；返回自身是否接受与其共存。
  `"*"` 为通配查询（learn.c:230 的短路语义）。默认无条件共存。
  """
  @callback valid_force(String.t()) :: boolean()

  @doc """
  是否允许一次 `fight()` 连出两击（对应 LPC `int double_attack()`）。

  LPC `combatd.c:1357` 在 `random(dex) >= 8` 通过后调用本钩子；全库 14 个技能
  恒返回 1，其余继承基类默认 0。引擎默认 `false`，故只有明确实现者才开放。
  """
  @callback double_attack() :: boolean()

  @doc "练习一次的消耗（practice_skill 的 qi/neili 消耗）"
  @callback practice_cost() :: %{qi: non_neg_integer(), neili: non_neg_integer()}

  @doc """
  按等级加权随机选一招（query_action + NewRandom）

  LPC 的 `query_action(object me, object weapon)` 有两个参数，其中 `weapon`
  决定用哪张招式表（如绝学内功的 `actionw` / `actionf`）。引擎的
  `query_action/1`、`query_action/2` 拿不到角色上下文，所以**武器相关**的技能
  额外实现可选的 `query_action/3(level, rng, attacker)`；`attacker` 是
  `Kantele.Combat.Fighter` 快照（含 `:weapon_name`、`:skills`）。
  未实现者由宏默认实现回落到 `query_action/2`。
  """
  @callback query_action(non_neg_integer()) :: map()
  @callback query_action(non_neg_integer(), rng()) :: map()
  @callback query_action(non_neg_integer(), rng(), term()) :: map()

  @doc "绝招列表：短名 -> 实现 module（perform_action_file 映射）"
  @callback perform_list() :: %{String.t() => module()}

  @doc "运功列表：功能名 -> 实现 module（exert_function_file 映射）"
  @callback exert_list() :: %{String.t() => module()}

  @doc """
  伤害再判定钩子（对应 LPC valid_damage/4，如 taiji-quan 的借力打力）

  命中伤害算定后调用；返回 `{new_damage, message | nil}` 或
  `{new_damage, message, counter}`，其中 `counter` 为
  `{counter_damage :: integer(), counter_msg :: String.t()} | nil`，
  表示对攻击者造成的回弹/反击（由引擎累加进 `Round.counter_damage`）。
  `new_damage` 可为负表示完全化解并使伤害回弹；`message` 追加到战报文案。
  `rng` 为注入的随机函数（0 基，对齐 LPC `random(n)`）。

  引擎分两侧调用：攻击方映射技能（攻击特技）与防守方映射的招架/闪避技能
  （LPC 的 `me`=防守方），两侧返回的伤害修改与反击被顺序折叠。
  """
  @callback valid_damage(
              map(),
              map(),
              non_neg_integer(),
              map(),
              (non_neg_integer() -> non_neg_integer())
            ) ::
              {non_neg_integer(), String.t() | nil}
              | {non_neg_integer(), String.t() | nil, {integer(), String.t()} | nil}

  @doc """
  命中回调（对应 LPC `mixed hit_ob(object me, object victim, int damage_bonus[, int factor])`）

  调用点严格对照 `adm/daemons/combatd.c:816`：

  ```c
  if (martial_skill = me->query_skill_mapped(attack_skill))
      foo = SKILL_D(martial_skill)->hit_ob(me, victim, damage);
  ```

  即**攻击技能**的 `hit_ob` 在「闪避/招架/护甲都已过、`damage` 已算出」之后调用，
  第 3 参是**算出来的伤害 `damage`**（LPC 源码里形参名叫 `damage_bonus` 是历史
  遗留命名，实际值取 `damage`）。注意与 `combatd.c:707` 的 **force 技能**
  `hit_ob(me, victim, damage_bonus, jiali)` 区分：那一路在伤害计算**之前**、
  第 3 参才是 force bonus，本行为契约只覆盖攻击技能这一路。

  返回值：

  - `{extra_wound, msg}` —— 常用形式；
  - `{extra_wound, msg, affects}` —— 附带持续状态（`affects :: [{cnd, para}]`）；
  - `{extra_wound, msg, affects, extra}` —— 再附带引擎级效果（`extra :: map()`，见下）。

  其中：

  - `extra_wound` 追加到本次创伤（对应 LPC `victim->receive_wound("qi", …)`）；
  - `msg` 追加到战斗文案（可含 `$N/$n/$l` 占位，由渲染层替换）；
  - `affects` 里的每一项对应一次 `victim->affect_by(cnd, para)`，由
    `Kantele.Character.ConditionEvent.apply_poison_condition/3` 落到防守方
    session（`para` 至少含 `"level"/"duration"/"id"`，缺 `"remain"` 时按
    LPC `mixed_poison` 折算为 `level * duration`）。保留字 `"busy"` 不走条件
    daemon，直接 `Combat.start_busy/2`（对应 LPC `victim->start_busy(n)`）。
  - `extra` 的三项引擎级效果（都可省略）：

    | 键 | 含义 | 对应 LPC |
    |---|---|---|
    | `:plain_damage` | 追加**无创伤**气血伤害（叠加进 `round.damage`） | `victim->receive_damage("qi", n)` |
    | `:victim_neili` | 削减防守方内力（本进程即防守方，直接落地） | `victim->add("neili", -n)` / `set("neili", 0)` |
    | `:attacker_neili` | 攻击方内力自耗（跨进程，经 `combat/attacker-cost` 回传） | `me->add("neili", -n)` |
    | `:attacker_busy` | 攻击方忙乱（独立键，无需伴随 `:extra_attacks`） | `me->start_busy(n)` |
    | `:attacker_wound` | 攻击方自伤气血（跨进程回传） | `me->receive_wound("qi", n)` |
    | `:attacker_heal` | 攻击方自愈气血（跨进程回传） | `me->receive_heal("qi", n)` |
    | `:attacker_craze` | 攻击方怒气增长（跨进程回传，按人格上限钳制） | `me->improve_craze(n)` |
    | `:attacker_msg` | 只发给攻击方自己的私有文案（跨进程回传） | `tell_object(me, msg)` |
    | `:victim_jing_wound` | 防守方**精神上限**创伤（削 max_jing，非当前 jing） | `victim->receive_wound("jing", n)` |
    | `:victim_disarm` | 卸下防守方主手武器并掉落回房间（保留 item_id 与自定义属性） | `weap->move(environment(me))` + `reset_action()` |
    | `:extra_attacks` | 追加攻击：`%{count:, attack:, damage:, busy:, neili:, victim_busy:}` 或其列表（见下） | `hit_ob` 内直接 `COMBAT_D->do_attack(me, victim, …)` |

  `:extra_attacks` 各字段（全部可省略，`count` 必填且 ≤ 0 时该项丢弃）：

    | 字段 | 含义 | 对应 LPC |
    |---|---|---|
    | `count` | 追加攻击**轮数**（`do_attack` 循环次数） | `for (i = 0; i < n; i++) do_attack(...)` |
    | `attack` | 追加期间临时 `apply/attack` 加成 | `add_temp("apply/attack", n)` |
    | `damage` | 追加期间临时 `apply/damage`（拳脚为 `apply/unarmed_damage`）加成 | `add_temp("apply/damage", n)` |
    | `busy` | 攻击方 `start_busy` 轮数（只施加一次） | `me->start_busy(n)` |
    | `neili` | 攻击方内力自耗（只施加一次，跨进程回传） | `me->add("neili", -n)` |
    | `victim_busy` | 每轮开打前若防守方不忙且 `random(2)` 成立则令其忙 1 轮 | `victim->start_busy(1)` |

  引擎在追加期间自动置 `is_attacking`（对应 `set_temp("is_attacking", 1)`），
  技能侧可据入参第 1 个 map 的 `:is_attacking` 阻断递归。

  绝大多数技能不实现（回落 `{0, nil}`）。
  """
  @callback hit_ob(
              map(),
              map(),
              non_neg_integer(),
              integer(),
              (non_neg_integer() -> non_neg_integer())
            ) ::
              {non_neg_integer(), String.t() | nil}
              | {non_neg_integer(), String.t() | nil, list()}
              | {non_neg_integer(), String.t() | nil, list(), map()}

  @doc "绝招预备门槛（对应 LPC prepare_skill）：在 `prepare <技能> <绝招>` 时由命令层调用，
  返回 :ok 表示允许预备，{:error, reason} 表示拒绝并给出文案。
  默认实现恒返回 :ok，绝大多数技能无需覆盖。"
  @callback prepare_skill(String.t(), term()) :: :ok | {:error, String.t()}

  @doc """
  练习前置校验（对应 `practice_skill` 的 qi/neili / 空手门槛）

  入参为练习命令传入的角色快照（至少含 `meta.vitals`；需要空手检查时
  还读 `meta.combat.equipped`）。返回 `:ok` 或出错文案。
  """
  @callback practice_check(map()) :: :ok | {:error, String.t()}

  @doc "学习难度系数（对应 difficult_level/1，越小越容易升级）"
  @callback difficult_level(Stats.t()) :: non_neg_integer()

  @doc """
  需读取角色状态（门派/转世/权限位）的学习难度钩子。

  LPC `difficult_level()` 无形参，实现内部用 `this_player()`/`this_object()`；
  引擎优先调本形态，未导出时回落 `difficult_level/1`。
  """
  @callback difficult_level(Stats.t(), term()) :: non_neg_integer()

  @doc "被动招架加成（对应 query_effect_parry/1，按等级阶梯）"
  @callback query_effect_parry(Stats.t()) :: non_neg_integer()

  @doc "被动闪避加成（对应 query_effect_dodge/1）"
  @callback query_effect_dodge(Stats.t()) :: non_neg_integer()

  @doc """
  特殊内功的内力上限成长贡献（对应 LPC `query_neili_improve(object me)`）

  `stats` 提供技能等级/根骨，`character` 提供性别、门派、出家状态、sex 记录等
  仅角色快照可得的字段。默认 0（绝大多数技能没有该钩子）。
  """
  @callback query_neili_improve(Stats.t(), term()) :: non_neg_integer()

  @doc """
  闪避成功时的技能专属文案（对应 LPC `query_dodge_msg(limb)`）

  入参为受击部位；返回 `nil` 或空串时由引擎回落到通用 `Messages.dodge_msg()`。
  未实现此钩子的技能不参与文案选择。
  """
  @callback query_dodge_msg(String.t()) :: String.t() | nil

  @doc """
  需按防守方状态选文案的技能可用的扩展形态（LPC 在钩子里读 `this_player()`）。

  引擎优先调用此形态；未导出时回落 `query_dodge_msg/1`。
  """
  @callback query_dodge_msg(String.t(), term()) :: String.t() | nil

  @doc """
  招架成功时的技能专属文案（对应 LPC `query_parry_msg(weapon)`）

  入参为防守方是否持械；返回 `nil` 或空串时由引擎回落到通用
  `Messages.parry_msg()`。未实现此钩子的技能不参与文案选择。
  """
  @callback query_parry_msg(boolean()) :: String.t() | nil

  @doc "技能升级回调（对应 skill_improved/1），可在升级时改属性/解锁，返回新 stats"
  @callback skill_improved(Stats.t()) :: Stats.t()

  @doc """
  带角色上下文的技能升级回调（对应 LPC `skill_improved(object me)`）。

  LPC 的回调能读 `me` 的 vitals/marks/conditions 并 `tell_object`；引擎的
  `skill_improved/1` 只拿 Stats，故需要这些能力的技能实现 `/2`：
  返回 `{stats, notices}`，其中 `notices` 为 `tell_object/write` 的私有文案，
  由 `Kantele.Character.SkillUpgrade` 侧载到 `stats.skill_notices`。
  默认实现回落到 `/1` 且无文案；未实现 `/2` 的技能不受影响。
  """
  @callback skill_improved(Stats.t(), term()) :: {Stats.t(), [String.t()]}

  @doc "技艺菜单（对应 LPC `query_menu(object me)`），目前只有 chuancai-jiyi 定义"
  @callback query_menu(term()) :: map()

  @doc "绝招文件路由（对应 perform_action_file/2）：招式名 -> 实现 module"
  @callback perform_action_file(String.t()) :: module() | nil

  @doc """
  曲目技能效果钩子（对应 LPC `SKILL_D(arg)->do_effect(me)`，歌谱技能专用）

  仅歌谱类技能（碧海潮生曲等）实现；入参 `conn` 供房间级广播 / 状态改写，
  `character` 为演奏者（actor）。绝大多数武学不实现此回调 —— 由
  `ItemActions.Play` 经 `Skills.get(arg)` + `function_exported?(:do_effect, 2)`
  守卫调用：未登记或未导出时**不调用**，演奏只播分级文案 + `start_busy`，
  与 LPC 在技能缺省时的行为一致。P9 把歌谱技能迁移为真实实现后自动接通，
  无需改 `Play`。
  """
  @callback do_effect(Kalevala.Character.Conn.t(), Kalevala.Character.t()) ::
              Kalevala.Character.Conn.t()

  @optional_callbacks [
    perform_list: 0,
    exert_list: 0,
    valid_damage: 5,
    hit_ob: 5,
    practice_check: 1,
    difficult_level: 1,
    difficult_level: 2,
    query_effect_parry: 1,
    query_effect_dodge: 1,
    query_neili_improve: 2,
    query_dodge_msg: 1,
    query_dodge_msg: 2,
    query_parry_msg: 1,
    skill_improved: 1,
    skill_improved: 2,
    query_menu: 1,
    perform_action_file: 1,
    do_effect: 2,
    main_skill: 0,
    query_action: 3,
    valid_enable: 2,
    valid_research: 2,
    prepare_skill: 2,
    double_attack: 0
  ]

  defmacro __using__(_opts) do
    quote do
      @behaviour Kantele.Combat.Skill

      import Kantele.Combat.Skill, only: [new_random: 1, new_random: 2]

      @doc false
      def main_skill, do: nil

      @doc false
      def valid_learn(_stats), do: :ok

      # 带角色上下文的学习门槛：默认忽略角色，回落到 valid_learn/1。
      # 需要 max_neili / 装备判断的技能（LPC valid_learn 读 me->query("max_neili")、
      # me->query_temp("weapon")）才覆盖本回调。
      @doc false
      def valid_learn(stats, _character), do: valid_learn(stats)

      # LPC research.c:67 的 SKILL_D(skill)->valid_research(me)：基类无此钩子，
      # 只有三类 cognize 技能覆写；默认无条件放行。
      @doc false
      def valid_research(_stats, _character), do: :ok

      # 带角色上下文的 valid_enable：默认忽略角色，回落到 valid_enable/1。
      # 只有 LPC 里读 `this_player()` 的技能（如 jiuyin-shengong 的 reborn 门控）才覆盖。
      @doc false
      def valid_enable(usage, _character), do: valid_enable(usage)

      # 武器感知选招：默认忽略角色快照，回落到 query_action/2。
      # 只有 LPC `query_action(me, weapon)` 分两张表的技能（绝学内功）才覆盖。
      @doc false
      def query_action(level, rng, _attacker), do: query_action(level, rng)

      @doc false
      def valid_force(_other), do: true

      # LPC 基类 `int double_attack() { return 0; }`：只有 14 个技能覆写为 1。
      @doc false
      def double_attack, do: false

      @doc false
      def practice_cost(), do: %{qi: 50, neili: 30}

      # 绝招预备门槛：默认允许所有技能预备，无需覆盖。
      # 需要等级/属性/门派等门控的技能（对应 LPC prepare_skill 的 notify_fail）才覆盖。
      @doc false
      def prepare_skill(_skill_id, _character), do: :ok

      @doc false
      def perform_list(), do: %{}

      @doc false
      def exert_list(), do: %{}

      @doc false
      def valid_damage(_attacker, _victim, damage, _action, _rng), do: {damage, nil}

      @doc false
      def hit_ob(_attacker, _victim, _damage_bonus, _factor, _rng), do: {0, nil}

      @doc false
      def practice_check(_vitals), do: :ok

      @doc false
      def difficult_level(_stats), do: 100

      @doc false
      def query_effect_parry(_stats), do: 0

      @doc false
      def query_effect_dodge(_stats), do: 0

      @doc false
      def query_neili_improve(_stats, _character), do: 0

      # 技能专属闪避文案默认缺席：引擎回落通用文案。
      @doc false
      def query_dodge_msg(_limb), do: nil

      # 技能专属招架文案默认缺席：引擎回落通用文案。
      @doc false
      def query_parry_msg(_armed?), do: nil

      @doc false
      def skill_improved(stats), do: stats

      @doc false
      def skill_improved(stats, _context), do: {skill_improved(stats), []}

      @doc false
      def perform_action_file(name), do: Map.get(perform_list(), name)

      defoverridable main_skill: 0,
                     valid_learn: 1,
                     valid_learn: 2,
                     valid_research: 2,
                     valid_enable: 2,
                     valid_force: 1,
                     double_attack: 0,
                     query_action: 3,
                     practice_cost: 0,
                     perform_list: 0,
                     exert_list: 0,
                     valid_damage: 5,
                     hit_ob: 5,
                     practice_check: 1,
                     difficult_level: 1,
                     query_effect_parry: 1,
                     query_effect_dodge: 1,
                     query_neili_improve: 2,
                     query_dodge_msg: 1,
                     query_parry_msg: 1,
                     skill_improved: 1,
                     skill_improved: 2,
                     perform_action_file: 1,
                     prepare_skill: 2
    end
  end

  @doc """
  武器感知选招：LPC `query_action(me, weapon)` 的 `weapon ? actionw[...] : actionf[...]`

  全库只有 6 个「绝学内功」这么写（`actionf` 是空手表、`actionw` 是持械表），
  其余技能的 `query_action` 只有一张表，用 `pick_action/3` 即可。

  `attacker` 是 `Kantele.Combat.Fighter` 快照；`weapon_name` 非空即视为持械
  （对应 LPC `objectp(weapon)`）。`weapon_actions` 为空时也回落到空手表 ——
  避免某个技能只迁了一半表时出招为空。
  """
  @spec pick_action_for([map()], [map()], non_neg_integer(), term(), rng()) :: map()
  def pick_action_for(actions, weapon_actions, level, attacker, rng \\ &:rand.uniform/1) do
    if weapon?(attacker) and weapon_actions != [] do
      pick_action(weapon_actions, level, rng)
    else
      pick_action(actions, level, rng)
    end
  end

  @doc "攻击者是否持械（对应 LPC `objectp(weapon)`）"
  def weapon?(%{weapon_name: name}), do: is_binary(name) and name != ""
  def weapon?(_), do: false

  @doc """
  攻击者所持武器的原始 `skill_type`（对应 LPC `weapon->query("skill_type")`）

  少数技能的 `query_action` 不只看「有没有武器」，而是**按武器类型分表**
  （`never-defeated`：`whip` 走 `action_whip`，其余走 `action_default`）。
  空手时为 `nil`（LPC 里 `weapon` 为 0，switch 走 `"default"` 分支）。
  """
  @spec weapon_skill_type(term()) :: String.t() | nil
  def weapon_skill_type(%{weapon_skill_type: type}) when is_binary(type), do: type
  def weapon_skill_type(_), do: nil

  @doc """
  角色当前是否持械（对应 LPC `me->query_temp("weapon")`）

  与 `weapon?/1` 的区别：`weapon?/1` 读**战斗快照**（`Fighter.weapon_name`），
  本函数读**角色本身**的装备槽（`character.meta.combat.equipped[:weapon]`），
  用于 `valid_learn/2` 这类拿不到 Fighter 的场景（源里大量
  `if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))` 的空手门）。

  `character` 既可以是完整 Character，也可以是 teach 事件切片
  （`skills_event.ex` 只带 `meta.combat.equipped` 一个键）。缺该键 → 视为空手。
  """
  @spec wielding?(term()) :: boolean()
  def wielding?(%{meta: %{combat: %{equipped: equipped}}}) when is_map(equipped),
    do: Map.has_key?(equipped, :weapon) or Map.has_key?(equipped, "weapon")

  def wielding?(_character), do: false

  @doc "副手是否持械（对应 LPC `me->query_temp(\"secondary_weapon\")`）"
  @spec secondary_wielding?(term()) :: boolean()
  def secondary_wielding?(%{meta: %{combat: %{equipped: equipped}}}) when is_map(equipped),
    do: Map.has_key?(equipped, :secondary_weapon) or Map.has_key?(equipped, "secondary_weapon")

  def secondary_wielding?(_character), do: false

  @doc """
  角色当前手持武器的原始 `skill_type`（对应 LPC `weapon->query("skill_type")`）

  空手返回 `nil`（LPC 里 weapon 为 0，源内比较即恒不等）。
  用于 `valid_learn` 里「必须持某类兵器才能学」的门，例如
  `if (!(ob = me->query_temp("weapon")) || ob->query("skill_type") != "sword")`。
  """
  @spec wielded_skill_type(term()) :: String.t() | nil
  def wielded_skill_type(%{meta: %{combat: %{equipped: equipped}}}) when is_map(equipped) do
    case Map.get(equipped, :weapon) || Map.get(equipped, "weapon") do
      %{skill_type: type} when is_binary(type) -> type
      %{"skill_type" => type} when is_binary(type) -> type
      _ -> nil
    end
  end

  def wielded_skill_type(_character), do: nil

  @doc """
  角色是否已转世（对应 LPC `me->query("reborn")`）

  本引擎把转世建模成 `stats.reborn` 的**属性加成表**（`%{str: n, int: n, ...}`），
  没有独立布尔标记，也没有 `reborn/count`（`leiting_fu/sanda.ex` 亦记作未建模）。
  这里以「有任一非零加成」判定已转世；未转世者全 0（`Stats.new/0` 默认值）→ false。

  只有少数 `valid_enable` 读 `this_player()` 的技能（九阳/九阴/太玄）需要它。
  """
  @spec reborn?(term()) :: boolean()
  def reborn?(%{meta: %{stats: %{reborn: reborn}}}), do: reborn_flag?(reborn)
  def reborn?(_), do: false

  defp reborn_flag?(reborn) when is_map(reborn),
    do: Enum.any?(Map.values(reborn), &(&1 not in [nil, 0]))

  defp reborn_flag?(reborn) when is_integer(reborn), do: reborn > 0
  defp reborn_flag?(_), do: false

  @doc """
  读 `meta.marks` 里的任务标记（对应 LPC `me->query("can_learn/xxx/enable_weapon")`）

  LPC 的 `can_learn/...` / `can_learned/...` 权限位在本引擎统一落在 `meta.marks`
  （与 `mark/guofu_job`、`mark/还了` 同一仓库），值非 `nil/0/false` 即视为已获得。
  """
  @spec mark?(term(), String.t()) :: boolean()
  def mark?(%{marks: marks}, key) when is_map(marks),
    do: Map.get(marks, key) not in [nil, 0, false]

  def mark?(%{meta: %{marks: marks}}, key) when is_map(marks),
    do: Map.get(marks, key) not in [nil, 0, false]

  def mark?(_character, _key), do: false

  @doc """
  从招式表中按等级选出可用招式并加权抽取一式

  对照 LPC：

      for (i = sizeof(action); i > 0; i--)
          if (level > action[i-1]["lvl"])
              return action[NewRandom(i, 20, level/5)];
  """
  @spec pick_action([map()], non_neg_integer(), rng()) :: map()
  def pick_action(actions, level, rng \\ &:rand.uniform/1) do
    count =
      Enum.count(actions, fn action ->
        level > Map.get(action, "lvl", 0)
      end)

    case count do
      0 -> List.first(actions) || %{}
      count -> Enum.at(actions, new_random(count, rng))
    end
  end

  @doc """
  取攻击方某技能等级（对应 LPC `me->query_skill(name, 1)`）

  `attacker` 是 `Kantele.Combat.Fighter` 快照（`skills` 为「技能 id → 等级」）。
  非 Fighter / 无该技能时返回 0 —— 与 LPC `query_skill` 未学时返回 0 一致。
  """
  @spec skill_of(term(), String.t()) :: non_neg_integer()
  def skill_of(%{skills: skills}, name) when is_map(skills) do
    case Map.get(skills, name, 0) do
      n when is_integer(n) and n > 0 -> n
      _ -> 0
    end
  end

  # 角色形状（`valid_enable/2` 收到的是角色而非 Fighter）
  def skill_of(%{meta: %{stats: stats}}, name), do: Kantele.Character.Stats.skill(stats, name)
  def skill_of(_attacker, _name), do: 0

  @doc """
  LPC `query_skill(name)` 的**原始**等级（不含 `enable` 映射叠加）

  `skill_of/2` 读的是 `Fighter.skills` —— 那是「有效等级」，usage 键
  （sword / dodge / parry / force …）已叠加映射的特技等级，适合攻防当量计算。
  但少数 `hit_ob` 门读的是基本技能原始等级（yuenv-jian 的
  `query_skill("sword")`、`victim->query_skill("dodge")`），必须用本函数。
  快照缺 `:raw_skills`（旧测试夹具）时回落 `skill_of/2`。
  """
  def raw_skill_of(%{raw_skills: raw}, name) when is_map(raw) and map_size(raw) > 0 do
    case Map.get(raw, name, 0) do
      n when is_integer(n) and n > 0 -> n
      _ -> 0
    end
  end

  def raw_skill_of(attacker, name), do: skill_of(attacker, name)

  @doc """
  LPC `query_skill_name(int level)` 的共用实现：招式表按 `lvl` 倒序，
  取当前等级能达到的最后一式 `skill_name`。表中无 `skill_name` 时返回 nil。
  """
  @spec skill_name_from([map()], non_neg_integer()) :: String.t() | nil
  def skill_name_from(actions, level) when is_list(actions) do
    actions
    |> Enum.reverse()
    |> Enum.find(fn action -> level >= Map.get(action, "lvl", 0) end)
    |> case do
      nil -> nil
      action -> Map.get(action, "skill_name")
    end
  end

  @doc """
  LPC `query_skill_name` 的随机表变体（如 `tanzhi-shentong.c:102`）：
  `action_finger[random(sizeof(action_finger))]["skill_name"]`。
  """
  @spec skill_name_random([map()]) :: String.t() | nil
  def skill_name_random(actions) when is_list(actions) and actions != [] do
    Map.get(Enum.at(actions, lpc_random(&:rand.uniform/1, length(actions))), "skill_name")
  end

  def skill_name_random(_actions), do: nil

  @doc """
  LPC `random(n)`：返回 `0..n-1`（`n <= 0` 时为 0）

  `rng` 遵循本模块约定 —— 返回 `1..n`（`&:rand.uniform/1`），故内部减一。
  """
  @spec lpc_random(rng(), integer()) :: non_neg_integer()
  def lpc_random(_rng, n) when n < 1, do: 0
  def lpc_random(rng, n), do: rng.(n) - 1

  @doc """
  表尾追加一条**运行时生成**的高阶招式后选招（LPC「极意」式）

  少数技能（华山剑法 / 太极拳 / 抽髓掌）的 `action` 表最后一式，其
  `force/attack/dodge/parry/damage` 不是字面量，而是
  `this_player()->query_skill(...) / k + random(...)`。LPC 把这串表达式写在
  **全局 `mapping *action` 初始化器**里 —— 那是 LPC 反模式（对象首次加载时求值一次，
  取的是当时的 `this_player()`）。本引擎按**出招时**计算（与作者意图一致）。

  仅当 `level > 该式 lvl` 时才生成，避免不可选中时白耗 `rng`。

  - `ultimate`：静态部分（`"action"`/`"lvl"`/`"skill_name"`/`"damage_type"`）
  - `values_fun`：`(attacker, rng) -> %{"force" => n, ...}`
  """
  @spec pick_action_with_ultimate(
          [map()],
          non_neg_integer(),
          term(),
          map(),
          (term(), rng() -> map()),
          rng()
        ) :: map()
  def pick_action_with_ultimate(actions, level, attacker, ultimate, values_fun, rng) do
    if level > Map.get(ultimate, "lvl", 0) do
      entry = Map.merge(ultimate, values_fun.(attacker, rng))
      pick_action(actions ++ [entry], level, rng)
    else
      pick_action(actions, level, rng)
    end
  end

  @doc """
  LPC NewRandom 加权随机：越靠后的招式权重越大

  精确移植 `inherit/skill/skill.c#NewRandom/3`（base/d 参数未参与计算，省略）
  """
  @spec new_random(non_neg_integer(), rng()) :: non_neg_integer()
  def new_random(n, rng \\ &:rand.uniform/1) when n >= 0 do
    k = min(6, n)

    case k do
      0 ->
        n

      _ ->
        sum = div(k * (k - 1), 2)
        walk(n, k, lpc_random(rng, sum), 0)
    end
  end

  defp walk(n, k, remaining, i) when i < k do
    if remaining - i <= 0 do
      max(n - k + i, 0)
    else
      walk(n, k, remaining - i, i + 1)
    end
  end

  defp walk(n, _k, _remaining, _i), do: n
end
