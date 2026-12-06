defmodule Kantele.Combat.Skills.Performs.TanzhiShentong.Xiao do
  @moduledoc """
  perform「啸沧海」（source tanzhi-shentong/xiao.c，inherit F_SSERVER）

  门序按 LPC：已学此招 → 目标在战斗中 → 空手（主手与副手） →
  弹指神通>=200 → 经络学>=200 → 激发 `finger` 为弹指神通 →
  准备 `finger` 为弹指神通 → 最大内力>=3000 → 真气>=800 → 目标存活。

  `ap = finger`，`dp = 目标 force`；先算 `damage = ap + random(ap)`，
  再以 `ap/2 + random(ap) > dp` 判定。命中则目标受
  `jing` 伤害 `damage*4/3`、`jing` 创伤 `damage/3`，并扣目标真气
  `damage*3`（下限 0），攻击方忙乱 3；落空攻击方忙乱 4。
  本招**不扣攻击方真气**。

  核对说明：
  - 命中/落空分支都作用于目标或攻击方忙乱，故结算在目标侧
    `resolve_incoming/4` 完成，攻击方忙乱经 `combat/perform-feedback` 回执；
  - 随机顺序按 LPC：先 `random(ap)` 算 damage，再 `random(ap)` 判命中；
  - 空手门同时检查主手与副手；`living(target)` 由目标侧死亡检查兜底。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kantele.Combat.Broadcast
  alias Kantele.Character.CommandView
  alias Kantele.Character.Stats
  alias Kalevala.Event
  alias Kantele.Combat.Engine
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Messages
  alias Kantele.Combat.Performs
  alias Kantele.Combat.Skill

  @perform_id "tanzhi-shentong/xiao"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "tanzhi-shentong")
    ap = Stats.skill(stats, "finger")

    with :ok <- check_perform_known(character),
         {:ok, target} <- target(combat),
         :ok <- check_weapon(character),
         :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_prepared(character),
         :ok <- check_max_neili(character),
         :ok <- check_neili(character),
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

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "tanzhi-shentong") < 200 ->
        {:error, "你的弹指神通不够娴熟，难以施展「啸沧海」。\n"}

      Stats.skill(stats, "jingluo-xue") < 200 ->
        {:error, "你对经络学的了解不够，难以施展「啸沧海」。\n"}

      true ->
        :ok
    end
  end

  defp check_mapped(character) do
    if Stats.mapped(character.meta.stats, "finger") == "tanzhi-shentong" do
      :ok
    else
      {:error, "你没有激发弹指神通，难以施展「啸沧海」。\n"}
    end
  end

  defp check_prepared(character) do
    case Stats.prepared_perform(character.meta.stats, "finger") do
      nil ->
        {:error, "你没有准备弹指神通，难以施展「啸沧海」。\n"}

      value ->
        if String.split(value, "/") |> hd() == "tanzhi-shentong" do
          :ok
        else
          {:error, "你没有准备弹指神通，难以施展「啸沧海」。\n"}
        end
    end
  end

  defp check_max_neili(character) do
    if character.meta.vitals.max_neili < 3000 do
      {:error, "你的内力修为不足，难以施展「啸沧海」。\n"}
    else
      :ok
    end
  end

  defp check_neili(character) do
    if character.meta.vitals.neili < 800 do
      {:error, "你现在的真气不够，难以施展「啸沧海」。\n"}
    else
      :ok
    end
  end

  defp check_target_alive(target) do
    if not dead?(target) do
      :ok
    else
      {:error, "对方都已经这样了，用不着这么费力吧？\n"}
    end
  end

  defp dead?(%{meta: %{combat: %{dead: dead}}}), do: dead == true
  defp dead?(_), do: false

  # LPC: if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  defp check_weapon(character) do
    if Skill.wielding?(character) or Skill.secondary_wielding?(character) do
      {:error, "「啸沧海」只能空手施展。\n"}
    else
      :ok
    end
  end

  defp apply_effect(conn, character, target) do
    conn
    |> Broadcast.publish(
      "突然间$N指锋一转，力聚指尖“嗤”的弹出一道紫芒，直袭$n气海大穴。\n",
      n1: character.name,
      n2: target.name
    )
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「啸沧海」只能对战斗中的对手使用。\n"}
    end
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    if character.meta.combat.dead do
      conn
    else
      do_resolve_incoming(conn, character, attacker, data)
    end
  end

  defp do_resolve_incoming(conn, character, attacker, data) do
    stats = character.meta.stats
    ap = max(Map.get(data, :ap, 0), 1)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    dp = Stats.skill(stats, "force")
    bindings = [n1: attacker.name, n2: character.name]

    # LPC: damage = ap; damage += random(damage);
    damage = ap + Engine.rand(rng, ap)

    # LPC: if (ap / 2 + random(ap) > dp)
    if div(ap, 2) + Engine.rand(rng, ap) > dp do
      # LPC: target->receive_damage("jing", damage * 4 / 3, me);
      #      target->receive_wound("jing", damage / 3, me);
      #      target->add("neili", -damage * 3);
      #      if (target->query("neili") < 0) target->set("neili", 0);
      vitals =
        character.meta.vitals
        |> Vitals.damage(:jing, div(damage * 4, 3))
        |> Vitals.wound(:jing, div(damage, 3))

      vitals = %{vitals | neili: max(vitals.neili - damage * 3, 0)}
      character = %{character | meta: %{character.meta | vitals: vitals}}

      # LPC: me->start_busy(3);
      Performs.feedback(attacker, 0, 3)

      conn
      |> Broadcast.publish(
        "$n只觉$N指风袭体，随即上体一阵冰凉，顿感真气涣散几欲晕厥。\n",
        bindings
      )
      |> put_character(character)
    else
      # LPC: me->start_busy(4);
      Performs.feedback(attacker, 0, 4)

      Broadcast.publish(
        conn,
        "可是$p防守严密，紧守门户，顿时令$P的攻势化为乌有。\n",
        bindings
      )
    end
  end

  # 原始抽取事实（保留供核对）：
  #   %{"assign_refs": [{"ap", "finger"}, {"dp", "force"}], "busy_lines": ["me->start_busy(3);", "me->start_busy(4);"], "level_gates": [{"jingluo-xue", "200"}, {"tanzhi-shentong", "200"}], "map_gates": [{"finger", "tanzhi-shentong"}], "prepared_gates": [{"finger", "tanzhi-shentong"}], "remote_damage": false, "resource_gates": [{"max_neili", "3000"}, {"neili", "0"}, {"neili", "800"}], "set_flags": [{"neili", "0"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define XIAO "「" HIG "啸沧海" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  # //      object weapon;
  #         int ap, dp, damage;
  #         string msg;
  # 
  #         if (userp(me) && ! me->query("can_perform/tanzhi-shentong/xiao"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(XIAO "只能对战斗中的对手使用。\n");
  # 
  #         if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  #                 return notify_fail(XIAO "只能空手施展。\n");
  # 
  #         if ((int)me->query_skill("tanzhi-shentong", 1) < 200)
  #                 return notify_fail("你的弹指神通不够娴熟，难以施展" XIAO "。\n");
  # 
  #         if ((int)me->query_skill("jingluo-xue", 1) < 200)
  #                 return notify_fail("你对经络学的了解不够，难以施展" XIAO "。\n");
  # 
  #         if (me->query_skill_mapped("finger") != "tanzhi-shentong")
  #                 return notify_fail("你没有激发弹指神通，难以施展" XIAO "。\n");
  # 
  #         if (me->query_skill_prepared("finger") != "tanzhi-shentong")
  #                 return notify_fail("你没有准备弹指神通，难以施展" XIAO "。\n");
  # 
  #         if (me->query("max_neili") < 3000)
  #                 return notify_fail("你的内力修为不足，难以施展" XIAO "。\n");
  # 
  #         if (me->query("neili") < 800)
  #                 return notify_fail("你现在的真气不够，难以施展" XIAO "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIG "突然间$N" HIG "指锋一转，力聚指尖“嗤”的弹出一道紫芒，直袭$n"
  #               HIG "气海大穴。\n" NOR;
  # 
  #         ap = me->query_skill("finger");
  #         dp = target->query_skill("force");
  # 
  #         damage = ap;
  #         damage += random(damage);
  # 
  #         if (ap / 2 + random(ap) > dp)
  #         {
  #                 target->receive_damage("jing", damage * 4 / 3, me);
  #                 target->receive_wound("jing", damage / 3, me);
  #         target->add("neili", -damage * 3);
  # 
  #             if (target->query("neili") < 0)
  #                         target->set("neili", 0);
  # 
  #                 msg += HIR "$n" HIR "只觉$N" HIR "指风袭体，随即上体一"
  #                        "阵冰凉，顿感真气涣散几欲晕厥。\n" NOR;
  #                 me->start_busy(3);
  #         } else
  #         {
  #                 msg += CYN "可是$p" CYN "防守严密，紧守门户，顿时令$P"
  #                        CYN "的攻势化为乌有。\n" NOR;
  #                 me->start_busy(4);
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
