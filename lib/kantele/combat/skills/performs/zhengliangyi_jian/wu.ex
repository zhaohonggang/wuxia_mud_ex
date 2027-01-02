defmodule Kantele.Combat.Skills.Performs.ZhengliangyiJian.Wu do
  @moduledoc """
  perform「无声无色」（source zhengliangyi-jian/wu.c，由 translate_perform.py 生成，inherit F_SSERVER）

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

  @perform_id "zhengliangyi-jian/wu"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "zhengliangyi-jian")
    ap = Stats.skill(stats, "sword")
    dp = Stats.skill(stats, "parry")

    with :ok <- check_perform_known(character),
         {:ok, target} <- target(combat),
         :ok <- check_target(character, target),
         :ok <- check_gates(character) do
      send(target.pid, %Event{
        from_pid: self(),
        topic: "combat/perform-incoming",
        data: %{
          attacker: ref(character),
          perform_id: @perform_id,
          level: lvl,
          skill: lvl,
          ap: ap,
          dp: dp,
          rng: rng
        }
      })

      # LPC: me->want_kill(target);
      combat = Combat.want_kill(combat, target.id)
      character = %{character | meta: Map.put(character.meta, :combat, combat)}
      conn = put_character(conn, character)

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

  # LPC: if (target == me) return notify_fail("你打算攻击自己？\n");
  defp check_target(character, target) do
    if target.id == character.id do
      {:error, "你打算攻击自己？\n"}
    else
      :ok
    end
  end

  # 核对说明 门槛由提取器机械生成，文案/查法需按原始源码核对
  defp check_gates(character) do
    with :ok <- check_room(character),
         :ok <- check_levels(character),
         :ok <- check_mapped(character),
         :ok <- check_resources(character),
         :ok <- check_weapon(character),
         :ok <- check_other(character) do
      :ok
    end
  end

  # LPC: no_fight / skybook 房间禁止动手（两处文案相同）。
  defp check_room(character) do
    room = Map.get(character, :room, %{})

    cond do
      Map.get(room, :no_fight) -> {:error, "在这里不能攻击他人。\n"}
      Map.get(room, :skybook) -> {:error, "在这里不能攻击他人。\n"}
      true -> :ok
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "zhengliangyi-jian") < 160 ->
        {:error, "你的正两仪剑法不够娴熟，难以施展「无声无色」。\n"}

      Stats.skill(stats, "dodge") < 220 ->
        {:error, "你的轻功火候不足，难以施展「无声无色」。\n"}

      Stats.query_dex(stats) < 45 ->
        {:error, "你现在身法太差，难以施展「无声无色」。\n"}

      true ->
        :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "sword") != "zhengliangyi-jian" ->
        {:error, "你没有激发正两仪剑法，难以施展「无声无色」。\n"}

      true ->
        :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 200 -> {:error, "你现在真气不够，难以施展「无声无色」。\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) == nil -> {:error, "你使用的武器不对，无法施展「无声无色」。\n"}
      true -> :ok
    end
  end

  # LPC: die_guard / competitor / !living(target) 目标状态门槛。
  defp check_other(character) do
    cond do
      Map.get(character.meta, :die_guard) -> {:error, "对方正被官府保护着呢，还是别去招惹。\n"}
      Map.get(character.meta, :competitor) -> {:error, "比武的时候最好是正大光明的较量。\n"}
      Map.get(character.meta, :dead) -> {:error, "对方都已经这样了，用不着这么费力吧？\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character, target) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 200}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 2)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}

    # LPC: msg = HIW "$N" HIW "一声阴笑，突然使出一招「无声无色」，疾向$n" HIW "背后刺去。\n" NOR;
    conn =
      Broadcast.publish(conn, "$N一声阴笑，突然使出一招「无声无色」，疾向$n背后刺去。\n",
        n1: character.name,
        n2: target.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「无声无色」只能对对手使用。\n"}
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
    stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    dp = Stats.skill(stats, "parry")
    hit = div(ap, 2) + Engine.rand(rng, max(ap, 1)) > dp

    vitals =
      if hit do
        Vitals.damage(character.meta.vitals, :qi, max(div(ap, 2), 1))
      else
        character.meta.vitals
      end

    character = %{character | meta: %{character.meta | vitals: vitals}}

    character =
      if Combat.is_killing?(character.meta.combat, attacker.id) do
        character
      else
        combat = Combat.kill_ob(character.meta.combat, ref(attacker))
        %{character | meta: Map.put(character.meta, :combat, combat)}
      end

    Performs.feedback(attacker, 200, 2)

    # LPC else: HIC "可是$p" HIC "看破了$P" HIC "的企图，飞身" "一跃而起，将$P" HIC "这招化解于无形。\n" NOR;
    msg =
      if hit do
        final_message()
      else
        "可是$p看破了$P的企图，飞身一跃而起，将$P这招化解于无形。\n"
      end

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # LPC final(): `weapon->name()` 两侧为独立字面量，故拆为三段。
  defp final_message do
    intro = "结果$n并没有察觉$N的杀意，丝毫没把这一招放在心上，只是身子略微的向前一倾。\n"
    mid = "霎时只见$N招数一紧，顿时只听“嗤啦”一声破空之响，一声惨嚎，"
    outro = "剑身已透背而入。\n"
    intro <> mid <> outro
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-200"}], "assign_refs": [{"ap", "sword"}, {"dp", "parry"}], "busy_lines": ["me->start_busy(2);"], "level_gates": [{"dodge", "220"}, {"zhengliangyi-jian", "160"}], "map_gates": [{"sword", "zhengliangyi-jian"}], "remote_damage": true, "resource_gates": [{"neili", "200"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define WU "「" HIW "无声无色" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # string final(object me, object target, int damage);
  # 
  # int perform(object me, object target)
  # {
  #         object weapon;
  #         string msg;
  #         int ap, dp;
  #         int damage;
  # 
  #         if (userp(me) && ! me->query("can_perform/zhengliangyi-jian/wu"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target)
  #         {
  #                 me->clean_up_enemy();
  #                 target = me->select_opponent();
  #         }
  # 
  #         if (environment(me)->query("no_fight"))
  #                 return notify_fail("在这里不能攻击他人。\n");
  # 
  #         // 执行天书任务的特殊房间防止龙吟中断剧情。
  #         if (environment(me)->query("skybook"))
  #                 return notify_fail("在这里不能攻击他人。\n");
  # 
  #         if (! target || ! target->is_character()
  #            || target->query("not_living"))
  #                 return notify_fail(WU "只能对对手使用。\n");
  # 
  #         if (target == me)
  #                 return notify_fail("你打算攻击自己？\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon"))
  #            || (string)weapon->query("skill_type") != "sword")
  #                 return notify_fail("你使用的武器不对，无法施展" WU "。\n");
  # 
  #         if ((int)me->query_skill("zhengliangyi-jian", 1) < 160)
  #                 return notify_fail("你的正两仪剑法不够娴熟，难以施展" WU "。\n");
  # 
  #         if ((int)me->query_skill("dodge") < 220)
  #                 return notify_fail("你的轻功火候不足，难以施展" WU "。\n");
  # 
  #         if (me->query_dex() < 45)
  #                 return notify_fail("你现在身法太差，难以施展" WU "。\n");
  # 
  #         if (me->query("neili") < 200)
  #                 return notify_fail("你现在真气不够，难以施展" WU "。\n");
  # 
  #         if (me->query_skill_mapped("sword") != "zhengliangyi-jian") 
  #                 return notify_fail("你没有激发正两仪剑法，难以施展" WU "。\n");
  # 
  #         if ((int)target->query_condition("die_guard"))
  #                 return notify_fail("对方正被官府保护着呢，还是别去招惹。\n");
  # 
  #         if (target->query_competitor())
  #                 return notify_fail("比武的时候最好是正大光明的较量。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIW "$N" HIW "一声阴笑，突然使出一招「无声无色」，疾向$n"
  #               HIW "背后刺去。\n" NOR;
  # 
  #         me->add("neili", -200);
  #         ap = me->query_skill("sword");
  #         dp = target->query_skill("parry");
  # 
  #         me->start_busy(2);
  #         if (ap / 2 + random(ap) > dp)
  #         {
  #                 damage = ap * 2 / 3 + random(ap / 3);
  #                 msg += COMBAT_D->do_damage(me, target, WEAPON_ATTACK, damage, 30,
  #                                            (: final, me, target, damage :));
  #         } else
  #         {
  #                 msg += HIC "可是$p" HIC "看破了$P" HIC "的企图，飞身"
  #                        "一跃而起，将$P" HIC "这招化解于无形。\n" NOR;
  #         }
  #         message_combatd(msg, me, target);
  #         me->want_kill(target);
  # 
  #         if (! target->is_killing(me))
  #                 target->kill_ob(me);
  #         return 1;
  # }
  # 
  # string final(object me, object target, int damage)
  # {
  #         object weapon;
  #         weapon = me->query_temp("weapon");
  # 
  #         return  HIW "结果$n" HIW "并没有察觉$N" HIW "的杀意，丝毫没把"
  #                 "这一招放在心上，只\n是身子略微的向前一倾。\n" NOR +
  #                 HIR "霎时只见$N" HIR "招数一紧，顿时只听“嗤啦”一声"
  #                 "破空之响，$n" HIR "\n一声惨嚎，" + weapon->name() +
  #                 HIR "剑身已透背而入。\n" NOR;
  # }
end
