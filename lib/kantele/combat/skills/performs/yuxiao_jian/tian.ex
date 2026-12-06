defmodule Kantele.Combat.Skills.Performs.YuxiaoJian.Tian do
  @moduledoc """
  perform「天外清音」（source yuxiao-jian/tian.c，inherit F_SSERVER）

  门序按 LPC：已学此招 → 目标在战斗中 → 兵器为 sword → 激发 `sword` 为玉箫剑法 →
  玉箫剑法>=120 → 碧波神功>=120 → 真气>=1000 → 目标存活。

  `ap = sword`，`dp = 目标 force`（下限 1）；
  `ap/2 + random(ap) > dp` 时：攻击方扣 120 真气、忙乱 1+random(3)，
  目标受 qi 伤害 `qi_wound`（`qi_wound = sword + bibo-shengong`，再 `qi_wound/2 + random(qi_wound/2)`）；
  否则攻击方扣 50 真气、忙乱 2。

  核对说明：
  - 起手文案在攻击方广播；命中/失手文案与 qi 伤害在目标侧 `resolve_incoming/4` 结算；
  - `qi_wound` 需攻击方 sword/碧波神功等级，攻击方进程在 `run/1` 算出基数随事件下发，
    目标侧再按 LPC 公式掷随机数并扣 qi；
  - 攻击方消耗/忙乱经 `combat/perform-feedback` 回执；
  - `living(target)` 由目标侧死亡检查兜底；
  - LPC `random(n)`=0..n-1 已用 `Engine.rand/2` 对齐（同返回 0..n-1）。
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

  @perform_id "yuxiao-jian/tian"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "yuxiao-jian")
    ap = Stats.skill(stats, "sword")
    # LPC: qi_wound = sword + bibo-shengong（攻击方侧仅此处可取两技能等级）
    qi_wound = ap + Stats.skill(stats, "bibo-shengong")

    with :ok <- check_perform_known(character),
         {:ok, target} <- target(combat),
         :ok <- check_weapon(character),
         :ok <- check_mapped(character),
         :ok <- check_levels(character),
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
          qi_wound: qi_wound,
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

  # LPC: if (! objectp(weapon = me->query_temp("weapon")) ||
  #           (string)weapon->query("skill_type") != "sword")
  defp check_weapon(character) do
    weapon = Combat.weapon(character.meta.combat)

    if weapon != nil and Map.get(weapon, :skill_type) == "sword" do
      :ok
    else
      {:error, "你所使用的武器不对，难以施展「天外清音」。\n"}
    end
  end

  defp check_mapped(character) do
    if Stats.mapped(character.meta.stats, "sword") == "yuxiao-jian" do
      :ok
    else
      {:error, "你没有激发玉箫剑法，难以施展「天外清音」。\n"}
    end
  end

  defp check_levels(character) do
    stats = character.meta.stats

    cond do
      Stats.skill(stats, "yuxiao-jian") < 120 ->
        {:error, "你玉箫剑法等级不够，难以施展「天外清音」。\n"}

      Stats.skill(stats, "bibo-shengong") < 120 ->
        {:error, "你碧波神功修为不够，难以施展「天外清音」。\n"}

      true ->
        :ok
    end
  end

  # LPC: if (me->query("neili") < 1000)
  defp check_neili(character) do
    if character.meta.vitals.neili < 1000 do
      {:error, "你现在的真气不足，难以施展「天外清音」。\n"}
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

  defp apply_effect(conn, character, target) do
    weapon = Combat.weapon(character.meta.combat)
    weapon_name = if weapon, do: Map.get(weapon, :name, ""), else: ""

    # LPC: msg = HIC "$N" HIC "一声清啸，手中" + weapon->name() +
    #            HIC "剑发琴音，闪动不止，剑影如夜幕般扑向$n" HIC "。\n" NOR;
    conn
    |> Broadcast.publish(
      "一声清啸，手中" <> weapon_name <> "剑发琴音，闪动不止，剑影如夜幕般扑向$n。\n",
      n1: character.name,
      n2: target.name
    )
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「天外清音」只能对战斗中的对手使用。\n"}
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
    qi_wound_base = Map.get(data, :qi_wound, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    # LPC: dp = target->query_skill("force"); if (dp < 1) dp = 1;
    dp = max(Stats.skill(stats, "force"), 1)
    bindings = [n1: attacker.name, n2: character.name]

    # LPC: if (ap / 2 + random(ap) > dp)
    if div(ap, 2) + Engine.rand(rng, ap) > dp do
      # LPC: me->add("neili", -120);
      #      qi_wound = qi_wound / 2 + random(qi_wound / 2);
      #      do_damage(me, target, WEAPON_ATTACK, qi_wound, 66, ...);
      #      me->start_busy(1 + random(3));
      qi_wound = div(qi_wound_base, 2) + Engine.rand(rng, div(qi_wound_base, 2))

      vitals = Vitals.damage(character.meta.vitals, :qi, qi_wound)
      character = %{character | meta: %{character.meta | vitals: vitals}}

      Performs.feedback(attacker, 120, 1 + Engine.rand(rng, 3))

      conn
      |> Broadcast.publish(
        "$n顿时觉得眼前金光乱闪动，双耳嗡嗡内鸣，全身便如针扎一般！\n",
        bindings
      )
      |> put_character(character)
    else
      # LPC: me->add("neili", -50); me->start_busy(2);
      Performs.feedback(attacker, 50, 2)

      Broadcast.publish(
        conn,
        "可是$n宁心静气，随手挥洒，将$N的招数撇在一边。\n",
        bindings
      )
    end
  end

  # 原始抽取事实（保留供核对）：
  #   %{"add_costs": [{"neili", "-120"}, {"neili", "-50"}], "assign_refs": [{"ap", "sword"}, {"dp", "force"}, {"qi_wound", "sword"}, {"skill", "yuxiao-jian"}], "busy_lines": ["me->start_busy(1 + random(3));", "me->start_busy(2);"], "level_gates": [{"bibo-shengong", "120"}], "map_gates": [{"sword", "yuxiao-jian"}], "remote_damage": true, "resource_gates": [{"neili", "1000"}], "var_gates": [{"dp", "1"}, {"skill", "120"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define TIAN "「" HIC "天外清音" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me)
  # {
  #         string msg;
  #         object weapon, target;
  #         int skill, ap, dp/*, neili_wound*/, qi_wound;
  # 
  #         if (userp(me) && ! me->query("can_perform/yuxiao-jian/tian"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target)
  #         {
  #             me->clean_up_enemy();
  #             target = me->select_opponent();
  #         }
  # 
  #     if (! target || ! me->is_fighting(target))
  #                 return notify_fail(TIAN "只能对战斗中的对手使用。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             (string)weapon->query("skill_type") != "sword")
  #                 return notify_fail("你所使用的武器不对，难以施展" TIAN "。\n");
  # 
  #         if (me->query_skill_mapped("sword") != "yuxiao-jian")
  #                 return notify_fail("你没有激发玉箫剑法，难以施展" TIAN "。\n");
  # 
  #         skill = me->query_skill("yuxiao-jian", 1);
  # 
  #         if (skill < 120)
  #                 return notify_fail("你玉箫剑法等级不够，难以施展" TIAN "。\n");
  # 
  #         if ((int)me->query_skill("bibo-shengong", 1) < 120)
  #                 return notify_fail("你碧波神功修为不够，难以施展" TIAN "。\n");
  # 
  #         if (me->query("neili") < 1000)
  #                 return notify_fail("你现在的真气不足，难以施展" TIAN "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIC "$N" HIC "一声清啸，手中" + weapon->name() +
  #               HIC "剑发琴音，闪动不止，剑影如夜幕般扑向$n" HIC "。\n" NOR;
  # 
  #         ap = me->query_skill("sword");
  #         dp = target->query_skill("force");
  # 
  #         if (dp < 1) dp = 1;
  #         if (ap / 2 + random(ap) > dp)
  #         {
  #                 me->add("neili", -120);
  #                 qi_wound = (int)me->query_skill("sword") +
  #                            (int)me->query_skill("bibo-shengong", 1);
  #                 qi_wound = qi_wound / 2 + random(qi_wound / 2);
  #                 msg += COMBAT_D->do_damage(me, target, WEAPON_ATTACK, qi_wound, 66,
  #                                            HIR "$n" HIR "顿时觉得眼前金光乱闪动，双耳嗡嗡"
  #                                            "内鸣，全身便如针扎一般！\n" NOR);
  #                 me->start_busy(1 + random(3));
  #         } else
  #         {
  #                 me->add("neili", -50);
  #                 msg += CYN "可是$n" CYN "宁心静气，随手挥洒，将$N"
  #                        CYN "的招数撇在一边。\n"NOR;
  #                 me->start_busy(2);
  #         }
  #         message_combatd(msg, me, target);
  #         return 1;
  # }
end
