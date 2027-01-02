defmodule Kantele.Combat.Skills.Performs.ZileiJian.Feng do
  @moduledoc """
  perform「狂风式」（source zilei-jian/feng.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "zilei-jian/feng"
  @move_name "「狂风式」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "zilei-jian")
    level = Stats.skill(stats, "sword")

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
          sword: level,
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
      Stats.skill(stats, "zilei-jian") < 100 -> {:error, "你紫雷剑法不够娴熟，难以施展#{@move_name}。\n"}
      Stats.skill(stats, "dodge") < 150 -> {:error, "你的轻功修为不够，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "sword") != "zilei-jian" -> {:error, "你没有激发紫雷剑法，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你现在的真气不够，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) == nil -> {:error, "你使用的武器不对，难以施展#{@move_name}。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # LPC: msg = HIC "\n$N" HIC "将" + wn + HIC "横于胸前，内力贯于剑身，"
    #           "猛然间" + wn + HIC "如一条长龙般挥出，霎时狂沙满天，令"
    #           "人匪夷所思。" NOR;
    #      me->add("neili", -120);   // 无条件，直接在攻击方侧落账
    weapon = Combat.weapon(character.meta.combat)
    weapon_name = Map.get(weapon, :name, "")
    vitals = %{character.meta.vitals | neili: max(character.meta.vitals.neili - 120, 0)}
    character = %{character | meta: %{character.meta | vitals: vitals}}

    conn =
      Broadcast.publish(
        conn,
        "\n$N将" <> weapon_name <> "横于胸前，内力贯于剑身，猛然间" <> weapon_name <> "如一条长龙般挥出，霎时狂沙满天，令人匪夷所思。",
        n1: character.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「狂风式」只能对战斗中的对手使用。\n"}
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
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    # LPC: level = me->query_skill("sword");
    #      if (level * 2 / 3 + random(level) > target->query_skill("dodge"))
    level = max(Map.get(data, :sword, 0), 1)
    dp = Stats.skill(stats, "dodge")

    # message_combatd(msg, target, me)：命中/失手文案中 $N=目标、$n=攻击方。
    bindings = [n1: character.name, n2: attacker.name]

    if div(level * 2, 3) + Engine.rand(rng, level) > dp do
      # LPC: msg = HIY "$N" HIY "看不出$n" HIY "招式中的虚实，连忙"
      #                 "护住自己全身，一时竟无以应对！\n" NOR;
      #      target->start_busy(2 + random(level / 24));
      #      me->start_busy(random(2));
      combat =
        Combat.start_busy(character.meta.combat, 2 + Engine.rand(rng, max(div(level, 24), 1)))

      character = %{character | meta: %{character.meta | combat: combat}}

      conn =
        Broadcast.publish(
          conn,
          Messages.interpolate("$N看不出$n招式中的虚实，连忙护住自己全身，一时竟无以应对！\n", bindings)
        )

      Performs.feedback(attacker, 0, Engine.rand(rng, 2))
      put_character(conn, character)
    else
      # LPC: msg = CYN "可是$N" CYN "镇定自若，小心拆招，没有被"
      #                 "$n" NOR + CYN "招式所困。\n" NOR;
      #      me->start_busy(2);
      conn =
        Broadcast.publish(
          conn,
          Messages.interpolate(
            Enum.join(["可是$N镇定自若，小心拆招，没有被$n", "招式所困。\n"], ""),
            bindings
          )
        )

      Performs.feedback(attacker, 0, 2)
      conn
    end
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-120"}], "assign_refs": [{"level", "sword"}], "busy_lines": ["if (target->is_busy())", "target->start_busy(2 + random(level / 24));", "me->start_busy(random(2));", "me->start_busy(2);"], "level_gates": [{"dodge", "150"}, {"zilei-jian", "100"}], "map_gates": [{"sword", "zilei-jian"}], "remote_damage": false, "resource_gates": [{"neili", "200"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define FENG "「" HIW "狂风式" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         string msg, wn;
  #         object weapon;
  #         int level;
  # 
  #         if (userp(me) && ! me->query("can_perform/zilei-jian/feng"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(FENG "只能对战斗中的对手使用。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             (string)weapon->query("skill_type") != "sword")
  #         return notify_fail("你使用的武器不对，难以施展" FENG "。\n");
  # 
  #         if (target->is_busy())
  #                 return notify_fail(target->name() + "目前正自顾不暇，放胆攻击吧。\n");
  # 
  #         if ((int)me->query_skill("zilei-jian", 1) < 100)
  #                 return notify_fail("你紫雷剑法不够娴熟，难以施展" FENG "。\n");
  # 
  #         if (me->query_skill_mapped("sword") != "zilei-jian")
  #                 return notify_fail("你没有激发紫雷剑法，难以施展" FENG "。\n");
  # 
  #         if (me->query_skill("dodge") < 150)
  #                 return notify_fail("你的轻功修为不够，难以施展" FENG "。\n");
  # 
  #         if ((int)me->query("neili") < 200)
  #                 return notify_fail("你现在的真气不够，难以施展" FENG "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         wn = weapon->name();
  # 
  #         msg = HIC "\n$N" HIC "将" + wn + HIC "横于胸前，内力贯于剑身，"
  #               "猛然间" + wn + HIC "如一条长龙般挥出，霎时狂沙满天，令"
  #               "人匪夷所思。" NOR;
  # 
  #         message_sort(msg, me, target);
  # 
  #         level = me->query_skill("sword");
  # 
  #         me->add("neili", -120);
  # 
  #         if (level * 2 / 3 + random(level) > target->query_skill("dodge"))
  #         {
  #         msg = HIY "$N" HIY "看不出$n" HIY "招式中的虚实，连忙"
  #                       "护住自己全身，一时竟无以应对！\n" NOR;
  #                 target->start_busy(2 + random(level / 24));
  #                 me->start_busy(random(2));
  #     } else
  #         {
  #         msg = CYN "可是$N" CYN "镇定自若，小心拆招，没有被"
  #                       "$n" NOR + CYN "招式所困。\n" NOR;
  # 
  #                 me->start_busy(2);
  #     }
  #     message_combatd(msg, target, me);
  # 
  #     return 1;
  # }
end
