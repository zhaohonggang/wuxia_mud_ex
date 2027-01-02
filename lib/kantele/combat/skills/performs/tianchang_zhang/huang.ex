defmodule Kantele.Combat.Skills.Performs.TianchangZhang.Huang do
  @moduledoc """
  perform「huang」（source tianchang-zhang/huang.c，由 translate_perform.py 生成，inherit F_SSERVER）
  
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

  @perform_id "tianchang-zhang/huang"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "tianchang-zhang")
    skill = Stats.skill(stats, "tianchang-zhang")
    ap = div(Stats.skill(stats, "strike"), 2) + skill
    dp = 1
    damage = skill + Engine.rand(rng, div(skill, 3))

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
      Stats.skill(stats, "tianchang-zhang") < 100 -> {:error, "你的天长掌法修为有限，不能使用「地老天荒」！\n"}
      true -> :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    cond do
      Stats.mapped(stats, "strike") != "tianchang-zhang" -> {:error, "你没有激发天长掌法，无法施展「地老天荒」。\n"}
      true -> :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    cond do
      vitals.neili < 150 -> {:error, "你的真气不够，无法运用「地老天荒」！\n"}
      true -> :ok
    end
  end

  defp check_weapon(character) do
    combat = character.meta.combat

    cond do
      Combat.weapon(combat) != nil -> {:error, "必须空手才能施展「地老天荒」。\n"}
      true -> :ok
    end
  end

  defp apply_effect(conn, character) do
    # 无条件攻击方效果：消耗/Busy/Apply/暗器数量 + 前置广播
    vitals = character.meta.vitals
    vitals = %{vitals | neili: vitals.neili - 120}
    vitals = %{vitals | neili: vitals.neili - 50}
    character = %{character | meta: Map.put(character.meta, :vitals, vitals)}
    combat = character.meta.combat
    combat = Combat.start_busy(combat, 2)
    combat = Combat.start_busy(combat, 3)
    character = %{character | meta: Map.put(character.meta, :combat, combat)}

    conn =
      Broadcast.publish(conn, "$N“嚯”的一声震喝，提起掌来，只见掌心一片血红，倏的凌空拍出，一股热风登时袭向$n的胸前大穴。",
        n1: character.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「地老天荒」只能对战斗中的对手使用。\n"}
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
    damage = Map.get(data, :damage, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    dp = Stats.skill(stats, "dodge") + Stats.skill(stats, "parry")
    hit = div(ap, 2) + Engine.rand(rng, ap) > dp
    vitals = character.meta.vitals

    if hit do
      vitals = Vitals.damage(vitals, :qi, damage)
    end

    character = %{character | meta: %{character.meta | vitals: vitals}}
    Performs.feedback(attacker, 50, 3)
    msg = if hit, do: "$n一时间只觉得气血上涌，浑身如遭火焚，气息大乱，不由得吐了一口鲜血。", else: "然而$n内功深湛，丝毫不为$N的掌风所动，若无其事"
    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn
    |> Broadcast.publish(result)
    |> put_character(character)
  end

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-120"}, {"neili", "-50"}], "assign_refs": [{"ap", "strike"}, {"dp", "force"}, {"skill", "tianchang-zhang"}], "busy_lines": ["me->start_busy(2);", "me->start_busy(3);"], "map_gates": [{"strike", "tianchang-zhang"}], "remote_damage": true, "resource_gates": [{"neili", "150"}], "var_gates": [{"dp", "1"}, {"skill", "100"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # // huang.c 地老天荒
  # 
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         string msg;
  #         int skill, ap, dp, damage;
  # 
  #         if (! target)
  #         {
  #                 me->clean_up_enemy();
  #                 target = me->select_opponent();
  #         }
  # 
  #         if (! me->is_fighting(target))
  #                 return notify_fail("「地老天荒」只能对战斗中的对手使用。\n");
  # 
  #         if (me->query_temp("weapon"))
  #                 return notify_fail("必须空手才能施展「地老天荒」。\n");
  # 
  #         if (me->query_skill_mapped("strike") != "tianchang-zhang")
  #                 return notify_fail("你没有激发天长掌法，无法施展「地老天荒」。\n");
  # 
  #         skill = me->query_skill("tianchang-zhang", 1);
  # 
  #         if (skill < 100)
  #                 return notify_fail("你的天长掌法修为有限，不能使用「地老天荒」！\n");
  # 
  #         if (me->query("neili") < 150)
  #                 return notify_fail("你的真气不够，无法运用「地老天荒」！\n");
  # 
  #        if (! living(target))
  #               return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIR "$N" HIR "“嚯”的一声震喝，提起掌来，只见掌心一片血红，倏的凌空拍出，"
  #               HIR "一股热风登时袭向$n" HIR "的胸前大穴。\n" NOR;
  # 
  #         ap = me->query_skill("strike", 1) / 2 + skill;
  #         dp = target->query_skill("force");
  #         if (dp < 1) dp = 1;
  #         if (ap / 2 + random(ap) > dp)
  #         {
  #                 me->add("neili", -120);
  #                 me->start_busy(2);
  #                 damage = skill + random(skill / 3);
  #                 msg += COMBAT_D->do_damage(me, target, REMOTE_ATTACK, damage, 45,
  #                                            HIR "$n" HIR "一时间只觉得气血上涌，浑"
  #                                            "身如遭火焚，气息大乱，不由得吐了一口"
  #                                            "鲜血。\n" NOR);
  #         } else
  #         {
  #                 me->add("neili",-50);
  #                 msg += HIC "然而$n" HIC "内功深湛，丝毫不为$N"
  #                        HIC "的掌风所动，若无其事" NOR;
  #                 me->start_busy(3);
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
