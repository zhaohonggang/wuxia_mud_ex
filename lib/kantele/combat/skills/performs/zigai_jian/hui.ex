defmodule Kantele.Combat.Skills.Performs.ZigaiJian.Hui do
  @moduledoc """
  perform「紫盖回翔」（source zigai-jian/hui.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "zigai-jian/hui"
  @move_name "「紫盖回翔」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "zigai-jian")
    ap = Stats.skill(stats, "zigai-jian")
    weapon = Combat.weapon(combat)
    weapon_name = Map.get(weapon, :name, "")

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
          weapon_name: weapon_name,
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
      Stats.skill(stats, "zigai-jian") < 120 -> {:error, "你紫盖剑法不够娴熟，难以施展#{@move_name}。\n"}
      Stats.skill(stats, "force") < 150 -> {:error, "你的内功火候不够，难以施展#{@move_name}。\n"}
      Stats.skill(stats, "dodge") < 120 -> {:error, "你的轻功火候不够，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "sword") != "zigai-jian" -> {:error, "你没有激发紫盖剑法，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 150 -> {:error, "你现在的真气不够，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) == nil -> {:error, "你所使用的武器不对，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # LPC: msg = HIY "\n$N" HIY "撤剑转身向后一纵，似欲逃走，$n" HIY "乘机挺"
    #           "剑上前，" HIY "眼见$n" HIY "即\n将得手，不料$N" HIY "凌空"
    #           "回身反刺，" + wn + HIY "直指$n" HIY "。" NOR;
    weapon = Combat.weapon(character.meta.combat)
    weapon_name = Map.get(weapon, :name, "")

    conn =
      Broadcast.publish(
        conn,
        "$N撤剑转身向后一纵，似欲逃走，$n乘机挺剑上前，眼见$n即将得手，不料$N凌空回身反刺，" <>
          weapon_name <> "直指$n。",
        n1: character.name,
        n2: target_name(character)
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target_name(character) do
    case character.meta.combat.enemies do
      [enemy | _] -> enemy.name
      [] -> ""
    end
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「紫盖回翔」只能在战斗中对对手使用。\n"}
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
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    ap = max(Map.get(data, :ap, 0), 1)
    weapon_name = Map.get(data, :weapon_name, "")
    # LPC: dp = target->query_skill("dodge", 1);
    dp = Stats.skill(stats, "dodge")
    hit = div(ap, 2) + Engine.rand(rng, ap) > dp
    bindings = [n1: attacker.name, n2: character.name]

    if hit do
      # LPC: damage = ap + random(ap / 2);
      #      msg = COMBAT_D->do_damage(me, target, WEAPON_ATTACK, damage, 45,
      #          HIR "$n" HIR "心中一惊，虽知中计，但" + wn +
      #          HIR "突如其来迅捷无比，已然闪" "避不及。\n" NOR);
      #      me->start_busy(2); me->add("neili", -100);
      damage = ap + Engine.rand(rng, max(div(ap, 2), 1))

      vitals =
        character.meta.vitals
        |> Vitals.damage(:qi, damage)
        |> Vitals.wound(:qi, div(damage * 45, 100))

      character = %{character | meta: %{character.meta | vitals: vitals}}

      conn =
        Broadcast.publish(
          conn,
          "$n心中一惊，虽知中计，但" <> weapon_name <> "突如其来迅捷无比，已然闪避不及。\n",
          bindings
        )

      Performs.feedback(attacker, 100, 2)
      put_character(conn, character)
    else
      # LPC: msg = CYN "然而$n" CYN "眼见" + wn + CYN "已至，但$n"
      #                 CYN "身法迅速无比，提气向后一纵，$N" CYN "扑了"
      #                 "个空。\n" NOR;
      #      me->start_busy(3); me->add("neili", -50);
      conn =
        Broadcast.publish(
          conn,
          "然而$n眼见" <> weapon_name <> "已至，但$n身法迅速无比，提气向后一纵，$N扑了个空。\n",
          bindings
        )

      Performs.feedback(attacker, 50, 3)
      conn
    end
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-100"}, {"neili", "-50"}], "assign_refs": [{"ap", "zigai-jian"}, {"dp", "dodge"}], "busy_lines": ["me->start_busy(2);", "me->start_busy(3);"], "level_gates": [{"dodge", "120"}, {"force", "150"}, {"zigai-jian", "120"}], "map_gates": [{"sword", "zigai-jian"}], "remote_damage": true, "resource_gates": [{"neili", "150"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define HUI "「" HIC "紫盖回翔" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         int damage;
  #         string msg, wn;
  #         object weapon;
  #         int ap, dp;
  # 
  #         me = this_player();
  # 
  #         if (userp(me) && ! me->query("can_perform/zigai-jian/hui"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(HUI "只能在战斗中对对手使用。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon"))
  #            || (string)weapon->query("skill_type") != "sword")
  #                 return notify_fail("你所使用的武器不对，难以施展" HUI "。\n");
  # 
  #         if ((int)me->query_skill("zigai-jian", 1) < 120)
  #                 return notify_fail("你紫盖剑法不够娴熟，难以施展" HUI "。\n");
  # 
  #         if (me->query_skill_mapped("sword") != "zigai-jian")
  #                 return notify_fail("你没有激发紫盖剑法，难以施展" HUI "。\n");
  # 
  #         if ((int)me->query_skill("force") < 150 )
  #                 return notify_fail("你的内功火候不够，难以施展" HUI "。\n");
  # 
  #         if ((int)me->query_skill("dodge") < 120)
  #                 return notify_fail("你的轻功火候不够，难以施展" HUI "。\n");
  # 
  #         if ((int)me->query("neili") < 150)
  #                 return notify_fail("你现在的真气不够，难以施展" HUI "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         wn = weapon->name();
  # 
  #         msg = HIY "\n$N" HIY "撤剑转身向后一纵，似欲逃走，$n" HIY "乘机挺"
  #               "剑上前，" HIY "眼见$n" HIY "即\n将得手，不料$N" HIY "凌空"
  #               "回身反刺，" + wn + HIY "直指$n" HIY "。" NOR;
  # 
  #         message_sort(msg, me, target);
  # 
  #         ap = me->query_skill("zigai-jian", 1);
  #         dp = target->query_skill("dodge", 1);
  # 
  #         if (ap / 2 + random(ap) > dp)
  #         {
  #              damage = ap + random(ap / 2);
  # 
  #              msg = COMBAT_D->do_damage(me, target, WEAPON_ATTACK, damage, 45,
  #                                           HIR "$n" HIR "心中一惊，虽知中计，但"
  #                                           + wn + HIR "突如其来迅捷无比，已然闪"
  #                                           "避不及。\n" NOR);
  # 
  #              me->start_busy(2);
  #              me->add("neili", -100);
  #         } else
  #         {
  #              msg = CYN "然而$n" CYN "眼见" + wn + CYN "已至，但$n"
  #                       CYN "身法迅速无比，提气向后一纵，$N" CYN "扑了"
  #                       "个空。\n" NOR;
  # 
  #              me->start_busy(3);
  #              me->add("neili", -50);
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
