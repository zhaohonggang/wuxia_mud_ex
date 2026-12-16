defmodule Kantele.Character.Closed do
  @moduledoc """
  闭关修行的纯逻辑层（对应 LPC cmds/skill/closed.c 的 `main/2` 守卫链、
  `closing/1` 每拍转化与 `halt_closing/1` 潜能回补）。

  与 `Kantele.Character.Scheme` / `Kantele.Character.ClosedStepEvent`
  的关系同 `Scheme`/`SchemeStepEvent`：本模块只负责门槛判定与每拍转化
  （数据变换 + 私有文案），不含调度与房间广播；调度/广播由
  `Kantele.Character.ClosedStepEvent` 负责（起链/收尾/halt 的
  `message_vision` 与 rumor 频道在事件层发出，rumor 由命令层发出）。

  ## 守卫链（闭关起链，照抄 closed.c:22-54 顺序）

      pigging 拱猪房 → ultrap 大宗师 → wizardp 巫师 → 非 no_fight →
      非 sleep_room → busy → 可用潜能 <10000 → qi% <90 → jing% <90 →
      max_neili <4000 → neili% <90

  `gate/1` 只做与房间无关的八条（ultrap → wizardp → busy → 潜能 →
  qi → jing → max_neili → neili，顺序不变）；房间三条由调用方按 LPC
  顺序先行拦截，理由见 `Kantele.Character.ClosedCommand` 文档。

  ## 每拍转化（对应 LPC closed.c closing/1 的产出段）

  - 潜能消耗 `50 + random(100)`（PERIOD_POT/2 + random(PERIOD_POT)），
    封顶于总潜能（加到 learned_points）。
  - `random(10) == 0` → 私有「闭关修炼中...\n」。
  - `random(100) < 4` 且 `can_improve_neili` → 私有 HIR 领悟文案 +
    `improve_neili(1)`（抬 max_neili 上限，封顶 delta）；精力同理
    （HIM）。文案触发条件按 LPC 原文：4% 骰中且 can_improve 为真即发，
    即使 delta 已耗尽（`improve_*` 返回 0、无实际增长）也照发。
  - 经验：`exp_inc = (50+random(100)) * (100+martial-cognize) / 500 *
    (100+int) / 100`，两步整除加到 combat_exp。
  - 武学修养：`improve_skill("martial-cognize", 1000+random(500))`。
  - 随机一项可感悟武学（`filter_skill` 口径）→ 私有 HIY 感悟文案
    （技能中文名走 `to_chinese` 本地化表）+
    `improve_skill(ks[r], 5000+random(1000))`。

  LPC `improve_skill(s, N)` 的 N 是经验点、单次最多 +1 级（项目既定
  口径，与 §61 respirate / EVENT_D 一致），故本模块的技能感悟与修养
  提升均只 +1 级并过 `LearnGate.improve_skill/2` 经验门；每拍仍消耗
  潜能并增长经验（与 LPC 一致——经验门未过时不升级、不留存）。

  ## 与 LPC 的已知模型差异（如实标注，不假装等价）

  - `can_improve_neili/jingli`：LPC 为 `improve/neili|jingli < con`
    （user.c:599-607，`MAX_NEILI_IMPROVE` 即 con）。EX 无 `improve/*`
    字段，按 0 处理 → 恒真（直至上限 delta 耗尽由 `improve_*` 本身
    拒绝）。与 §61 JingliLimit 的 improve% 按 0 同口径。
  - `filter_skill` 的 `type() == "martial"`：基类默认 `"martial"`，仅
    knowledge/technic 子类覆写；EX 无统一 type 字段，复用
    `ResearchCommand` 抄录表的反选（见 `@non_martial_kinds`）。
  - 节拍为墙钟门（`PERIOD=864` 秒，以 temp `"last_closing"` 记时间戳）；
    驱动仍由 `ClosedStepEvent` 自投递（EX 无 callback busy 引擎），
    未满 PERIOD 的拍直接续拍、不产出（对应 LPC `closing` 时间门与
    时钟回拨重置）。

  ## 离线续跑（CLOSE_D）—— 未实装（§62 二期登记项）

  LPC `adm/daemons/closed.c`（CLOSE_D）以 `F_SAVE` 存档
  `closed_users`（id → startroom），离线玩家由 LOGIN_D 重建角色、
  移回 startroom 后续跑闭关（真离线修行）。EX 现状为会话态 +
  每拍落盘：断线/退出即停（下次登录无恢复钩子）。该项涉及登录层
  与 `startroom` 落点字段改造，登记二期，见 IMPLEMENTATION_GAP §62。
  """

  alias Kantele.Admin.Access
  alias Kantele.Character.Combat
  alias Kantele.Character.JingliLimit
  alias Kantele.Character.LearnGate
  alias Kantele.Character.NeiliLimit
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Reborn
  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills

  @min_potential 10_000

  # LPC closing/1 的一轮周期（秒）与单轮潜能消耗量
  # （learned += PERIOD_POT/2 + random(PERIOD_POT)）
  @period 864
  @period_pot 100

  # ANSI 色标（LPC ansi.h：HIR/HIM/HIY/NOR 的实际转义序列；
  # 与 Communication.Message 的 @ansi 表同源，以 LPC 定义为准）
  @hir "\e[1;31m"
  @him "\e[1;35m"
  @hiy "\e[1;33m"
  @nor "\e[0m"

  # LPC closed.c filter_skill 的 type()=="martial" 反选表：type() 为
  # knowledge/technic 的技能 id（基类默认 "martial"）。与
  # ResearchCommand 的 @knowledge_or_technic_skills 同源抄录自
  # kungfu/skill/*.c 的 string type() 覆写；新增技能 type 覆写时两处同步。
  @non_martial_kinds ~w(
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

  @doc """
  与房间无关的门槛判定（LPC 顺序：ultrap → wizardp → busy → 潜能 →
  qi → jing → max_neili → neili）：返回 `{:ok, character}` 或
  `{:error, msg}`。

  房间三条（pigging → no_fight → sleep_room）须由调用方先行拦截
  （见 `Kantele.Character.ClosedCommand`），再调本函数。
  """
  def gate(character) do
    case gate_identity(character) do
      {:error, _message} = error -> error
      {:ok, character} -> gate_body(character)
    end
  end

  # 身份门槛（LPC 顺序：ultrap → wizardp）。独占一个函数以控制
  # gate/1 的圈复杂度；判定顺序与文案不变。
  defp gate_identity(character) do
    cond do
      not Reborn.ultrap?(character) ->
        {:error, "你还没有到大宗师的境界，还是好好学习锻炼吧。\n"}

      Access.wizardp(character) ->
        {:error, "巫师闭什么关？\n"}

      true ->
        {:ok, character}
    end
  end

  # 状态门槛（LPC 顺序：busy → 潜能 → qi → jing → max_neili → neili）。
  defp gate_body(character) do
    meta = character.meta
    vitals = meta.vitals
    stats = meta.stats

    cond do
      Combat.busy?(meta.combat) ->
        {:error, "你现在正忙着呢。\n"}

      Stats.available_potential(stats) < @min_potential ->
        {:error, "你的潜能不够，没法闭关修行。\n"}

      qi_ratio(vitals) < 90 ->
        {:error, "你现在的气太少了，无法静心闭关。\n"}

      jing_ratio(vitals) < 90 ->
        {:error, "你现在的精太少了，无法静心闭关。\n"}

      (vitals.max_neili || 0) < 4000 ->
        {:error, "你觉得内力颇有不足，看来目前还难以进行长时间的闭关修炼。\n"}

      neili_ratio(vitals) < 90 ->
        {:error, "你现在的内力太少了，无法静心闭关。\n"}

      true ->
        {:ok, character}
    end
  end

  @doc """
  每拍转化（对应 LPC closed.c closing/1 全函数）。

  `now` 为当前 Unix 秒（注入便于测试）；`rng` 为注入的随机函数
  （默认 LPC 风格 `0..n-1`）。返回：

  - `{:done, character, []}`：潜能耗尽（pot <= learned_points）；
    调用方据此走收尾（私有耗尽文案 + 房间广播 + rumor 由事件层发）。
  - `{:wait, character, []}`：未满 PERIOD（864 秒）或时钟回拨
    （回拨时已重置时间戳）；角色无转化，调用方直接续拍、不渲染。
  - `{:ok, character, messages}`：完成一轮转化，messages 为本轮
    私有文案列表（顺序与 LPC tell_object 顺序一致）；技能升级回调
    文案已侧载 stats 并由调用方取走（顺序在其它文案之后）。

  回拨分支与未满分支返回同一形态（`{:wait, _, []}`），调用方统一
  续拍处理；回拨时角色的 `"last_closing"` 已重置为 `now`，须落盘
  回写（调用方每拍恒落盘）。
  """
  def tick(character, now \\ System.system_time(:second), rng \\ &lpc_random/1)

  def tick(character, now, rng) when is_integer(now) do
    stats = character.meta.stats
    pot = stats.potential || 0

    # LPC closing/1 前段：pot <= learned_points 即潜能耗尽收尾
    if pot <= (stats.learned_points || 0) do
      {:done, character, []}
    else
      period_tick(character, stats, pot, now, rng)
    end
  end

  # 墙钟周期门（LPC closing/1 的时间门段）：回拨重置时间戳、
  # 未满 PERIOD 直接返回，均不产出；满期才走 round/5。
  defp period_tick(character, stats, pot, now, rng) do
    last = PlayerMeta.get_temp(character.meta, "last_closing") || 0

    cond do
      # LPC：tn - t < 0（时钟回拨）→ 重置时间戳，本拍不产出
      now - last < 0 ->
        {:wait, reset_last_closing(character, now), []}

      # LPC：tn - t < PERIOD → 直接返回（不产出）
      now - last < @period ->
        {:wait, character, []}

      true ->
        round(character, stats, pot, now, rng)
    end
  end

  # 一轮转化（LPC closing/1 的 PERIOD 产出段，顺序照抄）
  defp round(character, stats, pot, now, rng) do
    # learned_points += PERIOD_POT/2 + random(PERIOD_POT)，封顶于 pot
    cost = div(@period_pot, 2) + rng.(@period_pot)

    stats =
      stats
      |> Stats.spend_potential(cost)
      |> cap_learned(pot)

    character =
      character
      |> put_stats(stats)
      |> reset_last_closing(now)

    messages = if rng.(10) == 0, do: ["闭关修炼中...\n"], else: []

    {character, messages} = maybe_improve_neili(character, rng, messages)
    {character, messages} = maybe_improve_jingli(character, rng, messages)

    stats = character.meta.stats

    # exp_inc = (50 + random(100)) * (100 + martial-cognize) / 500
    #           * (100 + int) / 100（两步整除）
    exp_inc =
      (50 + rng.(100))
      |> Kernel.*(100 + Stats.skill(stats, "martial-cognize"))
      |> div(500)
      |> Kernel.*(100 + Stats.int(stats))
      |> div(100)

    stats = %{stats | combat_exp: (stats.combat_exp || 0) + exp_inc}
    character = put_stats(character, stats)

    # 武学修养感悟：improve_skill("martial-cognize", 1000+random(500))
    # （经验点 → 最多 +1 级，过经验门；回调文案侧载 stats）
    {stats, _improved?} = LearnGate.improve_skill(character.meta.stats, "martial-cognize")
    character = put_stats(character, stats)

    {character, messages} = gain_random_martial(character, rng, messages)

    {:ok, character, messages}
  end

  # LPC：(random(100) < 4) && can_improve_neili() → 领悟文案 + improve_neili(1)
  defp maybe_improve_neili(character, rng, messages) do
    if rng.(100) < 4 and can_improve_neili?(character) do
      vitals = character.meta.vitals
      stats = character.meta.stats

      # LPC improve_neili(1)：delta = query_neili_limit() - max_neili，
      # delta<=0 时返回 0（文案照发、无增长）；否则 n=min(1, delta)。
      delta = NeiliLimit.current(stats, character) - (vitals.max_neili || 0)
      gain = if delta > 0, do: min(1, delta), else: 0

      vitals = %{vitals | max_neili: (vitals.max_neili || 0) + gain}
      character = put_vitals(character, vitals)

      {character, messages ++ [@hir <> "你对内功有所领悟，感到内力进步了！\n" <> @nor]}
    else
      {character, messages}
    end
  end

  # LPC：(random(100) < 4) && can_improve_jingli() → 领悟文案 + improve_jingli(1)
  defp maybe_improve_jingli(character, rng, messages) do
    if rng.(100) < 4 and can_improve_jingli?(character) do
      vitals = character.meta.vitals
      stats = character.meta.stats

      delta = JingliLimit.current(stats, character) - (vitals.max_jingli || 0)
      gain = if delta > 0, do: min(1, delta), else: 0

      vitals = %{vitals | max_jingli: (vitals.max_jingli || 0) + gain}
      character = put_vitals(character, vitals)

      {character, messages ++ [@him <> "你对神通有所领悟，感到精力进步了！\n" <> @nor]}
    else
      {character, messages}
    end
  end

  # LPC can_improve_neili/jingli：improve/* < con。EX 无 improve/* 字段
  # 按 0 处理 → 恒真（与 §61 JingliLimit 的 improve% 按 0 同口径）。
  defp can_improve_neili?(_character), do: true
  defp can_improve_jingli?(_character), do: true

  # LPC closing/1 尾段：ks = filter_array(keys(query_skills()), filter_skill, me)；
  # 非空时随机一项发感悟文案并 improve_skill(ks[r], 5000+random(1000))。
  defp gain_random_martial(character, rng, messages) do
    stats = character.meta.stats

    ks =
      stats.skills
      |> Map.keys()
      |> Enum.filter(&filter_skill(&1, stats))
      |> Enum.sort()

    case ks do
      [] ->
        {character, messages}

      _ ->
        skill_id = Enum.at(ks, rng.(length(ks)))
        {stats, _improved?} = LearnGate.improve_skill(character.meta.stats, skill_id)
        character = put_stats(character, stats)

        text = @hiy <> "你对" <> to_chinese(skill_id) <> "有所感悟。\n" <> @nor
        {character, messages ++ [text]}
    end
  end

  # LPC filter_skill/2（closed.c:78-94）：
  #   query_skill(sk,1) >= 200 && can_improve_skill(sk)
  #   && SKILL_D(sk)->type() == "martial"
  #   && (valid_enable("force") || (!valid_enable("parry") && !valid_enable("dodge")))
  # called as filter_array 回调，参数序为 (sk, me)。
  defp filter_skill(skill_id, stats) when is_binary(skill_id) do
    cond do
      Stats.skill(stats, skill_id) < 200 ->
        false

      not LearnGate.can_improve_skill?(stats, skill_id) ->
        false

      skill_id in @non_martial_kinds ->
        false

      true ->
        case Skills.get(skill_id) do
          nil -> false
          module -> martial_enable?(module)
        end
    end
  end

  defp filter_skill(_skill_id, _stats), do: false

  # LPC：valid_enable("force") 为真直接入选；否则须 parry/dodge 皆不可 enable。
  defp martial_enable?(module) do
    if module.valid_enable("force") do
      true
    else
      not module.valid_enable("parry") and not module.valid_enable("dodge")
    end
  end

  # LPC `to_chinese(ks[r])`（CHINESE_D 查 dict 表）。EX 技能模块无中文名
  # 回调；本地表抄录基本用法 + 常见特技的中文名，未命中回落 skill id
  # （与 ResearchCommand.chinese_skill 的回落惯例一致，该表仅 16 项基本用法）。
  @skill_chinese %{
    "force" => "内功",
    "sword" => "剑法",
    "blade" => "刀法",
    "staff" => "杖法",
    "whip" => "鞭法",
    "club" => "棍法",
    "hammer" => "锤法",
    "spear" => "枪法",
    "dagger" => "匕首",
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
    "lance" => "枪法",
    "fist" => "拳法",
    "martial-cognize" => "武学修养"
  }

  defp to_chinese(skill_id), do: Map.get(@skill_chinese, skill_id, skill_id)

  defp cap_learned(%Stats{learned_points: learned} = stats, pot) when learned > pot,
    do: %{stats | learned_points: pot}

  defp cap_learned(stats, _pot), do: stats

  defp reset_last_closing(character, now) do
    meta = PlayerMeta.put_temp(character.meta, "last_closing", now)
    %{character | meta: meta}
  end

  defp put_stats(character, stats),
    do: %{character | meta: Map.put(character.meta, :stats, stats)}

  defp put_vitals(character, vitals),
    do: %{character | meta: Map.put(character.meta, :vitals, vitals)}

  defp qi_ratio(%{qi: qi, max_qi: max_qi}) when is_integer(max_qi) and max_qi > 0,
    do: div(qi * 100, max_qi)

  defp qi_ratio(_), do: 0

  defp jing_ratio(%{jing: jing, max_jing: max_jing}) when is_integer(max_jing) and max_jing > 0,
    do: div(jing * 100, max_jing)

  defp jing_ratio(_), do: 0

  defp neili_ratio(%{neili: neili, max_neili: max_neili})
       when is_integer(max_neili) and max_neili > 0,
       do: div(neili * 100, max_neili)

  defp neili_ratio(_), do: 0

  # LPC random(n) 返回 0..n-1；n<=0 时为 0
  defp lpc_random(n) when n > 0, do: :rand.uniform(n) - 1
  defp lpc_random(_), do: 0
end
