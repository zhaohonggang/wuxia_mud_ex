defmodule Kantele.Combat.Skills.Performs.JiandunZhusuo.Fu do
  @moduledoc """
  缚字诀「fu」（对照 `kungfu/skill/jiandun-zhusuo/fu.c`）

  剑盾珠索缠绕技：需持鞭、剑盾珠索>=50、真气>=50、激发 whip 为剑盾珠索、
  目标未处于忙乱。命中（`random(剑盾珠索) > 目标 parry/2`）则目标忙乱
  `剑盾珠索/20 + 1` 轮，攻击方忙乱 1 轮。

  核对说明：`target->is_busy()` 取引用快照 meta 的 combat.busy（缺 meta 时按未忙
  处理）；命中/落空在目标侧结算，攻击方忙乱 1 经回执落地。LPC
  `living(target)` 在攻击方以快照拒绝，目标侧另留死亡兜底。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Combat.Broadcast
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Performs
  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.Stats

  @perform_id "jiandun-zhusuo/fu"
  @move_name "「缚字诀」"

  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    stats = character.meta.stats
    combat = character.meta.combat

    with :ok <- check_perform_known(stats),
         {:ok, target} <- check_target(combat),
         :ok <- check_target_busy(target),
         {:ok, weapon} <- check_weapon(combat),
         {:ok, level} <- check_skill_level(stats),
         :ok <- check_neili(character),
         :ok <- check_mapped(stats),
         :ok <- check_target_alive(target) do
      apply_perform(conn, character, target, level, weapon)
    else
      {:error, message} ->
        conn
        |> render(CommandView, "text", %{text: message})
        |> assign(:prompt, false)
    end
  end

  defp check_perform_known(stats) do
    if Stats.perform_known?(stats, @perform_id) do
      :ok
    else
      {:error, "你所使用的外功中没有这种功能。\n"}
    end
  end

  defp check_target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "#{@move_name}只能对战斗中的对手使用。\n"}
    end
  end

  # LPC: if (target->is_busy())
  #          return notify_fail(target->name() + "目前正自顾不暇，放胆攻击吧。\n");
  defp check_target_busy(target) do
    if busy?(target) do
      {:error, "#{Map.get(target, :name)}目前正自顾不暇，放胆攻击吧。\n"}
    else
      :ok
    end
  end

  defp busy?(%{meta: %{combat: %{busy: busy}}}), do: busy > 0
  defp busy?(_), do: false

  defp check_weapon(combat) do
    weapon = Combat.weapon(combat)

    if weapon && Map.get(weapon, :skill_type) == "whip" do
      {:ok, weapon}
    else
      {:error, "你的武器不对，难以施展#{@move_name}。\n"}
    end
  end

  defp check_skill_level(stats) do
    level = Stats.skill(stats, "jiandun-zhusuo")

    if level < 50 do
      {:error, "你的剑盾珠索级别不够，难以施展#{@move_name}。\n"}
    else
      {:ok, level}
    end
  end

  defp check_neili(character) do
    if character.meta.vitals.neili < 50 do
      {:error, "你现在真气不够，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_mapped(stats) do
    if Stats.mapped(stats, "whip") == "jiandun-zhusuo" do
      :ok
    else
      {:error, "你没有激发剑盾珠索，难以施展#{@move_name}。\n"}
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

  defp apply_perform(conn, character, target, level, weapon) do
    weapon_name = Map.get(weapon, :name, "")

    conn =
      Broadcast.publish(
        conn,
        "$N右手一扬，手中" <> weapon_name <> "顿时回旋飞舞而至，迂回盘绕向$n！\n",
        n1: character.name,
        n2: target.name
      )

    send(target.pid, %Event{
      from_pid: self(),
      topic: "combat/perform-incoming",
      data: %{
        attacker: ref(character),
        perform_id: @perform_id,
        level: level,
        weapon_name: weapon_name,
        rng: &:rand.uniform/1
      }
    })

    conn
    |> assign(:prompt, false)
  end

  @doc false
  def resolve_incoming(conn, character, attacker, data) do
    if dead?(character) do
      conn
    else
      do_resolve_incoming(conn, character, attacker, data)
    end
  end

  defp do_resolve_incoming(conn, character, attacker, data) do
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    weapon_name = Map.get(data, :weapon_name, "")
    level = Map.get(data, :level, 0)
    bindings = [n1: attacker.name, n2: character.name]

    # LPC: me->start_busy(1);
    Performs.feedback(attacker, 0, 1)

    # LPC: random(me->query_skill("jiandun-zhusuo", 1)) > target->query_skill("parry", 1) / 2
    if Engine.rand(rng, max(level, 1)) > div(Stats.skill(stats, "parry"), 2) do
      # LPC: target->start_busy(me->query_skill("jiandun-zhusuo") / 20 + 1);
      combat = Combat.start_busy(character.meta.combat, div(level, 20) + 1)

      conn =
        Broadcast.publish(
          conn,
          "$n只觉全身一紧，已被" <> weapon_name <> "牢牢缚住，动弹不得！\n",
          bindings
        )

      put_character(conn, put_combat(character, combat))
    else
      Broadcast.publish(conn, "可是$p看破了$P的企图，斜跳躲闪开来。\n", bindings)
    end
  end

  defp put_combat(character, combat),
    do: %{character | meta: Map.put(character.meta, :combat, combat)}

  defp ref(character),
    do: %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}

  @doc "声明式规格（用于 prepare_skill 门槛校验）"
  def spec() do
    %Kantele.Combat.Performs.Spec{
      id: "jiandun-zhusuo/fu",
      kind: :perform,
      gates: [],
      costs: %{},
      effects: [],
      busy: 0
    }
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # #include <ansi.h>
  # 
  # #define FU "「" HIW "缚字诀" NOR "」"
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         object weapon;
  #         string msg;
  # 
  #         if (userp(me) && ! me->query("can_perform/jiandun-zhusuo/fu"))
  #                 return notify_fail("你所使用的外功中没有这种功能。\n");
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail(FU "只能对战斗中的对手使用。\n");
  # 
  #         if (target->is_busy())
  #                 return notify_fail(target->name() + "目前正自顾不暇，放胆攻击吧。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("weapon")) ||
  #             weapon->query("skill_type") != "whip")
  #                 return notify_fail("你的武器不对，难以施展" FU "。\n");
  # 
  #         if (me->query_skill("jiandun-zhusuo", 1) < 50)
  #                 return notify_fail("你的剑盾珠索级别不够，难以施展" FU "。\n");
  # 
  #         if (me->query("neili") < 50)
  #                 return notify_fail("你现在真气不够，难以施展" FU "。\n");
  # 
  #         if (me->query_skill_mapped("whip") != "jiandun-zhusuo")
  #                 return notify_fail("你没有激发剑盾珠索，难以施展" FU "。\n");
  # 
  #         if (! living(target))
  #                 return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         msg = HIW "$N" HIW "右手一扬，手中" + weapon->name() +
  #               HIW "顿时回旋飞舞而至，迂回盘绕向$n" HIW "！\n";
  # 
  #         me->start_busy(1);
  # 
  #         if (random((int)me->query_skill("jiandun-zhusuo", 1)) > (int)target->query_skill("parry", 1) / 2)
  #         {
  #                 msg += HIR "$n" HIR "只觉全身一紧，已被" + weapon->name() +
  #                        HIR "牢牢缚住，动弹不得！\n" NOR;
  #                 target->start_busy((int)me->query_skill("jiandun-zhusuo") / 20 + 1);
  #         } else
  #         {
  #                 msg += CYN "可是$p" CYN "看破了$P"
  #                        CYN "的企图，斜跳躲闪开来。\n" NOR;
  #         }
  #         message_combatd(msg, me, target);
  # 
  #         return 1;
  # }
end
