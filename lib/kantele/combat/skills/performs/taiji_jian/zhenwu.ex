defmodule Kantele.Combat.Skills.Performs.TaijiJian.Zhenwu do
  @moduledoc """
  真武除邪「zhenwu」（对照 `kungfu/skill/taiji-jian/zhenwu.c`）

  需持剑、太极剑法>=180、真气>=200、激发 sword 为太极剑法、目标存活。
  命中判定 `ap*3/5 + random(ap) > 目标parry`：ap 由基本剑法叠加至多 5 门
  `valid_enable("sword")` 技能的加成，并对邪恶目标额外 +ap/8。命中扣目标
  气血 `ap + random(ap/3)`，并按 LPC `final()` 追加精力伤害/创伤；命中或落空
  均扣攻击方 50 真气并忙乱 2。

  差异（已核对，按本引擎语义落地）：
  - 目标死亡/命中结算在目标侧 `combat/perform-incoming`；攻击方扣内力与忙乱
    经 `combat/perform-feedback` 回传；
  - 原始 LPC 源码完整保留在文末，不丢信息。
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
  alias Kantele.Combat.Skills

  @perform_id "taiji-jian/zhenwu"
  @move_name "「真武除邪」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "taiji-jian")

    with :ok <- check_perform_known(character),
         :ok <- check_gates(character),
         {:ok, target} <- target(combat) do
      ap = effective_ap(character, target)
      damage = ap + Engine.rand(rng, div(ap, 3))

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

  # LPC:
  #   lvl = to_int(pow(combat_exp * 10, 1.0 / 3)); lvl = lvl * 4 / 5;
  #   遍历最多 5 门 valid_enable("sword") 的技能求和；
  #   improve = improve * 5 / 100 / lvl; ap = sword; ap += ap * improve;
  #   if (target->is_bad()) ap += ap / 8;
  defp effective_ap(character, target) do
    stats = character.meta.stats
    base = Stats.skill(stats, "sword")

    lvl =
      max(
        div(trunc(:math.pow(max(stats.combat_exp || 0, 0) * 10, 1.0 / 3)) * 4, 5),
        1
      )

    bonus = div(base * sword_skill_sum(stats) * 5, 100 * lvl)
    ap = base + bonus

    if bad_target?(target), do: ap + div(ap, 8), else: ap
  end

  defp sword_skill_sum(stats) do
    stats.skills
    |> Map.keys()
    |> Enum.sort()
    |> Enum.reduce_while({0, 0}, fn skill_id, {sum, count} ->
      case Skills.get(skill_id) do
        module when is_atom(module) and not is_nil(module) ->
          if sword_skill?(module) do
            next = {sum + Stats.skill(stats, skill_id), count + 1}
            if count + 1 > 4, do: {:halt, next}, else: {:cont, next}
          else
            {:cont, {sum, count}}
          end

        _ ->
          {:cont, {sum, count}}
      end
    end)
    |> elem(0)
  end

  defp sword_skill?(module) do
    Code.ensure_loaded?(module) and function_exported?(module, :valid_enable, 1) and
      module.valid_enable("sword")
  end

  # LPC is_bad(): shen < -500 || shen_type == -1
  defp bad_target?(target) do
    Map.get(target.meta.stats, :shen, 0) < -500 or
      Map.get(target.meta, :shen_type, 0) == -1
  end

  defp check_perform_known(character) do
    if Stats.perform_known?(character.meta.stats, @perform_id) do
      :ok
    else
      {:error, "你所使用的外功中没有这种功能。\n"}
    end
  end

  # LPC 门序：can_perform → target → 己方剑 → taiji-jian → neili → mapped → living(target)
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

    if Stats.skill(stats, "taiji-jian") < 180 do
      {:error, "你的太极剑法不够娴熟，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_mapped(character) do
    stats = character.meta.stats

    if Stats.mapped(stats, "sword") != "taiji-jian" do
      {:error, "你没有激发太极剑法，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_resources(character) do
    vitals = character.meta.vitals

    if vitals.neili < 200 do
      {:error, "你现在真气不够，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  # LPC: weapon->query("skill_type") != "sword"
  defp check_weapon(character) do
    case Combat.weapon(character.meta.combat) do
      %{skill_type: "sword"} -> :ok
      _ -> {:error, "你使用的武器不对，难以施展#{@move_name}。\n"}
    end
  end

  defp apply_effect(conn, character, target) do
    # LPC: msg = HIY "$N跨前一步，平平挥出一剑，横扫$n而去，毫无半点花巧可言。\n"
    # 内力与忙乱由目标侧按命中/落空经 perform-feedback 回传。
    conn =
      Broadcast.publish(
        conn,
        "$N跨前一步，平平挥出一剑，横扫$n而去，毫无半点花巧可言。\n",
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
      [] -> {:error, "#{@move_name}只能对战斗中的对手使用。\n"}
    end
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    if character.meta.combat.dead do
      # LPC: if (! living(target))
      Broadcast.publish(conn, "对方都已经这样了，用不着这么费力吧？\n",
        n1: attacker.name,
        n2: character.name
      )
    else
      do_resolve_incoming(conn, character, attacker, data)
    end
  end

  defp do_resolve_incoming(conn, character, attacker, data) do
    stats = character.meta.stats
    ap = Map.get(data, :ap, 0)
    damage = Map.get(data, :damage, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    dp = Stats.skill(stats, "parry")
    bindings = [n1: attacker.name, n2: character.name]
    vitals = character.meta.vitals

    # LPC: me->add("neili", -50); me->start_busy(2);（命中/落空均执行）
    Performs.feedback(attacker, 50, 2)

    # LPC: if (ap * 3 / 5 + random(ap) > dp)
    if div(ap * 3, 5) + Engine.rand(rng, ap) > dp do
      vitals =
        vitals
        |> Vitals.damage(:jing, div(damage, 4))
        |> Vitals.wound(:jing, div(damage, 8))
        |> Vitals.damage(:qi, damage)

      # LPC final() 返回两部分消息（C 源为两个独立字符串字面量，故此处保持两段）：
      # "结果$n却丝毫未把这招放在眼里，随手应了一招，却见$N剑势\n忽然一变，..."
      # "$n顿时惊慌失措，被$P这一剑击中要害，鲜血崩流，惨不忍睹！\n"
      msg =
        Enum.join(
          [
            "结果$n却丝毫未把这招放在眼里，随手应了一招，却见$N剑势\n" <>
              "忽然一变，气象万千，变幻无穷，极具王者风范！\n",
            "$n顿时惊慌失措，被$P这一剑击中要害，鲜血崩流，惨不忍睹！\n"
          ],
          ""
        )

      character = %{character | meta: %{character.meta | vitals: vitals}}

      conn
      |> Broadcast.publish(Messages.interpolate(msg, bindings))
      |> put_character(character)
    else
      conn
      |> Broadcast.publish(
        Messages.interpolate(
          "可是$n看透$P招后更有杀着，镇定逾恒，全神应对自如。\n",
          bindings
        )
      )
    end
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息）=====
  # #include <ansi.h>
  # #include <combat.h>
  #
  # #define ZHENWU "「" HIY "真武除邪" NOR "」"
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
  #         float improve;
  #         int lvl, m, n;
  #         string martial;
  #         string *ks;
  #         martial = "sword";
  #
  #         if (userp(me) && ! me->query("can_perform/taiji-jian/zhenwu"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  #
  #         if (! target) target = offensive_target(me);
  #
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(ZHENWU "只能对战斗中的对手使用。\n");
  #
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             (string)weapon->query("skill_type") != "sword")
  #                 return notify_fail("你使用的武器不对，难以施展" ZHENWU "。\n");
  #
  #         if ((int)me->query_skill("taiji-jian", 1) < 180)
  #                 return notify_fail("你的太极剑法不够娴熟，难以施展" ZHENWU "。\n");
  #
  #         if (me->query("neili") < 200)
  #                 return notify_fail("你现在真气不够，难以施展" ZHENWU "。\n");
  #
  #         if (me->query_skill_mapped("sword") != "taiji-jian")
  #                 return notify_fail("你没有激发太极剑法，难以施展" ZHENWU "。\n");
  #
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  #
  #         msg = HIY "$N" HIY "跨前一步，平平挥出一剑，横扫$n" HIY "而去，毫"
  #               "无半点花巧可言。\n" NOR;
  #
  #         lvl = to_int(pow(to_float(me->query("combat_exp") * 10), 1.0 / 3));
  #         lvl = lvl * 4 / 5;
  #         ks = keys(me->query_skills(martial));
  #         improve = 0;
  #         n = 0;
  #         //最多给予5个技能的加成
  #         for (m = 0; m < sizeof(ks); m++)
  #         {
  #             if (SKILL_D(ks[m])->valid_enable(martial))
  #             {
  #                 n += 1;
  #                 improve += (int)me->query_skill(ks[m], 1);
  #                 if (n > 4 )
  #                     break;
  #             }
  #         }
  #
  #         improve = improve * 5 / 100 / lvl;
  #
  #         me->add("neili", -50);
  #         ap = me->query_skill("sword");
  #         dp = target->query_skill("parry");
  #         ap += ap * improve;
  #         if (target->is_bad()) ap += ap / 8;
  #
  #         me->start_busy(2);
  #         if (ap * 3 / 5 + random(ap) > dp)
  #         {
  #                 damage = ap + random(ap / 3);
  #                 msg += COMBAT_D->do_damage(me, target, WEAPON_ATTACK, damage, 85,
  #                                            (: final, me, target, damage :));
  #         } else
  #         {
  #                 msg += HIC "可是$n" HIC "看透$P" HIC "招后更有杀着，镇"
  #                        "定逾恒，全神应对自如。\n" NOR;
  #         }
  #         message_combatd(msg, me, target);
  #
  #         return 1;
  # }
  #
  # string final(object me, object target, int damage)
  # {
  #         target->receive_damage("jing", damage / 4, me);
  #         target->receive_wound("jing", damage / 8, me);
  #         return  HIY "结果$n" HIY "却丝毫未把这招放在眼里，随手应了一招，却见$N"
  #                 HIY "剑势\n忽然一变，气象万千，变幻无穷，极具王者风范！\n" NOR +
  #                 HIR "$n" HIR "顿时惊慌失措，被$P" HIR "这一剑击中要害，鲜血崩流"
  #                 "，惨不忍睹！\n" NOR;
  # }
end
