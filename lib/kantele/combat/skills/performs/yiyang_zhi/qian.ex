defmodule Kantele.Combat.Skills.Performs.YiyangZhi.Qian do
  @moduledoc """
  perform「一指乾坤」（source yiyang-zhi/qian.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "yiyang-zhi/qian"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "yiyang-zhi")
    ap = Stats.skill(stats, "finger") + Stats.skill(stats, "force")
    damage = div(ap, 2) + Engine.rand(rng, div(ap, 2))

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

  # 核对说明 门槛由提取器机械生成，文案/查法需按原始源码核对
  defp check_gates(character) do
    with :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_resources(character),
         :ok <- check_weapon(character) do
      :ok
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "yiyang-zhi") < 160 -> {:error, "你一阳指诀不够娴熟，难以施展「一指乾坤」。\n"}
      Stats.skill(stats, "jingluo-xue") < 160 -> {:error, "你对经络学了解不够，难以施展「一指乾坤」。\n"}
      Stats.skill(stats, "force") < 220 -> {:error, "你的内功火候不够，难以施展「一指乾坤」。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "finger") != "yiyang-zhi" ->
        {:error, "你没有激发一阳指诀，难以施展「一指乾坤」。\n"}

      Stats.prepared_perform(stats, "finger") == nil or
          String.split(Stats.prepared_perform(stats, "finger"), "/") |> hd() != "yiyang-zhi" ->
        {:error, "你没有准备一阳指诀，难以施展「一指乾坤」。\n"}

      true ->
        :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.max_neili < 2400 -> {:error, "你的内力修为不足，难以施展「一指乾坤」。\n"}
      vitals.neili < 500 -> {:error, "你现在的真气不够，难以施展「一指乾坤」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) != nil -> {:error, "「一指乾坤」只能空手施展。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # LPC: me->add("neili", -150/-200)
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 150}
    vitals = %{vitals | neili: vitals.neili - 200}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 2)
    combat = Combat.start_busy(combat, 4)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}

    # LPC: colors removed by join_adjacent → single literal
    conn = Broadcast.publish(conn, "$N陡然使出「一指乾坤」绝技，单指劲点$n檀中要穴，招式变化精奇之极！\n", n1: character.name)

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「一指乾坤」只能对战斗中的对手使用。\n"}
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
    stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    dp = Stats.skill(stats, "parry") + Stats.skill(stats, "force")
    hit? = div(ap, 2) + Engine.rand(rng, max(ap, 1)) > dp

    Performs.feedback(attacker, 200, 4)

    vitals =
      if hit? do
        damage = div(ap, 2) + Engine.rand(rng, max(div(ap, 2), 1))
        Vitals.damage(character.meta.vitals, :qi, damage)
      else
        character.meta.vitals
      end

    character = %{character | meta: %{character.meta | vitals: vitals}}

    msg =
      if hit? do
        "$n只觉胸口一麻，已被$N一指点中，顿时气血上涌，喷出数口鲜血。\n"
      else
        "可是$n看破了$N的招数，连消带打挡开了这一指。\n"
      end

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-150"}, {"neili", "-200"}], "assign_refs": [{"ap", "finger"}, {"dp", "parry"}], "busy_lines": ["me->start_busy(2);", "me->start_busy(4);"], "level_gates": [{"force", "220"}, {"jingluo-xue", "160"}, {"yiyang-zhi", "160"}], "map_gates": [{"finger", "yiyang-zhi"}], "prepared_gates": [{"finger", "yiyang-zhi"}], "remote_damage": true, "resource_gates": [{"max_neili", "2400"}, {"neili", "500"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define QIAN "「" HIR "一指乾坤" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         string msg;
  #         int ap, dp;
  #         int damage;
  # 
  #         if (userp(me) && ! me->query("can_perform/yiyang-zhi/qian"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(QIAN "只能对战斗中的对手使用。\n");
  #  
  #         if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  #                 return notify_fail(QIAN "只能空手施展。\n");
  # 
  #         if ((int)me->query_skill("yiyang-zhi", 1) < 160)
  #                 return notify_fail("你一阳指诀不够娴熟，难以施展" QIAN "。\n");
  # 
  #         if ((int)me->query_skill("jingluo-xue", 1) < 160)
  #                 return notify_fail("你对经络学了解不够，难以施展" QIAN "。\n");
  # 
  #         if (me->query_skill_mapped("finger") != "yiyang-zhi")
  #                 return notify_fail("你没有激发一阳指诀，难以施展" QIAN "。\n");
  # 
  #         if (me->query_skill_prepared("finger") != "yiyang-zhi")
  #                 return notify_fail("你没有准备一阳指诀，难以施展" QIAN "。\n");
  # 
  #         if ((int)me->query_skill("force") < 220)
  #                 return notify_fail("你的内功火候不够，难以施展" QIAN "。\n");
  # 
  #         if (me->query("max_neili") < 2400)
  #                 return notify_fail("你的内力修为不足，难以施展" QIAN "。\n");
  # 
  #         if ((int)me->query("neili") < 500)
  #                 return notify_fail("你现在的真气不够，难以施展" QIAN "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIY "$N" HIY "陡然使出「" HIR "一指乾坤" HIY "」绝技，单指劲"
  #               "点$n" HIY "檀中要穴，招式变化精奇之极！\n" NOR;
  # 
  #         ap = me->query_skill("finger") + me->query_skill("force");
  #         dp = target->query_skill("parry") + target->query_skill("force");
  # 
  #         if (ap / 2 + random(ap) > dp)
  #         {
  #                 //damage = ap / 2 + random(ap / 3);
  #                 damage = ap / 2 + random(ap / 2);
  #                 msg += COMBAT_D->do_damage(me, target, UNARMED_ATTACK, damage, 75,
  #                                            HIR "$n" HIR "只觉胸口一麻，已被$N" HIR
  #                                            "一指点中，顿时气血上涌，喷出数口鲜血"
  #                                            "。\n" NOR);
  #                 me->add("neili", -200);
  #                 me->start_busy(2);
  #         } else
  #         {
  #                 msg += CYN "可是$n" CYN "看破了$N" CYN "的招"
  #                        "数，连消带打挡开了这一指。\n" NOR;
  #                 me->start_busy(4);
  #                 me->add("neili", -150);
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
