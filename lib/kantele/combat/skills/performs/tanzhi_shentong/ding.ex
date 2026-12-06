defmodule Kantele.Combat.Skills.Performs.TanzhiShentong.Ding do
  @moduledoc """
  perform「定昆仑」（source tanzhi-shentong/ding.c，inherit F_SSERVER）

  门序按 LPC：已学此招 → 目标在战斗中 → 空手 → 目标未处于 no_perform 状态 →
  弹指神通>=120 → 经络学>=120 → 激发 `finger` 为弹指神通 → 准备 `finger` 为弹指神通 →
  最大内力>=1500 → 真气>=300 → 目标存活。

  `ap = finger`，`dp = 目标 parry`；
  `ap/2 + random(ap) > dp` 时：目标受 qi 伤害 `ap/4 + random(ap/2)`、被点中穴道
  （`combat.temp.no_perform = true`）、攻击方扣 200 真气、忙乱 2；
  否则攻击方扣 150 真气、忙乱 1。

  核对说明：
  - `no_perform` 存为目标侧 `combat.temp.no_perform`（与 kuihua-mogong/bian 一致）；
    `call_out("ding_end", 1 + random(5), …)` 折算为 `Combat.Buff(@ding_key)` +
    `combat/buff-expire` 定时恢复：到期清标记并沿 `message` 通道拼接
    `message_combatd` 与 `tell_object` 两条恢复文案（同 pixie_jian/po）；
  - 「目标已无法控制真气」门槛（`target->query_temp("no_perform")`）以
    `Combat.buff_active?(target_combat, @ding_key)` 代理 LPC 的共享 temp 标记；
  - 命中/落空的内力消耗与忙乱经 `combat/perform-feedback` 回执，不在 `apply_effect`
    里无条件扣除；
  - `living(target)` 由目标侧死亡检查兜底；
  - LPC `random(n)`=0..n-1 已用 `Engine.rand/2` 对齐。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kantele.Combat.Broadcast
  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kalevala.Event
  alias Kantele.Combat.Engine
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Messages
  alias Kantele.Combat.Performs

  @perform_id "tanzhi-shentong/ding"
  @move_name "「定昆仑」"
  @ding_key "tanzhi-shentong/ding"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "tanzhi-shentong")
    ap = Stats.skill(stats, "finger")

    with :ok <- check_perform_known(character),
         {:ok, target} <- target(combat),
         :ok <- check_weapon(character),
         :ok <- check_target_no_perform(target),
         :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_prepared(character),
         :ok <- check_resources(character),
         :ok <- check_target_alive(target) do
      send(target.pid, %Event{
        from_pid: self(),
        topic: "combat/perform-incoming",
        data: %{
          attacker: ref(character),
          perform_id: @perform_id,
          level: lvl,
          skill: lvl,
          ap: ap,
          rng: rng
        }
      })

      apply_effect(conn, character, target)
    else
      {:error, message} ->
        conn
        |> render(CommandView, "text", %{text: message})
        |> assign(:prompt, false)
    end
  end

  defp check_perform_known(character) do
    if Stats.perform_known?(character.meta.stats, @perform_id) do
      :ok
    else
      {:error, "你所使用的外功中没有这种功能。\n"}
    end
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "#{@move_name}只能对战斗中的对手使用。\n"}
    end
  end

  # LPC: if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) != nil ->
        {:error, "#{@move_name}只能空手施展。\n"}

      true ->
        :ok
    end
  end

  # LPC: if (target->query_temp("no_perform"))
  # 目标的 no_perform 状态取引用快照 meta 的 combat（缺 meta 时按未受影响处理）；
  # 本招用 Combat.Buff(@ding_key) 代理 LPC 的共享 temp 标记（同 pixie_jian/po）。
  defp check_target_no_perform(target) do
    if no_perform?(target) do
      {:error, "对方现在已经无法控制真气，放胆攻击吧。\n"}
    else
      :ok
    end
  end

  defp no_perform?(target) do
    case target do
      %{meta: %{combat: combat}} -> Combat.buff_active?(combat, @ding_key)
      _ -> false
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "tanzhi-shentong") < 120 ->
        {:error, "你的弹指神通不够娴熟，难以施展「定昆仑」。\n"}

      Stats.skill(stats, "jingluo-xue") < 120 ->
        {:error, "你对经络学的了解不够，难以施展「定昆仑」。\n"}

      true ->
        :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "finger") != "tanzhi-shentong" ->
        {:error, "你没有激发弹指神通，难以施展「定昆仑」。\n"}

      true ->
        :ok
    end
  end

  defp check_prepared(character) do
    stats = character.meta.stats
    prepared = Stats.prepared_perform(stats, "finger")

    cond do
      prepared == nil or
          hd(String.split(prepared, "/")) != "tanzhi-shentong" ->
        {:error, "你没有准备弹指神通，难以施展「定昆仑」。\n"}

      true ->
        :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.max_neili < 1500 ->
        {:error, "你的内力修为不足，难以施展「定昆仑」。\n"}

      vitals.neili < 300 ->
        {:error, "你现在的真气不够，难以施展「定昆仑」。\n"}

      true ->
        :ok
    end
  end

  defp check_target_alive(target) do
    if not dead?(target) do
      :ok
    else
      {:error, "对方都已经这样了，用不着这么费力吧？\n"}
    end
  end

  defp dead?(%{meta: %{combat: %{dead: dead}}}), do: dead == true
  defp dead?(_), do: false

  defp apply_effect(conn, character, target) do
    # LPC: msg = HIC "$N" HIC "合指轻弹，顿时只听“飕”的一声，一缕若有若无的"
    #            "罡气已朝$n" HIC "电射而去。\n" NOR;
    # 真气消耗与忙乱在命中/落空分支经 feedback 回执，此处只广播起手文案。
    Broadcast.publish(
      conn,
      "合指轻弹，顿时只听“飕”的一声，一缕若有若无的罡气已朝$n电射而去。\n",
      n1: character.name,
      n2: target.name
    )
    |> assign(:prompt, false)
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    if character.meta.combat.dead do
      Broadcast.publish(conn, "对方都已经这样了，用不着这么费力吧？", n1: attacker.name, n2: character.name)
    else
      do_resolve_incoming(conn, character, attacker, data)
    end
  end

  defp do_resolve_incoming(conn, character, attacker, data) do
    stats = character.meta.stats
    ap = max(Map.get(data, :ap, 0), 1)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    # LPC: dp = target->query_skill("parry");
    dp = Stats.skill(stats, "parry")
    bindings = [n1: attacker.name, n2: character.name]

    # LPC: if (ap / 2 + random(ap) > dp)
    if div(ap, 2) + Engine.rand(rng, ap) > dp do
      # LPC: damage = ap / 4 + random(ap / 2);
      #      do_damage(me, target, REMOTE_ATTACK, damage, 0, (: final, me, target, 0 :));
      #      target->set_temp("no_perform", 1);
      #      me->start_busy(2); me->add("neili", -200);
      damage = div(ap, 4) + Engine.rand(rng, div(ap, 2))

      vitals = Vitals.damage(character.meta.vitals, :qi, damage)

      # LPC: final(): target->set_temp("no_perform", 1);
      #              call_out("ding_end", 1 + random(5), me, target);
      ding_duration = 1 + Engine.rand(rng, 5)

      combat =
        character.meta.combat
        |> Combat.add_buff(%Combat.Buff{key: @ding_key, applies: %{}, duration: ding_duration})

      character = %{character | meta: %{character.meta | vitals: vitals, combat: combat}}

      Performs.feedback(attacker, 200, 2)

      # LPC ding_end(): message_combatd(HIC "$N" HIC "深深吸入一口"
      #                                "气，脸色由白转红，看起来好"
      #                                "多了。\n" NOR, target);
      #                 tell_object(target, HIY "你感到被扰乱的真气"
      #                                     "慢慢平静了下来。\n" NOR);
      #                 target->delete_temp("no_perform");
      Process.send_after(
        self(),
        %Event{
          from_pid: self(),
          topic: "combat/buff-expire",
          data: %{
            key: @ding_key,
            applies: %{},
            message:
              [
                Messages.interpolate("$N深深吸入一口气，脸色由白转红，看起来好多了。\n",
                  n1: character.name
                ),
                "你感到被扰乱的真气慢慢平静了下来。\n"
              ]
              |> Enum.join("")
          }
        },
        ding_duration * 1000
      )

      conn
      |> Broadcast.publish(
        "$n只觉眼前寒芒一闪而过，随即全身一阵刺痛，几股血柱自身上射出。\n$p陡然间一提真气，竟发现周身力道竟似涣散一般，全然无法控制。\n",
        bindings
      )
      |> put_character(character)
    else
      # LPC: me->start_busy(1); me->add("neili", -150);
      Performs.feedback(attacker, 150, 1)

      Broadcast.publish(
        conn,
        "可是$p看破了$P的企图，轻轻一跃，跳了开去。\n",
        bindings
      )
    end
  end

  # 原始抽取事实（保留供核对）：
  #   %{"add_costs": [{"neili", "-150"}, {"neili", "-200"}], "assign_refs": [{"ap", "finger"}, {"dp", "parry"}], "busy_lines": ["//if (target->is_busy())", "target->start_busy(ap / 30 + 2);", "me->start_busy(2);", "me->start_busy(1);"], "level_gates": [{"jingluo-xue", "120"}, {"tanzhi-shentong", "120"}], "map_gates": [{"finger", "tanzhi-shentong"}], "prepared_gates": [{"finger", "tanzhi-shentong"}], "remote_damage": true, "resource_gates": [{"max_neili", "1500"}, {"neili", "300"}], "temp_set": ["no_perform"]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define DING "「" HIC "定昆仑" NOR "」"
  # 
  # string final(object me, object target);
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         string msg;
  #         int ap, dp;
  #         int damage;
  # 
  #         if (userp(me) && ! me->query("can_perform/tanzhi-shentong/ding"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(DING "只能对战斗中的对手使用。\n");
  # 
  #         if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  #                 return notify_fail(DING "只能空手施展。\n");
  # 
  #         //if (target->is_busy())
  #         //        return notify_fail(target->name() + "目前正自顾不暇，放胆攻击吧。\n");
  #         if (target->query_temp("no_perform"))
  #                 return notify_fail("对方现在已经无法控制真气，放胆攻击吧。\n");
  # 
  #         if ((int)me->query_skill("tanzhi-shentong", 1) < 120)
  #                 return notify_fail("你的弹指神通不够娴熟，难以施展" DING "。\n");
  # 
  #         if ((int)me->query_skill("jingluo-xue", 1) < 120)
  #                 return notify_fail("你对经络学的了解不够，难以施展" DING "。\n");
  # 
  #         if (me->query_skill_mapped("finger") != "tanzhi-shentong")
  #                 return notify_fail("你没有激发弹指神通，难以施展" DING "。\n");
  # 
  #         if (me->query_skill_prepared("finger") != "tanzhi-shentong")
  #                 return notify_fail("你没有准备弹指神通，难以施展" DING "。\n");
  # 
  #         if (me->query("max_neili") < 1500)
  #                 return notify_fail("你的内力修为不足，难以施展" DING "。\n");
  # 
  #         if (me->query("neili") < 300)
  #                 return notify_fail("你现在的真气不够，难以施展" DING "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIC "$N" HIC "合指轻弹，顿时只听“飕”的一声，一缕若有若无的"
  #               "罡气已朝$n" HIC "电射而去。\n" NOR;
  # 
  #         ap = me->query_skill("finger");
  #         dp = target->query_skill("parry");
  # 
  #         if (ap / 2 + random(ap) > dp)
  #         {
  # /*                msg +=  HIR "$n" HIR "只觉胁下一麻，已被$P"
  #                         HIR "指气射中，全身酸软无力，呆立当场。\n" NOR;
  #                 target->start_busy(ap / 30 + 2);
  # */
  #                 damage = ap / 4 + random(ap / 2);
  #                 msg += COMBAT_D->do_damage(me, target, REMOTE_ATTACK, damage, 0, (: final, me, target, 0 :));
  #                 me->start_busy(2);
  #                 me->add("neili", -200);
  # 
  #         } else
  #         {
  #                 msg += CYN "可是$p" CYN "看破了$P" CYN
  #                        "的企图，轻轻一跃，跳了开去。\n" NOR;
  #                 me->start_busy(1);
  #                 me->add("neili", -150);
  #         }
  #         message_combatd(msg, me, target);
  #         return 1;
  # }
  # 
  # string final(object me, object target)
  # {
  #         target->set_temp("no_perform", 1);
  #         call_out("ding_end", 1 + random(5), me, target);
  #         return HIR "$n" HIR "只觉眼前寒芒一闪而过，随即全身一阵"
  #                "刺痛，几股血柱自身上射出。\n$p陡然间一提真气，"
  #                "竟发现周身力道竟似涣散一般，全然无法控制。\n" NOR;
  # }
  # 
  # void ding_end(object me, object target)
  # {
  #         if (target && target->query_temp("no_perform"))
  #         {
  #                 if (living(target))
  #                 {
  #                         message_combatd(HIC "$N" HIC "深深吸入一口"
  #                                         "气，脸色由白转红，看起来好"
  #                                         "多了。\n" NOR, target);
  #                         tell_object(target, HIY "你感到被扰乱的真气"
  #                                             "慢慢平静了下来。\n" NOR);
  #                 }
  #                 target->delete_temp("no_perform");
  #     }
  #     return;
  # }
end
