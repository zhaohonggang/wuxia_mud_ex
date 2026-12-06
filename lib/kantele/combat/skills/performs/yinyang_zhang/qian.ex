defmodule Kantele.Combat.Skills.Performs.YinyangZhang.Qian do
  @moduledoc """
  perform「千掌环」（source yinyang-zhang/qian.c，由 translate_perform.py 生成，inherit F_SSERVER）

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

  @perform_id "yinyang-zhang/qian"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "yinyang-zhang")
    ap = Stats.skill(stats, "strike")
    attack_time = 6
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
      Stats.skill(stats, "yinyang-zhang") < 100 -> {:error, "你阴阳掌不够娴熟，难以施展「千掌环」。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.prepared_perform(stats, "strike") == nil or
          String.split(Stats.prepared_perform(stats, "strike"), "/") |> hd() != "yinyang-zhang" ->
        {:error, "你没有准备阴阳掌，难以施展「千掌环」。\n"}

      true ->
        :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你现在的真气不够，难以施展「千掌环」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) != nil -> {:error, "「千掌环」只能空手施展。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    conn =
      Broadcast.publish(
        conn,
        "\n$N一声长啸，将内力运于双掌之上，施出绝招「千掌环」，刹时间尘土漫天飞扬，$N双掌不断地连续拍出，攻势凌厉，令人不敢大意。\n",
        n1: character.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「千掌环」只能对战斗中的对手使用。\n"}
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
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    dp = Stats.skill(stats, "dodge")
    hit = Engine.rand(rng, max(ap, 1)) > div(dp, 2)

    vitals = character.meta.vitals
    character = %{character | meta: %{character.meta | vitals: vitals}}

    msg =
      if hit,
        do: "结果$n目不暇接，顿时被$N掌风所困，顿时阵脚大乱。",
        else: "$n看清$N这几招的来路，但内劲所至，掌风犀利，也只得小心抵挡。\n"

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"apply_adds": ["attack"], "assign_refs": [{"ap", "strike"}, {"dp", "dodge"}], "busy_lines": ["if (target->is_busy())", "me->start_busy(1 + random(attack_time));"], "level_gates": [{"yinyang-zhang", "100"}], "prepared_gates": [{"strike", "yinyang-zhang"}], "remote_damage": false, "resource_gates": [{"neili", "200"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define QIAN "「" HIW "千掌环" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         string msg;
  #         int ap, dp;
  #         int attack_time, i;
  # 
  #         if (userp(me) && ! me->query("can_perform/yinyang-zhang/qian"))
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
  #         if (target->is_busy())
  #                 return notify_fail(target->name() + "目前正自顾不暇，放胆攻击吧。\n");
  # 
  #         if ((int)me->query_skill("yinyang-zhang", 1) < 100)
  #                 return notify_fail("你阴阳掌不够娴熟，难以施展" QIAN "。\n");
  # 
  #         if (me->query_skill_prepared("strike") != "yinyang-zhang")
  #                 return notify_fail("你没有准备阴阳掌，难以施展" QIAN "。\n");
  # 
  #         if ((int)me->query("neili") < 200)
  #                 return notify_fail("你现在的真气不够，难以施展" QIAN "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         ap = me->query_skill("strike");
  #         dp = target->query_skill("dodge");
  # 
  #         msg = HIC "\n$N" HIC "一声长啸，将内力运于双掌之上，施出绝招"
  #               "「" HIW "千掌环" HIC "」，刹时间尘土漫天飞扬，$N" HIC
  #               "双掌不断地连续拍出，攻势凌厉，令人不敢大意。\n" NOR;
  #         message_sort(msg, me, target);
  # 
  #     if (random(ap) > dp / 2)
  #     {
  #         msg = HIR "结果$n" HIR "目不暇接，顿时被$N" HIR "掌"
  #                       "风所困，顿时阵脚大乱。\n" NOR;
  #                 me->add_temp("apply/attack", 100);
  #         } else
  #         {
  #                 msg = HIY "$n" HIY "看清$N" HIY "这几招的来路，但"
  #                       "内劲所至，掌风犀利，也只得小心抵挡。\n" NOR;
  #         }
  #     message_vision(msg, me, target);
  # 
  #         attack_time += 3 + random(ap / 40);
  # 
  #         if (attack_time > 6)
  #                 attack_time = 6;
  # 
  #     me->add("neili", -attack_time * 20);
  # 
  #     for (i = 0; i < attack_time; i++)
  #     {
  #         if (! me->is_fighting(target))
  #             break;
  #                 COMBAT_D->do_attack(me, target, 0, 0);
  #     }
  #         me->add_temp("apply/attack", -100);
  #     me->start_busy(1 + random(attack_time));
  # 
  #     return 1;
  # }
end
