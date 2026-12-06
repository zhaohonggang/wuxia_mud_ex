defmodule Kantele.Combat.Skills.Performs.XueshanDao.Kai do
  @moduledoc """
  perform「冰河开封」（source xueshan-dao/kai.c，inherit F_SSERVER）

  门槛（按 .c 顺序）：已知此招 → 目标为战斗中的对手 → 手持刀 →
  基本内功>=100 → 雪山刀法>=80 → 激发 blade 为雪山刀法 → 真气>=150 →
  目标存活。攻击方不预扣真气/忙乱；命中与失手分别由目标侧回执
  100 真气 / 忙乱 2 或 50 真气 / 忙乱 3，与 LPC 分支内 `add` /
  `start_busy` 一一对应。

  命中式严格按 `ap / 2 + random(ap) > dp`（ap=blade，dp=parry），
  伤害 `ap / 2 + random(ap / 2)`；`do_damage(..., 35, ...)` 折算为
  qi 伤害 + 35% 创伤。起手文案与命中/失手文案分别在攻击方、目标侧
  发布，覆盖 LPC 单次 `message_combatd` 的完整内容。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Broadcast
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Messages
  alias Kantele.Combat.Performs

  @perform_id "xueshan-dao/kai"
  @move_name "「冰河开封」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "xueshan-dao")
    ap = Stats.skill(stats, "blade")

    with :ok <- check_perform_known(character),
         {:ok, target} <- target(combat),
         {:ok, weapon} <- weapon(combat),
         :ok <- check_levels(stats),
         :ok <- check_mapped(stats),
         :ok <- check_resources(character),
         :ok <- check_target_alive(target) do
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

      apply_effect(conn, character, target, Map.get(weapon, :name))
    else
      {:error, message} ->
        conn
        |> render(CommandView, "text", %{text: message})
        |> assign(:prompt, false)
    end
  end

  # LPC: if (userp(me) && ! me->query("can_perform/xueshan-dao/kai"))
  defp check_perform_known(character) do
    if Stats.perform_known?(character.meta.stats, @perform_id) do
      :ok
    else
      {:error, "你所使用的外功中没有这种功能。\n"}
    end
  end

  # LPC: me->clean_up_enemy(); target = me->select_opponent();
  #      if (! target || ! me->is_fighting(target))
  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "#{@move_name}只能对战斗中的对手使用。\n"}
    end
  end

  # LPC: ! objectp(weapon = me->query_temp("weapon")) ||
  #      (string)weapon->query("skill_type") != "blade"
  defp weapon(combat) do
    case Combat.weapon(combat) do
      %{skill_type: "blade"} = weapon -> {:ok, weapon}
      _ -> {:error, "你使用的武器不对，难以施展#{@move_name}。\n"}
    end
  end

  # LPC: force < 100 / xueshan-dao < 80
  defp check_levels(stats) do
    cond do
      Stats.skill(stats, "force") < 100 ->
        {:error, "你的内功火候不够，难以施展#{@move_name}。\n"}

      Stats.skill(stats, "xueshan-dao") < 80 ->
        {:error, "你的雪山刀法还不到家，难以施展#{@move_name}。\n"}

      true ->
        :ok
    end
  end

  # LPC: me->query_skill_mapped("blade") != "xueshan-dao"
  defp check_mapped(stats) do
    if Stats.mapped(stats, "blade") == "xueshan-dao" do
      :ok
    else
      {:error, "你没有激发雪山刀法，难以施展#{@move_name}。\n"}
    end
  end

  # LPC: me->query("neili") < 150
  defp check_resources(character) do
    if character.meta.vitals.neili < 150 do
      {:error, "你的真气不够，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  # LPC: if (! living(target)) return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  defp check_target_alive(target) do
    if dead?(target) do
      {:error, "对方都已经这样了，用不着这么费力吧？\n"}
    else
      :ok
    end
  end

  defp dead?(%{meta: %{combat: %{dead: dead}}}), do: dead == true
  defp dead?(_), do: false

  # LPC: msg = HIW "只见$N" HIW "手中的" + weapon->name() + HIW
  #              "豪光绽放，嗡嗡作响，刀锋顿时迸出一道寒芒向$n" HIW "砍落！\n" NOR;
  defp apply_effect(conn, character, target, weapon_name) do
    conn
    |> Broadcast.publish(
      "只见$N手中的" <>
        weapon_name <> "豪光绽放，嗡嗡作响，刀锋顿时迸出一道寒芒向$n砍落！\n",
      n1: character.name,
      n2: target.name
    )
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    if dead?(character), do: conn, else: do_resolve_incoming(conn, character, attacker, data)
  end

  defp do_resolve_incoming(conn, character, attacker, data) do
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    dp = Stats.skill(character.meta.stats, "parry")

    # LPC: ap = me->query_skill("blade"); dp = target->query_skill("parry");
    #      if (ap / 2 + random(ap) > dp)
    hit = div(ap, 2) + Engine.rand(rng, ap) > dp

    {vitals, {neili_cost, busy}, msg} =
      if hit do
        # LPC: damage = ap / 2 + random(ap / 2);
        #      me->add("neili", -100); me->start_busy(2);
        damage = div(ap, 2) + Engine.rand(rng, div(ap, 2))

        vitals =
          character.meta.vitals
          |> Vitals.damage(:qi, damage)
          |> Vitals.wound(:qi, div(damage * 35, 100))

        {vitals, {100, 2}, "$n招架不及，顿时被$N凌厉的刀芒划中要害，鲜血狂溅而出！\n"}
      else
        # LPC: me->add("neili", -50); me->start_busy(3);
        {character.meta.vitals, {50, 3}, "可是$p凝神聚气，护住门户，$P刀芒虽然凌厉，始终奈何不得。\n"}
      end

    character = %{character | meta: %{character.meta | vitals: vitals}}

    Performs.feedback(attacker, neili_cost, busy)

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define KAI "「" HIW "冰河开封" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #     object weapon;
  #     int damage;
  #     string msg;
  #         int ap, dp;
  # 
  #         if (userp(me) && ! me->query("can_perform/xueshan-dao/kai"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target)
  #         {
  #                 me->clean_up_enemy();
  #                 target = me->select_opponent();
  #         }
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(KAI "只能对战斗中的对手使用。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             (string)weapon->query("skill_type") != "blade")
  #                 return notify_fail("你使用的武器不对，难以施展" KAI "。\n");
  # 
  #         if ((int)me->query_skill("force") < 100)
  #                 return notify_fail("你的内功火候不够，难以施展" KAI "。\n");
  # 
  #         if ((int)me->query_skill("xueshan-dao", 1) < 80)
  #                 return notify_fail("你的雪山刀法还不到家，难以施展" KAI "。\n");
  # 
  #         if (me->query_skill_mapped("blade") != "xueshan-dao")
  #                 return notify_fail("你没有激发雪山刀法，难以施展" KAI "。\n");
  # 
  #         if ((int)me->query("neili") < 150)
  #                 return notify_fail("你的真气不够，难以施展" KAI "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #     msg = HIW "只见$N" HIW "手中的" + weapon->name() +  HIW "豪光绽放，嗡"
  #               "嗡作响，刀锋顿时迸出一道寒芒向$n" HIW "砍落！\n" NOR;
  # 
  #         ap = me->query_skill("blade");
  #         dp = target->query_skill("parry");
  # 
  #         if (ap / 2 + random(ap) > dp)
  #     {
  #         damage = ap / 2 + random(ap / 2);
  #                 me->add("neili", -100);
  #         msg += COMBAT_D->do_damage(me, target, WEAPON_ATTACK, damage, 35,
  #                                            HIR "$n" HIR "招架不及，顿时被$N" HIR
  #                                            "凌厉的刀芒划中要害，鲜血狂溅而出！\n" NOR);
  #         me->start_busy(2);
  #     } else
  #     {
  #         msg += CYN "可是$p" CYN "凝神聚气，护住门户，$P"
  #                        CYN "刀芒虽然凌厉，始终奈何不得。\n" NOR;
  #                 me->add("neili", -50);
  #         me->start_busy(3);
  #     }
  #     message_combatd(msg, me, target);
  # 
  #     return 1;
  # }
end
