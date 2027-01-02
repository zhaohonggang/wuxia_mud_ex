defmodule Kantele.Combat.Skills.Performs.BaguaZhang.Ding do
  @moduledoc """
  perform「背心钉」（source bagua-zhang/ding.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "bagua-zhang/ding"
  @move_name "「背心钉」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "bagua-zhang")
    # LPC: damage = me->query_skill("strike")；命中判定用 random(query_skill("strike"))
    ap = Stats.skill(stats, "strike")
    damage = Stats.skill(stats, "strike")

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

  # LPC 门槛顺序：空手 → force<120 → bagua-zhang<80 → mapped → prepared → neili<200
  defp check_gates(character) do
    with :ok <- check_weapon(character),
         :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_resources(character) do
      :ok
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "force") < 120 -> {:error, "你的内功修为不够，难以施展#{@move_name}。\n"}
      Stats.skill(stats, "bagua-zhang") < 80 -> {:error, "你的八卦掌不够娴熟，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "strike") != "bagua-zhang" ->
        {:error, "你没有激发八卦掌，难以施展#{@move_name}。\n"}

      Stats.prepared_perform(stats, "strike") == nil or
          String.split(Stats.prepared_perform(stats, "strike"), "/") |> hd() != "bagua-zhang" ->
        {:error, "你没有准备八卦掌，难以施展#{@move_name}。\n"}

      true ->
        :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你现在真气不够，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) != nil -> {:error, "#{@move_name}只能空手施展。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character, target) do
    # LPC: 门槛通过后先广播起手式；消耗/忙乱按命中/落空分别在 resolve_incoming 结算。
    conn =
      Broadcast.publish(
        conn,
        "$N身形一转，已飘至$n身后，陡然施出一招#{@move_name}，单手作锥，直插$n背心要穴！\n",
        n1: character.name,
        n2: target.name
      )

    conn
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「背心钉」只能对战斗中的对手使用。\n"}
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
    ap = Map.get(data, :ap, 0)
    damage = Map.get(data, :damage, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    bindings = [n1: attacker.name, n2: character.name]

    # LPC: if (random(me->query_skill("strike")) > target->query_skill("dodge") / 2)
    dp = div(Stats.skill(stats, "dodge"), 2)
    hit = Engine.rand(rng, max(ap, 1)) > dp

    if hit do
      # LPC: damage = strike; damage = damage/2 + random(damage/2);
      #      me->add("neili", -150); me->start_busy(2)
      dmg = div(damage, 2) + Engine.rand(rng, max(div(damage, 2), 1))
      vitals = Vitals.damage(character.meta.vitals, :qi, dmg)
      character = %{character | meta: %{character.meta | vitals: vitals}}
      Performs.feedback(attacker, 150, 2)

      conn
      |> Broadcast.publish(
        Messages.interpolate(
          "结果$p闪避不及，被$P这招插中，掌劲顿时透胸而过，口喷鲜血，几乎摔倒！\n",
          bindings
        )
      )
      |> put_character(character)
    else
      # LPC: me->add("neili", -50); me->start_busy(3)
      Performs.feedback(attacker, 50, 3)

      Broadcast.publish(
        conn,
        Messages.interpolate("可是$p识破了$P这一招，斜斜一跃避开。\n", bindings)
      )
    end
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-150"}, {"neili", "-50"}], "assign_refs": [{"damage", "strike"}], "busy_lines": ["me->start_busy(2);", "me->start_busy(3);"], "level_gates": [{"bagua-zhang", "80"}, {"force", "120"}], "map_gates": [{"strike", "bagua-zhang"}], "prepared_gates": [{"strike", "bagua-zhang"}], "remote_damage": true, "resource_gates": [{"neili", "200"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define DING "「" HIY "背心钉" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  # //      object weapon;
  #         int damage;
  #         string msg;
  # 
  #         if (userp(me) && ! me->query("can_perform/bagua-zhang/ding"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(DING "只能对战斗中的对手使用。\n");
  # 
  #         if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  #                 return notify_fail(DING "只能空手施展。\n");
  # 
  #         if ((int)me->query_skill("force") < 120)
  #                 return notify_fail("你的内功修为不够，难以施展" DING "。\n");
  # 
  #         if ((int)me->query_skill("bagua-zhang", 1) < 80)
  #                 return notify_fail("你的八卦掌不够娴熟，难以施展" DING "。\n");
  # 
  #         if (me->query_skill_mapped("strike") != "bagua-zhang") 
  #                 return notify_fail("你没有激发八卦掌，难以施展" DING "。\n");
  # 
  #         if (me->query_skill_prepared("strike") != "bagua-zhang") 
  #                 return notify_fail("你没有准备八卦掌，难以施展" DING "。\n");
  # 
  #         if ((int)me->query("neili") < 200)
  #                 return notify_fail("你现在真气不够，难以施展" DING "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIY "$N" HIY "身形一转，已飘至$n" HIY "身后，陡然施出一招「背心"
  #               "钉」，单手作锥，直插$n" HIY "背心要穴！\n" NOR;
  # 
  #         if (random(me->query_skill("strike")) > target->query_skill("dodge") / 2)
  #         {
  #                 me->start_busy(2);
  #                 damage = me->query_skill("strike");
  #                 damage = damage / 2 + random(damage / 2);
  #                 me->add("neili", -150);
  #                 msg += COMBAT_D->do_damage(me, target, UNARMED_ATTACK, damage, 20,
  #                                            HIR "结果$p" HIR "闪避不及，被$P" HIR
  #                                            "这招插中，掌劲顿时透胸而过，口喷鲜血"
  #                                            "，几乎摔倒！\n" NOR);
  #         } else
  #         {
  #                 me->start_busy(3);
  #                 me->add("neili", -50);
  #                 msg += CYN "可是$p" CYN "识破了$P"
  #                        CYN "这一招，斜斜一跃避开。\n" NOR;
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
