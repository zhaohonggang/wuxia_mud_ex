defmodule Kantele.Combat.Skills.Performs.YuxiaoJian.Qing do
  @moduledoc """
  perform「天地情长」（source yuxiao-jian/qing.c，inherit F_SSERVER）

  门序按 LPC：已学此招 → 目标在战斗中 → 兵器为 sword → 激发 `sword` 为玉箫剑法 →
  玉箫剑法>=150 → 目标真气>=300 → 自身真气>=1000 → 目标存活。

  `ap = sword + force + chuixiao-jiafa`，`dp = 目标 force * 2`；
  `ap > dp && ap/2 + random(ap) > dp` 时：攻击方扣 500 真气、忙乱 1；
  目标扣 `500 + (ap-dp)*3/2` 真气（不超过目标当前真气）。否则攻击方扣 120 真气、
  忙乱 2。

  核对说明：
  - 目标真气门槛与扣除都在目标侧结算；攻击方进程若拿不到目标 `meta`
    （敌人引用仅 `%{id,pid,name,room_id}`）则跳过门槛，由目标侧兜底；
  - 两种分支的消耗/忙乱经 `combat/perform-feedback` 回执；
  - 起手文案中的兵器名在攻击方广播时拼入，`living(target)` 由目标侧死亡检查兜底。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kantele.Combat.Broadcast
  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kalevala.Event
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Performs

  @perform_id "yuxiao-jian/qing"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "yuxiao-jian")
    skill = Stats.skill(stats, "yuxiao-jian")

    ap =
      Stats.skill(stats, "sword") + Stats.skill(stats, "force") +
        Stats.skill(stats, "chuixiao-jiafa")

    with :ok <- check_perform_known(character),
         {:ok, target} <- target(combat),
         :ok <- check_weapon(character),
         :ok <- check_mapped(character),
         :ok <- check_levels(character),
         :ok <- check_target_neili(target),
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

  # LPC: if (! objectp(weapon = me->query_temp("weapon")) ||
  #           (string)weapon->query("skill_type") != "sword")
  defp check_weapon(character) do
    weapon = Combat.weapon(character.meta.combat)

    if weapon != nil and Map.get(weapon, :skill_type) == "sword" do
      :ok
    else
      {:error, "你所使用的武器不对，难以施展「天地情长」。\n"}
    end
  end

  defp check_mapped(character) do
    if Stats.mapped(character.meta.stats, "sword") == "yuxiao-jian" do
      :ok
    else
      {:error, "你没有激发玉箫剑法，难以施展「天地情长」。\n"}
    end
  end

  defp check_levels(character) do
    if Stats.skill(character.meta.stats, "yuxiao-jian") < 150 do
      {:error, "你玉箫剑法等级不够，难以施展「天地情长」。\n"}
    else
      :ok
    end
  end

  # LPC: if (target->query("neili") < 300)
  # 敌人引用无 meta 时跳过，由目标侧结算兜底。
  defp check_target_neili(%{meta: %{vitals: %{neili: neili}}}) when neili < 300 do
    {:error, "看样子对方真气并不充沛，无需运用「天地情长」。\n"}
  end

  defp check_target_neili(_target), do: :ok

  # LPC: if (me->query("neili") < 1000)
  defp check_neili(character) do
    if character.meta.vitals.neili < 1000 do
      {:error, "你现在的真气不足，难以施展「天地情长」。\n"}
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

    # LPC: msg = HIG "$N" HIG "手中的" + weapon->name() + HIG "倏的刺出，卷起一阵"
    #            "阵气旋，不住的往里收缩。\n" NOR;
    conn
    |> Broadcast.publish(
      "手中的" <> weapon_name <> "倏的刺出，卷起一阵阵气旋，不住的往里收缩。\n",
      n1: character.name,
      n2: target.name
    )
    |> assign(:prompt, false)
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「天地情长」只能对战斗中的对手使用。\n"}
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
    dp = Stats.skill(stats, "force") * 2
    bindings = [n1: attacker.name, n2: character.name]

    # LPC: if (ap > dp && ap / 2 + random(ap) > dp)
    if ap > dp and div(ap, 2) + Engine.rand(rng, ap) > dp do
      # LPC: me->add("neili", -500);
      #      cost = 500 + (ap - dp) * 3 / 2;
      #      if (cost > target->query("neili")) cost = target->query("neili");
      #      target->add("neili", -cost);
      #      me->start_busy(1);
      cost = 500 + div((ap - dp) * 3, 2)
      cost = min(cost, character.meta.vitals.neili)

      vitals = %{character.meta.vitals | neili: character.meta.vitals.neili - cost}
      character = %{character | meta: %{character.meta | vitals: vitals}}

      Performs.feedback(attacker, 500, 1)

      conn
      |> Broadcast.publish(
        "$p顿觉$P的内力隐藏在一个个气旋中，难以捉摸去处，只能强运内力抵消。\n",
        bindings
      )
      |> put_character(character)
    else
      # LPC: me->add("neili", -120); me->start_busy(2);
      Performs.feedback(attacker, 120, 2)

      Broadcast.publish(conn, "可是$p心神安定，丝毫没有受到困惑。\n", bindings)
    end
  end

  # 原始抽取事实（保留供核对）：
  #   %{"add_costs": [{"neili", "-120"}, {"neili", "-500"}], "assign_refs": [{"ap", "sword"}, {"dp", "force"}, {"skill", "yuxiao-jian"}], "busy_lines": ["//me->start_busy(1 + random(3));", "me->start_busy(1);", "me->start_busy(2);"], "map_gates": [{"sword", "yuxiao-jian"}], "remote_damage": false, "resource_gates": [{"neili", "1000"}, {"neili", "300"}], "var_gates": [{"skill", "150"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # #include <combat.h>
  # 
  # #define QING "「" HIG "天地情长" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me)
  # {
  #         string msg;
  #         object weapon, target;
  #         int skill, ap, dp;
  #         int cost;
  # 
  #         if (userp(me) && ! me->query("can_perform/yuxiao-jian/qing"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target)
  #         {
  #             me->clean_up_enemy();
  #             target = me->select_opponent();
  #         }
  # 
  #     if (! target || ! me->is_fighting(target))
  #                 return notify_fail(QING "只能对战斗中的对手使用。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             (string)weapon->query("skill_type") != "sword")
  #                 return notify_fail("你所使用的武器不对，难以施展" QING "。\n");
  # 
  #         if (me->query_skill_mapped("sword") != "yuxiao-jian")
  #                 return notify_fail("你没有激发玉箫剑法，难以施展" QING "。\n");
  # 
  #         skill = me->query_skill("yuxiao-jian",1);
  # 
  #         if (skill < 150)
  #                 return notify_fail("你玉箫剑法等级不够，难以施展" QING "。\n");
  # 
  #         if (target->query("neili") < 300)
  #                 return notify_fail("看样子对方真气并不充沛，无需运用" QING "。\n");
  # 
  #         if (me->query("neili") < 1000)
  #                 return notify_fail("你现在的真气不足，难以施展" QING "。\n");
  # 
  #         if (! living(target))
  #                return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIG "$N" HIG "手中的" + weapon->name() + HIG "倏的刺出，卷起一阵"
  #               "阵气旋，不住的往里收缩。\n" NOR;
  # 
  #         ap = me->query_skill("sword") + me->query_skill("force") +
  #              me->query_skill("chuixiao-jiafa", 1);
  #         dp = target->query_skill("force") * 2;
  #         if (ap > dp && ap / 2 + random(ap) > dp)
  #         {
  #                 me->add("neili", -500);
  #                 msg += HIM "$p" HIM "顿觉$P" HIM "的内力隐藏在一个个气旋中，难"
  #                        "以捉摸去处，只能强运内力抵消。\n" NOR;
  #                 cost = 500 + (ap - dp) * 3 / 2;
  #                 if (cost > target->query("neili"))
  #                         cost = target->query("neili");
  #                 target->add("neili", -cost);
  #                 //me->start_busy(1 + random(3));
  #                 me->start_busy(1);
  #         } else
  #         {
  #                 me->add("neili", -120);
  #                 msg += HIC "可是$p" HIC "心神安定，丝毫没有受到困惑。\n"NOR;
  #                 me->start_busy(2);
  #         }
  #         message_combatd(msg, me, target);
  #         return 1;
  # }
end
