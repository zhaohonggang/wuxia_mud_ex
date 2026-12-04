defmodule Kantele.Combat.Skills.Performs.TaijiQuan.Zhen do
  @moduledoc """
  震字诀「zhen」（对照 `kungfu/skill/taiji-quan/zhen.c`）

  需空手、太极拳>=150、真气>=200、激发并准备太极拳、目标存活。攻击方恒扣
  50 真气并忙乱 3；命中判定 `random(force) > 目标force/2`：命中令目标忙乱
  `random(3)`，伤害 `force/2 + random(force/2)`。

  差异（已核对，按本引擎语义落地）：
  - 目标死亡在攻击方侧用快照拒绝；目标忙乱与伤害在目标侧
    `combat/perform-incoming` 结算；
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
  alias Kantele.Combat.Skill

  @perform_id "taiji-quan/zhen"
  @move_name "「震字诀」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "taiji-quan")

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
          force: Stats.skill(stats, "force"),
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
      Stats.skill(stats, "taiji-quan") < 150 -> {:error, "你的太极拳等级不够，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "unarmed") != "taiji-quan" ->
        {:error, "你没有激发太极拳，难以施展#{@move_name}。\n"}

      Stats.prepared_perform(stats, "unarmed") == nil or
          String.split(Stats.prepared_perform(stats, "unarmed"), "/") |> hd() != "taiji-quan" ->
        {:error, "你现在没有准备使用太极拳，无法使用#{@move_name}。\n"}

      true ->
        :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你的真气不够，难以施展#{@move_name}。\n"}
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

  defp apply_effect(conn, character, target) do
    # 攻击方消耗/Busy + 前置广播；命中分支结算在目标侧 do_resolve_incoming
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 50}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 3)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}

    conn =
      Broadcast.publish(
        conn,
        "$N使出太极拳「震」字诀，左手高，右手低，陡然回圈，企图以内力震伤$n。\n",
        n1: character.name,
        n2: target.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「震字诀」只能对战斗中的对手使用。\n"}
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
    force = Map.get(data, :force, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    tforce = Stats.skill(stats, "force")

    # LPC: if (random(me->query_skill("force")) > target->query_skill("force") / 2)
    if Engine.rand(rng, max(force, 1)) > div(tforce, 2) do
      # LPC: target->start_busy(random(3));
      combat = Combat.start_busy(character.meta.combat, Engine.rand(rng, 3))
      character = %{character | meta: %{character.meta | combat: combat}}

      damage = div(force, 2) + Engine.rand(rng, div(force, 2))
      vitals = Vitals.damage(character.meta.vitals, :qi, damage)
      character = %{character | meta: %{character.meta | vitals: vitals}}

      conn
      |> Broadcast.publish(
        Messages.interpolate(
          "只见$N这一拳变化无方，气劲封了$n所有的退路，一拳正好命中。\n:内伤@?",
          n1: attacker.name,
          n2: character.name
        )
      )
      |> put_character(character)
    else
      conn
      |> Broadcast.publish(
        Messages.interpolate("可是$p看破了$P的企图，并没有上当。\n",
          n1: attacker.name,
          n2: character.name
        )
      )
    end
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define ZHEN "「" HIW "震字诀" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         int skill/*, ap, dp*/, damage;
  #     string msg;
  # 
  #         if (userp(me) && ! me->query("can_perform/taiji-quan/zhen"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target)
  #         {
  #                 me->clean_up_enemy();
  #                 target = me->select_opponent();
  #         }
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(ZHEN "只能对战斗中的对手使用。\n");
  # 
  #         if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  #                 return notify_fail(ZHEN "只能空手施展。\n");
  # 
  #         skill = me->query_skill("taiji-quan", 1);
  # 
  #         if (skill < 150)
  #                 return notify_fail("你的太极拳等级不够，难以施展" ZHEN "。\n");
  # 
  #         if (me->query("neili") < 200)
  #                 return notify_fail("你的真气不够，难以施展" ZHEN "。\n");
  # 
  #         if (me->query_skill_mapped("unarmed") != "taiji-quan")
  #                 return notify_fail("你没有激发太极拳，难以施展" ZHEN "。\n");
  # 
  #         if (me->query_skill_prepared("unarmed") != "taiji-quan")
  #                 return notify_fail("你现在没有准备使用太极拳，无法使用" ZHEN "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #     msg = HIW "$N" HIW "使出太极拳「震」字诀，左手高，右手低，陡然"
  #               "回圈，企图以内力震伤$n" HIW "。\n" NOR;
  #     me->add("neili", -50);
  # 
  #     if (random(me->query_skill("force")) > target->query_skill("force") / 2)
  #     {
  #         me->start_busy(3);
  #         target->start_busy(random(3));
  # 
  #         damage = (int)me->query_skill("force", 1);
  #                 damage = damage / 2 + random(damage / 2);
  # 
  #                 msg += COMBAT_D->do_damage(me, target, UNARMED_ATTACK, damage, 50,
  #                                            HIR "只见$N" HIR "这一拳变化无方，气劲"
  #                                            "封了$n" HIR "所有的退路，一拳正好命中"
  #                                            "。\n:内伤@?");
  #     } else
  #     {
  #         me->start_busy(3);
  #         msg += CYN "可是$p" CYN "看破了$P"
  #                        CYN "的企图，并没有上当。\n" NOR;
  #     }
  #     message_combatd(msg, me, target);
  #     return 1;
  # }
end
