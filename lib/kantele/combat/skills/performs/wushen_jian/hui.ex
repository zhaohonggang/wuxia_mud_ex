defmodule Kantele.Combat.Skills.Performs.WushenJian.Hui do
  @moduledoc """
  perform「回峰蜿蜒势」（source wushen-jian/hui.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "wushen-jian/hui"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "wushen-jian")
    level = Stats.skill(stats, "wushen-jian")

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
      Stats.skill(stats, "wushen-jian") < 180 -> {:error, "你衡山五神剑不够娴熟，难以施展「回峰蜿蜒势」。\n"}
      Stats.skill(stats, "force") < 250 -> {:error, "你的内功火候不足，难以施展「回峰蜿蜒势」。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "sword") != "wushen-jian" -> {:error, "你没有激发衡山五神剑，难以施展「回峰蜿蜒势」。\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 160 -> {:error, "你现在的真气不够，难以施展「回峰蜿蜒势」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) == nil -> {:error, "你使用的武器不对，难以施展「回峰蜿蜒势」。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 100}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 1)
    combat = Combat.start_busy(combat, 2)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}
    weapon = Combat.weapon(character.meta.combat)
    weapon_name = (weapon && Map.get(weapon, :name)) || ""

    conn =
      Broadcast.publish(
        conn,
        "$N使出衡山五神剑「回峰蜿蜒势」，手中" <> weapon_name <> "猛然反转，剑势迂回诡异，连连袭向$n。",
        n1: character.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「回峰蜿蜒势」只能对战斗中的对手使用。\n"}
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
    _stats0 = character.meta.stats
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    vitals = character.meta.vitals
    dp = Stats.skill(stats, "dodge") + Stats.skill(stats, "parry")
    hit? = div(ap, 2) + Engine.rand(rng, ap) > dp
    character = %{character | meta: %{character.meta | vitals: vitals}}
    Performs.feedback(attacker, 100, 2)

    msg =
      if hit? do
        "剑势迂回间$N招式陡然变快，$n已被$N攻的目不暇接，手忙脚乱！"
      else
        "可是$n看破了$N的企图，镇定解招，一丝不乱。"
      end

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-100"}], "assign_refs": [{"level", "wushen-jian"}], "busy_lines": ["if (target->is_busy())", "target->start_busy(level / 18 + 2);", "me->start_busy(1);", "me->start_busy(2);"], "level_gates": [{"force", "250"}], "map_gates": [{"sword", "wushen-jian"}], "remote_damage": false, "resource_gates": [{"neili", "160"}], "var_gates": [{"level", "180"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define HUI "「" HIG "回峰蜿蜒势" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #     object weapon;
  #     string msg;
  #         int level;
  # 
  #         if (userp(me) && ! me->query("can_perform/wushen-jian/hui"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(HUI "只能对战斗中的对手使用。\n");
  # 
  #     if (! objectp(weapon = me->query_temp("weapon"))
  #            || (string)weapon->query("skill_type") != "sword")
  #                 return notify_fail("你使用的武器不对，难以施展" HUI "。\n");
  # 
  #         if (target->is_busy())
  #                 return notify_fail(target->name() + "目前正自顾不暇，放胆攻击吧。\n");
  # 
  #         level = me->query_skill("wushen-jian", 1);
  # 
  #         if (level < 180)
  #         return notify_fail("你衡山五神剑不够娴熟，难以施展" HUI "。\n");
  # 
  #         if (me->query_skill_mapped("sword") != "wushen-jian")
  #                 return notify_fail("你没有激发衡山五神剑，难以施展" HUI "。\n");
  # 
  #     if ((int)me->query_skill("force") < 250)
  #         return notify_fail("你的内功火候不足，难以施展" HUI "。\n");
  # 
  #         if (me->query("neili") < 160)
  #                 return notify_fail("你现在的真气不够，难以施展" HUI "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #     msg = HIG "\n$N" HIG "使出衡山五神剑「" HIC "回峰蜿蜒势" HIG "」，"
  #               "手中" + weapon->name() + HIG "猛然反转，剑势迂回诡异，连"
  #               "连袭向$n" HIG "。" NOR;
  # 
  #         message_sort(msg, me, target);
  # 
  #         me->add("neili", -100);
  #         if (level / 2 + random(level) > target->query_skill("dodge", 1))
  #         {
  #         msg = HIR "剑势迂回间$N" HIR "招式陡然变快，$n已被$N"
  #                       HIR "攻的目不暇接，手忙脚乱！\n" NOR;
  #                 target->start_busy(level / 18 + 2);
  #                 me->start_busy(1);
  #     } else
  #         {
  #         msg = CYN "可是$n" CYN "看破了$N"
  #                       CYN "的企图，镇定解招，一丝不乱。\n" NOR;
  #                 me->start_busy(2);
  #     }
  #     message_combatd(msg, me, target);
  # 
  #     return 1;
  # }
end
