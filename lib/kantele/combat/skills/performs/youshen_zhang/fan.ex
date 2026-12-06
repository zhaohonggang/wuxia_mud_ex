defmodule Kantele.Combat.Skills.Performs.YoushenZhang.Fan do
  @moduledoc """
  perform「翻卦连环掌」（source youshen-zhang/fan.c，由 translate_perform.py 生成，inherit F_SSERVER）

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

  @perform_id "youshen-zhang/fan"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "youshen-zhang")
    count = 0
    i = 0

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
      Stats.skill(stats, "force") < 160 -> {:error, "你的内功修为不够，难以施展「翻卦连环掌」。\n"}
      Stats.skill(stats, "youshen-zhang") < 120 -> {:error, "你的游身八卦掌不够娴熟，难以施展「翻卦连环掌」。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "unarmed") != "youshen-zhang" ->
        {:error, "你没有激发游身八卦掌，难以施展「翻卦连环掌」。\n"}

      Stats.prepared_perform(stats, "unarmed") == nil or
          String.split(Stats.prepared_perform(stats, "unarmed"), "/") |> hd() != "youshen-zhang" ->
        {:error, "你没有准备游身八卦掌，难以施展「翻卦连环掌」。\n"}

      true ->
        :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你现在真气不够，难以施展「翻卦连环掌」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) != nil -> {:error, "「翻卦连环掌」只能空手施展。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 150}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    conn = Broadcast.publish(conn, "只见$N脚踏八卦四方之位，身形在全场游走不定，双掌随后紧拍而出，紧紧缠绕着$n。", n1: character.name)

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「翻卦连环掌」只能对战斗中的对手使用。\n"}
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
    rng = Map.get(data, :rng, &:rand.uniform/1)
    _stats = character.meta.stats
    vitals = character.meta.vitals
    character = %{character | meta: %{character.meta | vitals: vitals}}
    Performs.feedback(attacker, 150, 1)

    msg =
      if Engine.rand(rng, 2) == 1 do
        "$n顿时觉得呼吸不畅，全然被$N这股奇怪的力道所制，只得拼命运动抵挡。"
      else
        "$n深吸一口气，凝神抵挡，但见周围$N掌影重重，$p却是临危不乱，镇定拆招。"
      end

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-150"}], "apply_adds": ["attack"], "assign_refs": [{"lvl", "youshen-zhang"}], "busy_lines": ["me->start_busy(1 + random(6));"], "level_gates": [{"force", "160"}, {"youshen-zhang", "120"}], "map_gates": [{"unarmed", "youshen-zhang"}], "prepared_gates": [{"unarmed", "youshen-zhang"}], "remote_damage": false, "resource_gates": [{"neili", "200"}], "var_gates": [{"i", "6"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define FAN "「" HIW "翻卦连环掌" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         string msg;
  #         int count;
  #         int lvl;
  #         int i;
  # 
  #         if (userp(me) && ! me->query("can_perform/youshen-zhang/fan"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(FAN "只能对战斗中的对手使用。\n");
  # 
  #         if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  #                 return notify_fail(FAN "只能空手施展。\n");
  # 
  #         if ((int)me->query_skill("force") < 160)
  #                 return notify_fail("你的内功修为不够，难以施展" FAN "。\n");
  # 
  #         if ((lvl = (int)me->query_skill("youshen-zhang", 1)) < 120)
  #                 return notify_fail("你的游身八卦掌不够娴熟，难以施展" FAN "。\n");
  # 
  #         if (me->query_skill_mapped("unarmed") != "youshen-zhang")
  #                 return notify_fail("你没有激发游身八卦掌，难以施展" FAN "。\n");
  # 
  #         if (me->query_skill_prepared("unarmed") != "youshen-zhang")
  #                 return notify_fail("你没有准备游身八卦掌，难以施展" FAN "。\n");
  # 
  #         if ((int)me->query("neili") < 200)
  #                 return notify_fail("你现在真气不够，难以施展" FAN "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIW "只见$N" HIW "脚踏八卦四方之位，身形在全场游走不定，双掌随后紧"
  #               "拍而出，紧紧缠绕着$n" HIW "。\n" NOR;
  #         me->add("neili", -150);
  # 
  #         if (random(me->query_skill("force") + me->query_skill("youshen-zhang")) >
  #             target->query_skill("force"))
  #         {
  #                 msg += HIR "$n" HIR "顿时觉得呼吸不畅，全然被$N"
  #                        HIR "这股奇怪的力道所制，只得拼命运动抵挡"
  #                        "。\n" NOR;
  #                 count = lvl / 5;
  #                 me->add_temp("apply/attack", count);
  #         } else
  #         {
  #                 msg += HIC "$n" HIC "深吸一口气，凝神抵挡，但见"
  #                        "周围$N" HIC "掌影重重，$p" HIC "却是临危"
  #                        "不乱，镇定拆招。\n" NOR;
  #                 count = 0;
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         for (i = 0; i < 6; i++)
  #         {
  #                 if (! me->is_fighting(target))
  #                         break;
  #                 COMBAT_D->do_attack(me, target, 0, 0);
  #         }
  #         me->start_busy(1 + random(6));
  #         me->add_temp("apply/attack", -count);
  #         return 1;
  # }
end
