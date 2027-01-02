defmodule Kantele.Combat.Skills.Performs.LongzhuaGong.Zhua do
  @moduledoc """
  perform「zhua」（source longzhua-gong/zhua.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "longzhua-gong/zhua"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "longzhua-gong")
    skill = Stats.skill(stats, "longzhua-gong")
    ap = Stats.skill(stats, "force") + Stats.skill(stats, "claw")
    damage = div(ap, 3) + Engine.rand(rng, div(ap, 3))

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
      Stats.skill(stats, "longzhua-gong") < 135 -> {:error, "你的龙爪功等级不够，不会使用「神龙抓」！\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "claw") != "longzhua-gong" -> {:error, "你没有激发龙爪功，无法使用「神龙抓」！\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你的真气不够，无法运用「神龙抓」！\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    # 核对说明 武器检查需人工核对（自动提取的文案仅供参考）：
    :ok
  end

  defp apply_effect(conn, character) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 180}
    vitals = %{vitals | neili: vitals.neili - 60}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 2)
    combat = Combat.start_busy(combat, 3)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}
    conn = Broadcast.publish(conn, "$N大喝一声，飞身扑至$n面前，随即伸手抓向$p的要害！", n1: character.name)

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「神龙抓」只能在战斗中对对手使用。\n"}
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
    Performs.feedback(attacker, 60, 3)

    msg =
      if hit,
        do: "$p见来势凶猛，难以躲避，只好勉强化解，谁知$P的手好像长了眼睛一般，扑哧一下正抓中$p的要害，登时鲜血飞溅！",
        else: "可是$p的看破了$P的招式，连消带打，全然化解了$P的攻势。"

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-180"}, {"neili", "-60"}], "assign_refs": [{"ap", "force"}, {"dp", "parry"}, {"skill", "longzhua-gong"}], "busy_lines": ["me->start_busy(2);", "me->start_busy(3);"], "map_gates": [{"claw", "longzhua-gong"}], "remote_damage": true, "resource_gates": [{"neili", "200"}], "var_gates": [{"skill", "135"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # // zhua.c 神龙抓
  # 
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me)
  # {
  #     string msg;
  #     object target;
  #     int skill, ap, dp, damage;
  # 
  #         if (! target)
  #         {
  #             me->clean_up_enemy();
  #             target = me->select_opponent();
  #         }
  # 
  #     if (! target || ! me->is_fighting(target))
  #         return notify_fail("「神龙抓」只能在战斗中对对手使用。\n");
  # 
  #     skill = me->query_skill("longzhua-gong", 1);
  # 
  #     if (skill < 135)
  #         return notify_fail("你的龙爪功等级不够，不会使用「神龙抓」！\n");
  # 
  #     if (me->query("neili") < 200)
  #         return notify_fail("你的真气不够，无法运用「神龙抓」！\n");
  # 
  #     if (me->query_skill_mapped("claw") != "longzhua-gong")
  #         return notify_fail("你没有激发龙爪功，无法使用「神龙抓」！\n");
  # 
  #        if (! living(target))
  #               return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #     msg = HIY "$N" HIY "大喝一声，飞身扑至$n" HIY "面前，随即伸手抓向"
  #           "$p" HIY "的要害！\n" NOR;
  # 
  #     ap = me->query_skill("force") + me->query_skill("claw");
  #     dp = target->query_skill("parry") + target->query_skill("dodge");
  #     if (ap / 2 + random(ap) > dp)
  #     {
  #         me->add("neili", -180);
  #         damage = ap / 3 + random(ap / 3);
  #         msg += COMBAT_D->do_damage(me, target, UNARMED_ATTACK, damage, 45,
  #                                            HIR "$p" HIR "见来势凶猛，难以躲避，只好"
  #                                            "勉强化解，谁知$P" HIR "的手好像长了眼睛"
  #                                            "一般，扑哧一下正抓中$p" HIR "的要害，登"
  #                                            "时鲜血飞溅！\n" NOR);
  #         me->start_busy(2);
  #     } else
  #     {
  #         msg += CYN "可是$p" CYN "的看破了$P" CYN
  #                        "的招式，连消带打，全然化解了$P"
  #                        CYN "的攻势。\n" NOR;
  #         me->add("neili",-60);
  #         me->start_busy(3);
  #     }
  #     message_combatd(msg, me, target);
  # 
  #     return 1;
  # }
end
