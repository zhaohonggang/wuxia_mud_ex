defmodule Kantele.Combat.Skills.Performs.TaijiJian.Jia do
  @moduledoc """
  驾字诀「jia」（对照 `kungfu/skill/taiji-jian/jia.c`）

  需持剑、目标持械且未忙乱、太极剑法>=150、真实气>=200、激发 sword 为太极剑法。
  命中判定 `ap/2 + random(ap*4/3) > 目标parry`（ap = sword）：命中扣内力 80、
  忙乱 1，追加伤害 `ap/8 + random(ap/8)`，并有第二次判定令目标忙乱；
  未命中扣内力 60、忙乱 3。

  差异（已核对，按本引擎语义落地）：
  - LPC 在攻击方与目标不同进程，目标忙乱/死亡与命中结算放在目标侧
    `combat/perform-incoming`，攻击方的扣内力与忙乱经 `combat/perform-feedback` 回传；
  - 原始 LPC 源码完整保留在文末，不丢信息。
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

  @perform_id "taiji-jian/jia"
  @move_name "「驾字诀」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "taiji-jian")
    ap = Stats.skill(stats, "sword")
    damage = div(ap, 8) + Engine.rand(rng, div(ap, 8))

    with :ok <- check_perform_known(character),
         :ok <- check_gates(character),
         {:ok, target} <- target(combat) do
      send(target.pid, %Event{
        from_pid: self(),
        topic: "combat/perform-incoming",
        data: %{
          attacker: ref(character),
          perform_id: @perform_id,
          level: lvl,
          skill: lvl,
          ap: ap,
          damage: damage,
          weapon_name: weapon_name(combat),
          target_weapon_name: weapon_name(target.meta.combat),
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

  # LPC 门序：can_perform → target → 己方剑 → skill → neili → mapped →
  #           目标兵器 → 目标忙乱 → living(target)
  defp check_gates(character) do
    with :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_resources(character),
         :ok <- check_weapon(character),
         :ok <- check_target_weapon(character),
         :ok <- check_target_busy(character) do
      :ok
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    if Stats.skill(stats, "taiji-jian") < 150 do
      {:error, "你的太极剑法等级不够，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    if Stats.mapped(stats, "sword") != "taiji-jian" do
      {:error, "你没有激发太极剑法，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    if vitals.neili < 200 do
      {:error, "你的真气不够，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  # LPC: weapon->query("skill_type") != "sword"
  defp check_weapon(character) do
    case Combat.weapon(character.meta.combat) do
      %{skill_type: "sword"} -> :ok
      _ -> {:error, "你使用的武器不对，难以施展#{@move_name}。\n"}
    end
  end

  defp check_target_weapon(character) do
    target = hd(character.meta.combat.enemies)

    if target && is_nil(Combat.weapon(target.meta.combat)) do
      {:error, "对方没有使用兵器，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_target_busy(character) do
    target = hd(character.meta.combat.enemies)

    if target && target.meta.combat.busy > 0 do
      {:error, target.name <> "目前正自顾不暇，放胆攻击吧。\n"}
    else
      :ok
    end
  end

  defp apply_effect(conn, character, target) do
    # LPC: msg = "只见$N收摄心神，以剑意运剑，手中" + wn1 + "每剑均以弧形刺出，
    #            弧形收回，每发一招都似放\n出一条细丝，要去缠在$n的" + wn2 + "之上。\n"
    # 内力与忙乱由目标侧按命中/落空经 perform-feedback 回传。
    text =
      "只见$N收摄心神，以剑意运剑，手中" <>
        weapon_name(character.meta.combat) <>
        "每剑均以弧形刺出，弧形收回，每发一招都似放\n出一条细丝，要去缠在$n的" <>
        weapon_name(target.meta.combat) <> "之上。\n"

    conn
    |> Broadcast.publish(text, n1: character.name, n2: target.name)
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp weapon_name(combat) do
    case Combat.weapon(combat) do
      %{name: name} -> name
      _ -> ""
    end
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "#{@move_name}只能对战斗中的对手使用。\n"}
    end
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    cond do
      character.meta.combat.dead ->
        # LPC: if (! living(target))
        Broadcast.publish(conn, "对方都已经这样了，用不着这么费力吧？\n",
          n1: attacker.name,
          n2: character.name
        )

      character.meta.combat.busy > 0 ->
        # LPC: if (target->is_busy())
        Broadcast.publish(conn, "$n目前正自顾不暇，放胆攻击吧。\n",
          n1: attacker.name,
          n2: character.name
        )

      true ->
        do_resolve_incoming(conn, character, attacker, data)
    end
  end

  defp do_resolve_incoming(conn, character, attacker, data) do
    stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    damage = Map.get(data, :damage, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    dp = Stats.skill(stats, "parry")
    bindings = [n1: attacker.name, n2: character.name]
    vitals = character.meta.vitals

    # LPC: if (ap / 2 + random(ap * 4 / 3) > dp)
    if div(ap, 2) + Engine.rand(rng, div(ap * 4, 3)) > dp do
      vitals = Vitals.damage(vitals, :qi, damage)
      # LPC: me->add("neili", -50); ... me->add("neili", -30); me->start_busy(1);
      Performs.feedback(attacker, 80, 1)

      combat =
        if div(ap, 2) + Engine.rand(rng, ap) > dp and character.meta.combat.busy == 0 do
          # LPC: if (ap / 2 + random(ap) > dp && ! target->is_busy())
          #          target->start_busy(ap / 30 + 2);
          Combat.start_busy(character.meta.combat, div(ap, 30) + 2)
        else
          character.meta.combat
        end

      character = %{character | meta: %{character.meta | vitals: vitals, combat: combat}}

      msg =
        "却见$n手中" <>
          Map.get(data, :target_weapon_name, "") <>
          "被" <>
          Map.get(data, :weapon_name, "") <>
          "缠住后不断增加重量，招数顿见涩滞，真力不由狂泻而出。\n"

      conn
      |> Broadcast.publish(Messages.interpolate(msg, bindings))
      |> put_character(character)
    else
      # LPC: me->add("neili", -50); ... me->add("neili", -10); me->start_busy(3);
      Performs.feedback(attacker, 60, 3)

      conn
      |> Broadcast.publish(Messages.interpolate("$n不禁大惊失色，急忙跃开数步，方才摆脱$N的力道。\n", bindings))
    end
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息）=====
  # #include <ansi.h>
  # #include <combat.h>
  #
  # #define JIA "「" HIC "驾字诀" NOR "」"
  #
  # inherit F_SSERVER;
  #
  # int perform(object me, object target)
  # {
  #         object weapon, weapon2;
  #         int skill, ap, dp, damage;
  #         string wn1, wn2, msg;
  #
  #         if (userp(me) && ! me->query("can_perform/taiji-jian/jia"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  #
  #         if (! target)
  #         {
  #                 me->clean_up_enemy();
  #                 target = me->select_opponent();
  #         }
  #
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(JIA "只能对战斗中的对手使用。\n");
  #
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             (string)weapon->query("skill_type") != "sword")
  #                 return notify_fail("你使用的武器不对，难以施展" JIA "。\n");
  #
  #         skill = me->query_skill("taiji-jian", 1);
  #
  #         if (skill < 150)
  #                 return notify_fail("你的太极剑法等级不够，难以施展" JIA "。\n");
  #
  #         if (me->query("neili") < 200)
  #                 return notify_fail("你的真气不够，难以施展" JIA "。\n");
  #
  #         if (me->query_skill_mapped("sword") != "taiji-jian")
  #                 return notify_fail("你没有激发太极剑法，难以施展" JIA "。\n");
  #
  #         if (! objectp(weapon2 = target->query_temp("weapon")))
  #                 return notify_fail("对方没有使用兵器，难以施展" JIA "。\n");
  #
  #         if (target->is_busy())
  #                 return notify_fail(target->name() + "目前正自顾不暇，放胆攻击吧。\n");
  #
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  #
  #         wn1 = weapon->name();
  #         wn2 = weapon2->name();
  #
  #         msg = HIC "只见$N" HIC "收摄心神，以剑意运剑，手中" + wn1 + HIC "每剑均以弧形"
  #               "刺出，弧形收回，每发一招都似放\n出一条细丝，要去缠在$n" HIC "的" + wn2 +
  #               HIC "之上。\n" NOR;
  #         me->add("neili", -50);
  #
  #         ap = me->query_skill("sword");
  #         dp = target->query_skill("parry");
  #         if (ap / 2 + random(ap * 4 / 3) > dp)
  #         {
  #                 me->add("neili", -30);
  #                 damage = ap / 8 + random(ap / 8);
  #                 msg += COMBAT_D->do_damage(me, target, WEAPON_ATTACK, damage, 10,
  #                                            HIR "却见$n" HIR "手中" + wn2 + HIR "被" +
  #                                            wn1 + HIR "缠住后不断增加重量，招数顿见涩"
  #                                            "滞，真力不由狂泻而出。\n" NOR);
  #                 me->start_busy(1);
  #                 if (ap / 2 + random(ap) > dp && ! target->is_busy())
  #                         target->start_busy(ap / 30 + 2);
  #         } else
  #         {
  #                 msg += CYN "$n" CYN "不禁大惊失色，急忙跃开数步，方才摆脱$N"
  #                        CYN "的力道。\n" NOR;
  #                 me->add("neili", -10);
  #                 me->start_busy(3);
  #         }
  #         message_combatd(msg, me, target);
  #
  #         return 1;
  # }
end
