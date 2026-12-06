defmodule Kantele.Combat.Skills.Performs.YunzhouFufa.Feng do
  @moduledoc """
  perform「风魔舞」（source yunzhou-fufa/feng.c，由 translate_perform.py 生成，inherit F_SSERVER）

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

  @perform_id "yunzhou-fufa/feng"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "yunzhou-fufa")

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
      Stats.skill(stats, "yunzhou-fufa") < 60 -> {:error, "你的云帚拂法级别不够，无法施展「风魔舞」！\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "whip") != "yunzhou-fufa" -> {:error, "你没有激发云帚拂法，无法施展「风魔舞」！\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 100 -> {:error, "你现在真气不够，无法施展「风魔舞」！\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) == nil -> {:error, "你的武器不对，无法施展「风魔舞」\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 80}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 1)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}
    weapon = Combat.weapon(character.meta.combat)
    weapon_name = if weapon, do: Map.get(weapon, :name, ""), else: ""

    # LPC: msg = HIY "\n$N暴喝一声，潜运体内真气，将" + weapon->name() + HIY
    #            "挥舞得呼呼直响，直破长空，犹如漫天狂沙般卷向$n。" NOR;
    conn =
      Broadcast.publish(
        conn,
        "暴喝一声，潜运体内真气，将" <> weapon_name <> "挥舞得呼呼直响，直破长空，犹如漫天狂沙般卷向$n。",
        n1: character.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「风魔舞」只能对战斗中的对手使用。\n"}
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
    _stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    _stats = character.meta.stats
    vitals = character.meta.vitals
    character = %{character | meta: %{character.meta | vitals: vitals}}
    Performs.feedback(attacker, 80, 1)
    # LPC: if (random(me->query("combat_exp")) > (int)target->query("combat_exp") / 2)
    #        msg = HIR "$n" HIR "只觉风声萧萧，眼前万千鞭影，顿感" "手脚无措，惊慌不已。\n" NOR;
    #      else
    #        msg = CYN "可是$p" CYN "看破了$P" CYN "的企图，斜跳躲闪开来。\n" NOR;
    msg =
      if Engine.rand(rng, 2) == 1 do
        "$n只觉风声萧萧，眼前万千鞭影，顿感手脚无措，惊慌不已。\n"
      else
        "可是$p看破了$P的企图，斜跳躲闪开来。\n"
      end

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-80"}], "busy_lines": ["if (target->is_busy())", "me->start_busy(1);", "target->start_busy((int)me->query_skill("yunzhou-fufa") / 25 + 2);"], "level_gates": [{"yunzhou-fufa", "60"}], "map_gates": [{"whip", "yunzhou-fufa"}], "remote_damage": false, "resource_gates": [{"neili", "100"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # 
  # inherit F_SSERVER;
  # 
  # #define FENG "「" HIG "风魔舞" NOR "」"
  # 
  # int perform(object me, object target)
  # {
  #         object weapon;
  #         string msg;
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(FENG "只能对战斗中的对手使用。\n");
  # 
  #         if (target->is_busy())
  #                 return notify_fail(target->name() + "目前正自顾不暇，放"
  #                                    "胆攻击吧。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             weapon->query("skill_type") != "whip")
  #                 return notify_fail("你的武器不对，无法施展" FENG "\n");
  # 
  #         if (me->query_skill("yunzhou-fufa", 1) < 60)
  #                 return notify_fail("你的云帚拂法级别不够，无法施展" FENG "！\n");
  # 
  #         if (me->query("neili") < 100)
  #                 return notify_fail("你现在真气不够，无法施展" FENG "！\n");
  # 
  #         if (me->query_skill_mapped("whip") != "yunzhou-fufa")
  #                 return notify_fail("你没有激发云帚拂法，无法施展" FENG "！\n");
  # 
  #        if (! living(target))
  #               return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIY "\n$N暴喝一声，潜运体内真气，将" + weapon->name() + HIY 
  #               "挥舞得呼呼直响，直破长空，犹如漫天狂沙般卷向$n。" NOR;
  # 
  #         me->start_busy(1);
  # 
  #         message_sort(msg, me, target);
  # 
  #         if (random(me->query("combat_exp")) > (int)target->query("combat_exp") / 2)
  #         {
  #                 msg = HIR "$n" HIR "只觉风声萧萧，眼前万千鞭影，顿感"
  #                       "手脚无措，惊慌不已。\n" NOR;
  #                 target->start_busy((int)me->query_skill("yunzhou-fufa") / 25 + 2);
  #         } else
  #         {
  #                 msg = CYN "可是$p" CYN "看破了$P"
  #                       CYN "的企图，斜跳躲闪开来。\n" NOR;
  #         }
  #         me->add("neili", -80);
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
