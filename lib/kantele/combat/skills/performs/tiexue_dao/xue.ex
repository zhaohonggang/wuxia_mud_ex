defmodule Kantele.Combat.Skills.Performs.TiexueDao.Xue do
  @moduledoc """
  perform「血浪滔天」（source tiexue-dao/xue.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "tiexue-dao/xue"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "tiexue-dao")
    ap = Stats.skill(stats, "blade")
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
      Stats.skill(stats, "tiexue-dao") < 100 -> {:error, "你铁血刀法等级不够，难以施展「血浪滔天」。\n"}
      Stats.skill(stats, "force") < 150 -> {:error, "你的内功修为不够，难以施展「血浪滔天」。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "blade") != "tiexue-dao" -> {:error, "你没有激发铁血刀法，难以施展「血浪滔天」。\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你目前的真气不足，难以施展「血浪滔天」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) == nil -> {:error, "你所使用的武器不对，难以施展「血浪滔天」。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 120}
    vitals = %{vitals | neili: vitals.neili - 80}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    weapon = Combat.weapon(combat)
    weapon_name = (weapon && Map.get(weapon, :name)) || ""
    combat = Combat.start_busy(combat, 2)
    combat = Combat.start_busy(combat, 3)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}

    conn =
      Broadcast.publish(conn, "$N杀气大盛，手中" <> weapon_name <> "一振，顿时一道血光从刀锋闪过，将$n团团裹住。",
        n1: character.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「血浪滔天」只能对战斗中的对手使用。\n"}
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
    _stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    damage = Map.get(data, :damage, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    dp = Stats.skill(stats, "dodge") + Stats.skill(stats, "parry")
    hit = div(ap, 2) + Engine.rand(rng, ap) > dp
    vitals = character.meta.vitals

    if hit do
      vitals = Vitals.damage(vitals, :qi, damage)
    end

    character = %{character | meta: %{character.meta | vitals: vitals}}
    Performs.feedback(attacker, 80, 3)
    msg = if hit, do: "只听$n一声惨嚎，嗤啦一声，一股血柱自血色刀影中激射而出。", else: "可是$n眼明手快，奋力招架，将$N的招式全部挡开。"
    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-120"}, {"neili", "-80"}], "assign_refs": [{"ap", "blade"}, {"dp", "parry"}], "busy_lines": ["me->start_busy(2);", "me->start_busy(3);"], "level_gates": [{"force", "150"}, {"tiexue-dao", "100"}], "map_gates": [{"blade", "tiexue-dao"}], "remote_damage": true, "resource_gates": [{"neili", "200"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define XUE "「" HIR "血浪滔天" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         object weapon;
  #         string msg;
  #         int ap, dp;
  #         int damage;
  # 
  #         if (userp(me) && ! me->query("can_perform/tiexue-dao/xue"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target)
  #         {
  #                 me->clean_up_enemy();
  #                 target = me->select_opponent();
  #         }
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(XUE "只能对战斗中的对手使用。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon"))
  #            || (string)weapon->query("skill_type") != "blade")
  #                 return notify_fail("你所使用的武器不对，难以施展" XUE "。\n");
  # 
  #         if (me->query_skill("tiexue-dao", 1) < 100)
  #                 return notify_fail("你铁血刀法等级不够，难以施展" XUE "。\n");
  # 
  #         if (me->query_skill_mapped("blade") != "tiexue-dao")
  #                 return notify_fail("你没有激发铁血刀法，难以施展" XUE "。\n");
  # 
  #         if (me->query_skill("force") < 150)
  #                 return notify_fail("你的内功修为不够，难以施展" XUE "。\n");
  # 
  #         if (me->query("neili") < 200)
  #                 return notify_fail("你目前的真气不足，难以施展" XUE "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIR "$N" HIR "杀气大盛，手中" + weapon->name() +
  #               HIR "一振，顿时一道血光从刀锋闪过，将$n"
  #               HIR "团团裹住。\n" NOR;
  # 
  #         ap = me->query_skill("blade");
  #         dp = target->query_skill("parry");
  # 
  #         if (ap / 2 + random(ap) > dp)
  #         {
  #                 damage = ap / 2 + random(ap / 2);
  #                 msg += COMBAT_D->do_damage(me, target, WEAPON_ATTACK, damage, 35,
  #                                            HIR "只听$n" HIR "一声惨嚎，嗤啦一声，"
  #                                            "一股血柱自" HIR "血色刀影中激射而出。"
  #                                            "\n" NOR);
  #                 me->start_busy(2);
  #                 me->add("neili", -120);
  #         } else
  #         {
  #                 msg += CYN "可是$n" CYN "眼明手快，奋力招架，将$N"
  #                        CYN "的招式全部挡开。\n" NOR;
  #                 me->start_busy(3);
  #                 me->add("neili", -80);
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
