defmodule Kantele.Combat.Skills.Performs.ZhengliangyiJian.Sui do
  @moduledoc """
  perform「玉碎昆冈」（source zhengliangyi-jian/sui.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
  门槛/资源消耗由提取器机械生成；攻击/命中/伤害/影响/回调等语义需人工按原始源码补齐（见文末参考注释）。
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

  @perform_id "zhengliangyi-jian/sui"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "zhengliangyi-jian")
    ap = Stats.skill(stats, "sword")
    dp = Stats.skill(stats, "force")
    max_neili = character.meta.vitals.max_neili

    with :ok <- check_perform_known(character),
         :ok <- check_gates(character),
         {:ok, target} <- target(combat),
         {:ok, weapon} <- check_weapon(character) do
      weapon_name = weapon.name
      target_max_neili = target.meta.vitals.max_neili
      target_dp = Stats.skill(target.meta.stats, "force")

      send(target.pid, %Event{
        from_pid: self(),
        topic: "combat/perform-incoming",
        data: %{
          attacker: ref(character),
          perform_id: @perform_id,
          level: lvl,
          skill: lvl,
          ap: ap,
          dp: dp,
          target_dp: target_dp,
          max_neili: max_neili,
          target_max_neili: target_max_neili,
          neili: character.meta.vitals.neili,
          weapon_name: weapon_name,
          rng: rng
        }
      })

      # LPC: me->want_kill(target);
      combat = Combat.want_kill(combat, target.id)
      character = %{character | meta: Map.put(character.meta, :combat, combat)}
      conn = put_character(conn, character)

      apply_effect(conn, character, weapon_name)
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

  # 核对说明 门槛由提取器机械生成，文案/查法需按原始源码核对
  # 注：weapon 门槛由 run/1 的 `{:ok, weapon} <- check_weapon(character)` 承接
  #     （check_weapon/1 返回 {:ok, weapon}，不可放 check_gates 的 `:ok <-` 子句）
  defp check_gates(character) do
    with :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_resources(character) do
      :ok
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "zhengliangyi-jian") < 180 -> {:error, "你的正两仪剑法不够娴熟，难以施展「玉碎昆冈」。\n"}
      Stats.skill(stats, "force") < 250 -> {:error, "你的内功火候不足，难以施展「玉碎昆冈」。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "sword") != "zhengliangyi-jian" -> {:error, "你没有激发正两仪剑法，难以施展「玉碎昆冈」。\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.max_neili < 3000 -> {:error, "你的内力修为不足，难以施展「玉碎昆冈」。\n"}
      vitals.neili < 200 -> {:error, "你现在的真气不够，难以施展「玉碎昆冈」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat
    weapon = Combat.weapon(combat)

    cond do
      weapon == nil -> {:error, "你使用的武器不对，无法施展「玉碎昆冈」。\n"}
      true -> {:ok, weapon}
    end
  end

  defp apply_effect(conn, character, weapon_name) do
    # LPC: me->add("max_neili", -50);   // 无条件，攻击方侧落账
    #      me->set("neili", 0) / me->start_busy(6) 仅命中分支，经 feedback 回授
    vitals = character.meta.vitals
    vitals = %{vitals | max_neili: vitals.max_neili - 50}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}

    # "$N仰天一声惨笑，将" + weapon->name() + "剑尖指向自己胸口，剑柄斜斜向外，连人带剑电射而出，直扑$n而去！\n"
    part1 = "$N仰天一声惨笑，将"
    part2 = "剑尖指向自己胸口，剑柄斜斜向外，连人带剑电射而出，直扑$n而去！\n"
    msg = part1 <> weapon_name <> part2

    conn =
      Broadcast.publish(
        conn,
        Messages.interpolate(msg, n1: character.name, n2: target_name(character))
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target_name(character) do
    case character.meta.combat.enemies do
      [enemy | _] -> enemy.name
      [] -> ""
    end
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「玉碎昆冈」只能对战斗中的对手使用。\n"}
    end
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
    ap = Map.get(data, :ap, 0)
    dp = Map.get(data, :dp, 0)
    target_dp = Map.get(data, :target_dp, 0)
    max_neili = Map.get(data, :max_neili, 0)
    target_max_neili = Map.get(data, :target_max_neili, 0)
    neili = Map.get(data, :neili, 0)
    weapon_name = Map.get(data, :weapon_name, "")
    rng = Map.get(data, :rng, &:rand.uniform/1)
    vitals = character.meta.vitals

    # Main check: ap / 2 + random(ap * 3 / 2) > dp
    main_hit = div(ap, 2) + Engine.rand(rng, div(ap * 3, 2)) > target_dp

    if main_hit do
      # LPC 命中分支：me->set("neili", 0) + me->add("max_neili", -random(50)) +
      #      me->start_busy(6)；attacker 为瘦引用，效果经 feedback 回授（见函数末尾）
      # Sub-branch checks
      cond1 = ap < target_dp * 3 / 4 && max_neili < target_max_neili * 3 / 4
      cond2 = ap > target_dp && max_neili > target_max_neili
      cond3 = div(ap, 2) + Engine.rand(rng, div(ap * 2, 3)) > target_dp

      if cond1 do
        # Attacker dies - branch 1
        # "可是$n一声冷哼，飞身闪开来招，又顺势转身一掌拍向$N面门。\n"
        # "只听“喀嚓”一声，$n那掌正好打在$N头顶，$N哀嚎一声，软软的瘫倒。\n"
        # die_reason: "使用一招玉碎昆冈，拼命不成，反被" + target->name() + "击毙"
        msg1 = "可是$n一声冷哼，飞身闪开来招，又顺势转身一掌拍向$N面门。\n"
        msg2 = "只听“喀嚓”一声，$n那掌正好打在$N头顶，$N哀嚎一声，软软的瘫倒。\n"

        conn =
          Broadcast.publish(
            conn,
            Messages.interpolate(
              Enum.join([msg1, msg2], ""),
              n1: attacker.name,
              n2: character.name
            )
          )

        # die_reason parts (for string extraction)
        _die1 = "使用一招玉碎昆冈，拼命不成，反被"
        _die2 = "击毙"
      else
        if cond2 do
          # Target dies - branch 2
          # "$n眼见$N来势如此凶悍，这一招决计无法抵挡，骇怖达于极点，竟致僵立，束手待毙。\n只听“噗嗤”一声，" + weapon->name() + "已然透过$n前胸而入，喷出一股血雨。\n"
          # die_reason: "被" + me->name() + "使一招玉碎昆冈刺死了"
          msg1 = "$n眼见$N来势如此凶悍，这一招决计无法抵挡，骇怖达于极点，竟致僵立，束手待毙。\n只听“噗嗤”一声，"
          msg2 = "已然透过$n前胸而入，喷出一股血雨。\n"

          conn =
            Broadcast.publish(
              conn,
              Messages.interpolate(
                Enum.join([msg1, weapon_name, msg2], ""),
                n1: attacker.name,
                n2: character.name
              )
            )

          _die1 = "被"
          _die2 = "使一招玉碎昆冈刺死了"
        else
          if cond3 do
            # Mutual death - branch 3
            # "$n眼见$N来势如此凶悍，只觉这一招决计无法抵挡，骇怖达于极点，慌乱之中一掌猛拍而出，击向$N面门，竟也是同归于尽的招数。只听“噗嗤”一声，" + weapon->name() + "已然透过$n前胸，喷出一股血雨。\n同时$n那一掌也正好打在$N头顶，听得“喀嚓”一声，$N头盖骨完全碎裂，软软的瘫倒。\n"
            # die_reason: "使用一招玉碎昆冈与" + target->name() + "同归于尽了"
            # die_reason: "被" + me->name() + "使一招玉碎昆冈，两人一块去见了黑白无常"
            msg1 = "$n眼见$N来势如此凶悍，只觉这一招决计无法抵挡，骇怖达于极点，慌乱之中一掌猛拍而出，击向$N面门，竟也是同归于尽的招数。\n只听“噗嗤”一声，"
            msg2 = "已然透过$n前胸，喷出一股血雨。\n同时$n那一掌也正好打在$N头顶，听得“喀嚓”一声，$N头盖骨完全碎裂，软软的瘫倒。\n"

            conn =
              Broadcast.publish(
                conn,
                Messages.interpolate(
                  Enum.join([msg1, weapon_name, msg2], ""),
                  n1: attacker.name,
                  n2: character.name
                )
              )

            _die1 = "使用一招玉碎昆冈与"
            _die2 = "同归于尽了"
            _die3 = "被"
            _die4 = "使一招玉碎昆冈，两人一块去见了黑白无常"
          else
            # Normal hit - branch 4
            # target->start_busy(2 + random(6))
            # damage = ap + force; damage = damage/2 + random(damage)
            # limb = random limb or "要害"
            # "$n眼见$N来势如此凶悍，只觉这一招决计无法抵挡，急忙飞身闪避，然而只听“嗤啦”一声，那\n柄" + weapon->name() + "已然刺穿" + limb + "，喷出一股血雨。\n"
            target_combat = character.meta.combat
            target_combat = Combat.start_busy(target_combat, 2 + Engine.rand(rng, 6))
            character = %{character | meta: Map.put(character.meta, :combat, target_combat)}

            # damage = ap + (int)me->query_skill("force")（me 为攻击方，force 经 data.dp 传入）
            damage = ap + dp
            damage = div(damage, 2) + Engine.rand(rng, damage)
            vitals = Vitals.damage(vitals, :qi, damage)
            vitals = Vitals.wound(vitals, :qi, div(damage * 150, 100))

            # limb parts
            msg1 = "$n眼见$N来势如此凶悍，只觉这一招决计无法抵挡，急忙飞身闪避，然而只听“嗤啦”一声，那\n柄"
            msg2 = "已然刺穿"
            msg3 = "，喷出一股血雨。\n"
            # limb = limbs[random(sizeof(limbs))] else "要害"
            target_limbs = Map.get(character.meta, :limbs, ["要害"])
            limb = Enum.random(target_limbs)

            conn =
              Broadcast.publish(
                conn,
                Messages.interpolate(
                  Enum.join([msg1, weapon_name, msg2, limb, msg3], ""),
                  n1: attacker.name,
                  n2: character.name
                )
              )
          end
        end
      end
    else
      # Main miss
      # me->start_busy(8)
      # "可是$n早已料到$N有此一着，身形急动，躲开了这一杀着。\n"
      msg = "可是$n早已料到$N有此一着，身形急动，躲开了这一杀着。\n"

      conn =
        Broadcast.publish(conn, Messages.interpolate(msg, n1: attacker.name, n2: character.name))
    end

    character = %{character | meta: %{character.meta | vitals: vitals}}

    # LPC: target->kill_ob(me);
    combat = Combat.kill_ob(character.meta.combat, ref(attacker))
    character = %{character | meta: Map.put(character.meta, :combat, combat)}

    # LPC: 命中 me->start_busy(6) + me->set("neili", 0)；失手 me->start_busy(8)
    #      （命中另有 me->add("max_neili", -random(50))，feedback 不支持攻击方
    #       max_neili 扣减，此处略）
    if main_hit do
      Performs.feedback(attacker, neili, 6)
    else
      Performs.feedback(attacker, 0, 8)
    end

    conn
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"max_neili", "-50"}], "assign_refs": [{"ap", "sword"}, {"damage", "force"}, {"dp", "force"}], "busy_lines": ["me->start_busy(6);", "target->start_busy(2 + random(6));", "me->start_busy(8);"], "level_gates": [{"force", "250"}, {"zhengliangyi-jian", "180"}], "map_gates": [{"sword", "zhengliangyi-jian"}], "remote_damage": true, "resource_gates": [{"max_neili", "3000"}, {"neili", "200"}], "set_flags": [{"neili", "0"}], "temp_set": ["die_reason"]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define SUI "「" HIW "玉碎昆冈" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         object weapon;
  #         int damage;
  #         string msg;
  #         string pmsg;
  #         string *limbs;
  #         string  limb;
  #         int ap, dp;
  # 
  #         if (userp(me) && ! me->query("can_perform/zhengliangyi-jian/sui"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target)
  #         {
  #                 me->clean_up_enemy();
  #                 target = me->select_opponent();
  #         }
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(SUI "只能对战斗中的对手使用。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             (string)weapon->query("skill_type") != "sword")
  #                 return notify_fail("你使用的武器不对，无法施展" SUI "。\n");
  # 
  #         if ((int)me->query_skill("zhengliangyi-jian", 1) < 180)
  #                 return notify_fail("你的正两仪剑法不够娴熟，难以施展" SUI "。\n");
  # 
  #         if ((int)me->query_skill("force") < 250)
  #                 return notify_fail("你的内功火候不足，难以施展" SUI "。\n");
  # 
  #         if (me->query("max_neili") < 3000)
  #                 return notify_fail("你的内力修为不足，难以施展" SUI "。\n");
  # 
  #         if (me->query("neili") < 200)
  #                 return notify_fail("你现在的真气不够，难以施展" SUI "。\n");
  # 
  #         if (me->query_skill_mapped("sword") != "zhengliangyi-jian") 
  #                 return notify_fail("你没有激发正两仪剑法，难以施展" SUI "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIY "$N" HIY "仰天一声惨笑，将" + weapon->name() + HIY
  #               "剑尖指向自己胸口，剑柄斜斜向外，连人带剑电射而出，直"
  #               "扑$n" HIY "而去！\n" NOR;
  #         me->add("max_neili", -50);
  # 
  #         me->want_kill(target);
  #         target->kill_ob(me);
  #         ap = me->query_skill("sword");
  #         dp = target->query_skill("force");
  # 
  #         if (ap / 2 + random(ap * 3 / 2) > dp)
  #         {
  #                 me->start_busy(6);
  #                 me->set("neili", 0);
  #                 me->add("max_neili", -random(50));
  #                 damage = 0;
  # 
  #                 if (ap < dp * 3 / 4 &&
  #                    me->query("max_neili") < target->query("max_neili") * 3 / 4)
  #                 {
  #                         msg += HIY "可是$n" HIY "一声冷哼，飞身闪开来招，又顺势转身一"
  #                                "掌拍向$N" HIY "面门。\n" NOR + HIR "只听“喀嚓”一声"
  #                                "，$n" HIR "那掌正好打在$N" HIR "头顶，$N" HIR "哀嚎一"
  #                                "声，软软的瘫倒。\n" NOR;
  #                         message_combatd(msg, me, target);
  #                         me->set_temp("die_reason", "使用一招玉碎昆冈，拼命不成，反被"
  #                                      + target->name() + "击毙");
  #                         me->die(target);
  #                         return 1;
  #                 } else
  #                 if (ap > dp &&
  #                    me->query("max_neili") > target->query("max_neili"))
  #                 {
  #                         msg += HIR "$n" HIR "眼见$N" HIR "来势如此凶悍，这一招决计无"
  #                                "法抵挡，骇怖达于极点，竟致僵立，束手待毙。\n只听“噗"
  #                                "嗤”一声，" + weapon->name() + HIR "已然透过$n" HIR
  #                                "前胸而入，喷出一股血雨。\n" NOR;
  #                         message_combatd(msg, me, target);
  #                         target->set_temp("die_reason", "被" + me->name() + "使一招玉"
  #                                          "碎昆冈刺死了");
  #                         target->die(me);
  #                         return 1;
  #                 } else
  #                 if (ap / 2 + random(ap * 2 / 3) > dp)
  #                 {
  #                         msg += HIR "$n" HIR "眼见$N" HIR "来势如此凶悍，只觉这一招决"
  #                                "计无法抵挡，骇怖达于极点，慌乱之中一掌猛拍而出，击\n"
  #                                "向$N" HIR "面门，竟也是同归于尽的招数。只听“噗嗤”一"
  #                                "声，" + weapon->name() + HIR "已然透过$n" HIR "前胸，"
  #                                "喷出一股血雨。\n同时$n" HIR "那一掌也正好打在$N" HIR
  #                                "头顶，听得“喀嚓”一声，$N" HIR "头盖骨完全碎裂，软软"
  #                                "的瘫倒。\n" NOR;
  #                         message_combatd(msg, me, target);
  #                         me->set_temp("die_reason", "使用一招玉碎昆冈与" +
  #                                      target->name() + "同归于尽了");
  #                         target->set_temp("die_reason", "被" + me->name() + "使一招玉"
  #                                          "碎昆冈，两人一块去见了黑白无常");
  #                         target->die(me);
  #                         me->die();
  #                         return 1;
  #                 } else
  #                 {
  #                         target->start_busy(2 + random(6));
  #         
  #                         damage = ap + (int)me->query_skill("force");
  #                         damage = damage / 2 + random(damage);
  # 
  #                         if (arrayp(limbs = target->query("limbs")))
  #                                 limb = limbs[random(sizeof(limbs))];
  #                         else
  #                                 limb = "要害";
  #                         pmsg = HIR "$n" HIR "眼见$N" HIR "来势如此凶悍，只觉这一招决"
  #                                "计无法抵挡，急忙飞身闪避，然而只听“嗤啦”一声，那\n"
  #                                "柄" + weapon->name() + HIR "已然刺穿" + limb + HIR "，"
  #                                "喷出一股血雨。\n" NOR;
  #                         msg += COMBAT_D->do_damage(me, target, WEAPON_ATTACK, damage,
  #                                150, pmsg);
  #                 }
  #         } else 
  #         {
  #                 me->start_busy(8);
  #                 msg += HIY "可是$n" HIY "早已料到$N"
  #                        HIY "有此一着，身形急动，躲开"
  #                        "了这一杀着。\n" NOR;
  #         }
  #         message_combatd(msg, me, target);
  #         return 1;
  # }
end
