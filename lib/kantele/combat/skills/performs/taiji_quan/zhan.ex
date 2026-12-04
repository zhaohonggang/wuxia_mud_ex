defmodule Kantele.Combat.Skills.Performs.TaijiQuan.Zhan do
  @moduledoc """
  粘字诀「zhan」（对照 `kungfu/skill/taiji-quan/zhan.c`）

  需空手、太极拳>=150、真气>=200、激发并准备太极拳、目标存活。命中判定
  `ap/2 + random(ap*4/3) > 目标parry`（ap = unarmed）：命中扣 30 真气、忙乱 2，
  伤害 `ap/4 + random(ap/4)`，并有第二次判定令目标忙乱 `ap/50+1`；未命中扣
  10 真气、忙乱 3。

  差异（已核对，按本引擎语义落地）：
  - 目标死亡在攻击方侧用快照拒绝；命中与伤害在目标侧
    `combat/perform-incoming` 结算；攻击方扣内力与忙乱经
    `combat/perform-feedback` 回传；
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
  alias Kantele.Combat.Skill

  @perform_id "taiji-quan/zhan"
  @move_name "「粘字诀」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "taiji-quan")
    skill = Stats.skill(stats, "taiji-quan")
    ap = Stats.skill(stats, "unarmed")
    damage = div(ap, 4) + Engine.rand(rng, div(ap, 4))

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
          rng: rng
        }
      })

      apply_effect(conn, character)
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

  # LPC 门序：can_perform → target → 空手 → taiji-quan → neili →
  #           mapped unarmed → prepared unarmed → living(target)
  defp check_gates(character) do
    with :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_resources(character),
         :ok <- check_weapon(character),
         :ok <- check_target_living(character) do
      :ok
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "taiji-quan") < 150 -> {:error, "你的太极拳等级不够，难以施展「粘字诀」。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "unarmed") != "taiji-quan" ->
        {:error, "你没有激发太极拳，难以施展「粘字诀」。\n"}

      Stats.prepared_perform(stats, "unarmed") == nil or
          String.split(Stats.prepared_perform(stats, "unarmed"), "/") |> hd() != "taiji-quan" ->
        {:error, "你现在没有准备使用太极拳，无法使用「粘字诀」。\n"}

      true ->
        :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你的真气不够，难以施展「粘字诀」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    if Skill.wielding?(character) or Skill.secondary_wielding?(character) do
      {:error, "#{@move_name}只能空手施展。\n"}
    else
      :ok
    end
  end

  defp check_target_living(character) do
    target = hd(character.meta.combat.enemies)

    if target && (target.meta.combat.dead or target.meta.vitals.qi <= 0) do
      {:error, "对方都已经这样了，用不着这么费力吧？\n"}
    else
      :ok
    end
  end

  defp apply_effect(conn, character) do
    # LPC: 内力与忙乱按命中/落空在目标侧结算，经 perform-feedback 回传。
    conn =
      Broadcast.publish(
        conn,
        "$N连消带打，双手成圆形击出，这正是太极拳「圆转不断」四字的精意。只\n见$N随即平圈、立圈、正圈、斜圈，一个跟着一个，一个个太极圆圈顿时笼\n罩$n四面八方。\n",
        n1: character.name,
        n2: hd(character.meta.combat.enemies).name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「粘字诀」只能对战斗中的对手使用。\n"}
    end
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    if character.meta.combat.dead do
      Broadcast.publish(conn, "对方都已经这样了，用不着这么费力吧？\n",
        n1: attacker.name,
        n2: character.name
      )
    else
      do_resolve_incoming(conn, character, attacker, data)
    end
  end

  defp do_resolve_incoming(conn, character, attacker, data) do
    stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    dp = Stats.skill(stats, "parry")
    bindings = [n1: attacker.name, n2: character.name]

    # LPC: if (ap / 2 + random(ap * 4 / 3) > dp)
    if div(ap, 2) + Engine.rand(rng, div(ap * 4, 3)) > dp do
      # LPC: me->add("neili", -30); me->start_busy(2);
      Performs.feedback(attacker, 30, 2)

      damage = Map.get(data, :damage, 0)
      vitals = Vitals.damage(character.meta.vitals, :qi, damage)
      character = %{character | meta: %{character.meta | vitals: vitals}}

      combat =
        if div(ap, 2) + Engine.rand(rng, ap) > dp and character.meta.combat.busy == 0 do
          # LPC: target->start_busy(ap / 50 + 1);
          Combat.start_busy(character.meta.combat, div(ap, 50) + 1)
        else
          character.meta.combat
        end

      character = %{character | meta: %{character.meta | combat: combat}}

      conn
      |> Broadcast.publish(
        Messages.interpolate(
          "$n登时便被套得跌跌撞撞，身不由主的立足不稳，犹如中酒昏迷。\n",
          bindings
        )
      )
      |> put_character(character)
    else
      # LPC: me->add("neili", -10); me->start_busy(3);
      Performs.feedback(attacker, 10, 3)

      conn
      |> Broadcast.publish(
        Messages.interpolate(
          "可是$p的看破了$P的企图，巧妙的拆招，没露半点破绽。\n",
          bindings
        )
      )
    end
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define ZHAN "「" HIW "粘字诀" NOR "」"
  # 
  # inherit F_SSERVER;
  #  
  # int perform(object me)
  # {
  #         string msg;
  #         object /*weapon,*/ target;
  #         int skill, ap, dp, damage;
  # 
  #         if (userp(me) && ! me->query("can_perform/taiji-quan/zhan"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target)
  #         {
  #                 me->clean_up_enemy();
  #                 target = me->select_opponent();
  #         }
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(ZHAN "只能对战斗中的对手使用。\n");
  # 
  #         if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  #                 return notify_fail(ZHAN "只能空手施展。\n");
  # 
  #         skill = me->query_skill("taiji-quan", 1);
  # 
  #         if (skill < 150)
  #                 return notify_fail("你的太极拳等级不够，难以施展" ZHAN "。\n");
  # 
  #         if (me->query("neili") < 200)
  #                 return notify_fail("你的真气不够，难以施展" ZHAN "。\n");
  #  
  #         if (me->query_skill_mapped("unarmed") != "taiji-quan")
  #                 return notify_fail("你没有激发太极拳，难以施展" ZHAN "。\n");
  # 
  #         if (me->query_skill_prepared("unarmed") != "taiji-quan")
  #                 return notify_fail("你现在没有准备使用太极拳，无法使用" ZHAN "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIW "$N" HIW "连消带打，双手成圆形击出，这"
  #               "正是太极拳「圆转不断」四字的精意。只\n见$N"
  #               HIW "随即平圈、立圈、正圈、斜圈，一个跟着一"
  #               "个，一个个太极圆圈顿时笼\n罩$n" HIW "四面"
  #               "八方。\n" NOR;
  # 
  #         ap = me->query_skill("unarmed");
  #         dp = target->query_skill("parry");
  #         if (ap / 2 + random(ap * 4 / 3) > dp)
  #         {
  #                 me->add("neili", -30);
  #                 damage = ap / 4 + random(ap / 4);
  #                 msg += COMBAT_D->do_damage(me, target, UNARMED_ATTACK, damage, 20,
  #                                            HIR "$n" HIR "登时便被套得跌跌撞撞，身"
  #                                            "不由主的立足不稳，犹如中酒昏迷。\n"
  #                                            NOR);
  #                 me->start_busy(2);
  #                 if (ap / 2 + random(ap) > dp && ! target->is_busy())
  #                         target->start_busy(ap / 50 + 1);
  #         } else
  #         {
  #                 msg += CYN "可是$p" CYN "的看破了$P" CYN
  #                        "的企图，巧妙的拆招，没露半点破绽"
  #                        "。\n" NOR;
  #                 me->add("neili", -10);
  #                 me->start_busy(3);
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
