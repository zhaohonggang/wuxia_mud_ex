defmodule Kantele.Combat.Skills.Performs.TianyuQijian.Shan do
  @moduledoc """
  perform「闪剑诀」（source tianyu-qijian/shan.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "tianyu-qijian/shan"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "tianyu-qijian")
    ap = Stats.skill(stats, "sword")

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
      Stats.skill(stats, "tianyu-qijian") < 60 -> {:error, "你的天羽奇剑不够娴熟，难以施展「闪剑诀」。\n"}
      Stats.skill(stats, "force") < 100 -> {:error, "你的内功火候不足，难以施展「闪剑诀」。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "sword") != "tianyu-qijian" -> {:error, "你没有激发天羽奇剑，难以施展「闪剑诀」。\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 100 -> {:error, "你现在的真气不足，难以施展「闪剑诀」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) == nil -> {:error, "你使用的武器不对，难以施展「闪剑诀」。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 100}
    vitals = %{vitals | neili: vitals.neili - 80}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 1)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}
    conn = Broadcast.publish(conn, "$N身子微动，手腕一探，顿时一道剑光至剑尖透出，疾电般射向$n。", n1: character.name)

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「闪剑诀」只能对战斗中的对手使用。\n"}
    end
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    cond do
      character.meta.combat.dead ->
        Broadcast.publish(conn, "对方都已经这样了，用不着这么费力吧？", n1: attacker.name, n2: character.name)

      character.meta.combat.busy > 0 ->
        Broadcast.publish(conn, "$n目前正自顾不暇，放胆攻击吧。", n1: attacker.name, n2: character.name)

      true ->
        do_resolve_incoming(conn, character, attacker, data)
    end
  end

  defp do_resolve_incoming(conn, character, attacker, data) do
    stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    dp = Stats.skill(stats, "parry")
    hit? = div(ap, 2) + Engine.rand(rng, max(ap, 1)) > dp
    vitals = character.meta.vitals
    character = %{character | meta: %{character.meta | vitals: vitals}}
    Performs.feedback(attacker, 80, 1)

    msg =
      if hit?,
        do: "$n大吃一惊，慌忙招架，这一下便失了先机。",
        else: "可是$p不慌不忙，看破了此招虚实，并没有受到半点影响。"

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-100"}, {"neili", "-80"}], "assign_refs": [{"ap", "sword"}, {"dp", "parry"}], "busy_lines": ["if (target->is_busy())", "target->start_busy((int)me->query_skill("tianyu-qijian", 1) / 23 + 1);", "me->start_busy(1);"], "level_gates": [{"force", "100"}, {"tianyu-qijian", "60"}], "map_gates": [{"sword", "tianyu-qijian"}], "remote_damage": false, "resource_gates": [{"neili", "100"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define SHAN "「" HIW "闪剑诀" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #     object weapon;
  #   int ap, dp;
  #     string msg;
  # 
  #         if (userp(me) && ! me->query("can_perform/tianyu-qijian/shan"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #     if (! target) target = offensive_target(me);
  # 
  #     if (! target || ! me->is_fighting(target))
  #         return notify_fail(SHAN "只能对战斗中的对手使用。\n");
  # 
  #     if (! objectp(weapon = me->query_temp("weapon")) ||
  #         (string)weapon->query("skill_type") != "sword")
  #         return notify_fail("你使用的武器不对，难以施展" SHAN "。\n");
  # 
  #     if (target->is_busy())
  #         return notify_fail(target->name() + "目前正自顾不暇，放胆攻击吧。\n");
  # 
  #     if ((int)me->query_skill("tianyu-qijian", 1) < 60)
  #         return notify_fail("你的天羽奇剑不够娴熟，难以施展" SHAN "。\n");
  # 
  #     if ((int)me->query_skill("force") < 100)
  #         return notify_fail("你的内功火候不足，难以施展" SHAN "。\n");
  # 
  #     if ((int)me->query("neili") < 100)
  #         return notify_fail("你现在的真气不足，难以施展" SHAN "。\n");
  # 
  #         if (me->query_skill_mapped("sword") != "tianyu-qijian")
  #                 return notify_fail("你没有激发天羽奇剑，难以施展" SHAN "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #     msg = HIW "$N" HIW "身子微动，手腕一探，顿时一道剑光至剑尖透出，疾电般"
  #               "射向$n" HIW "。\n" NOR;
  #     me->add("neili", -80);
  # 
  #         ap = me->query_skill("sword");
  #         dp = target->query_skill("parry");
  # 
  #         if (ap / 2 + random(ap) > dp)
  # 
  #     {
  #         msg += HIR "$n" HIR "大吃一惊，慌忙招架，这一下便失了先机。\n" NOR;
  #         target->start_busy((int)me->query_skill("tianyu-qijian", 1) / 23 + 1);
  #     } else
  #     {
  #         msg += CYN "可是$p" CYN "不慌不忙，看破了此招"
  #                        "虚实，并没有受到半点影响。\n" NOR;
  #         me->add("neili", -100);
  #         me->start_busy(1);
  #     }
  #     message_combatd(msg, me, target);
  # 
  #     return 1;
  # }
end
