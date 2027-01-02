defmodule Kantele.Combat.Skills.Performs.XuanyuanArrow.Baibu do
  @moduledoc """
  perform「baibu」（source xuanyuan-arrow/baibu.c，inherit F_SSERVER）

  百步穿杨：须手持箭类暗器（amount>=3），消耗 80 内力与 1 枚箭。
  命中判定：div(ap, 2) + random(ap) > dodge + parry，其中 ap = xuanyuan-arrow 等级。
  命中后 qi 创伤 skill/3 + random(skill/3)，并施加 weapon->hit_ob 折算伤害（jiali + 120）。

  核对说明：
  - 箭类判定：inventory 中 handing 标记且 skill_type=="throwing" 的实例（对应
    `me->query_temp("handing")` + `weapon->is_arrow()`）；引擎无 per-weapon hit_ob
    回调，weapon->hit_ob(me, target, jiali+120) 折算为额外 qi 创伤。
  - `COMBAT_D->query_ahinfo()` 文案无引擎对应物，未建模（同 mantian_xing/xing）。
  - `me->reset_action()` 动作表重置未建模（全库先例同此）。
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

  @perform_id "xuanyuan-arrow/baibu"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "xuanyuan-arrow")
    ap = lvl
    arrow = handing_arrow(character)

    with :ok <- check_perform_known(character),
         :ok <- check_arrow(character, arrow, lvl),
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
          jiali: combat.jiali,
          arrow_name: arrow && arrow.name,
          rng: rng
        }
      })

      apply_effect(conn, character, arrow)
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

  defp check_arrow(character, arrow, lvl) do
    cond do
      is_nil(arrow) ->
        {:error, "你现在手中并没有拿着箭，怎么施展百步穿杨？\n"}

      arrow_amount(arrow) < 3 ->
        {:error, "至少要有三支箭你才能施展百步穿杨。\n"}

      Stats.skill(character.meta.stats, "xuanyuan-arrow") < 100 ->
        {:error, "你的轩辕箭法不够娴熟，不会使用百步穿杨。\n"}

      character.meta.vitals.neili < 100 ->
        {:error, "你内力不够了。\n"}

      true ->
        :ok
    end
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "百步穿杨只能在战斗中对对手使用。\n"}
    end
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end

  defp apply_effect(conn, character, arrow) do
    # LPC: me->add("neili", -80); weapon->add_amount(-1);
    vitals = character.meta.vitals
    vitals = %{vitals | neili: max(vitals.neili - 80, 0)}
    character = %{character | meta: %{character.meta | vitals: vitals}}
    character = consume_arrow(character, arrow)

    combat = character.meta.combat
    combat = Combat.start_busy(combat, 2)
    character = %{character | meta: %{character.meta | combat: combat}}

    arrow_name = (arrow && arrow.name) || ""

    conn =
      Broadcast.publish(
        conn,
        "突然间，$N几个筋斗倒翻而去，已在$n数丈之外。$n正待追击，$N忽然转身，好一个「百步穿杨」！\n说时迟，那时快，" <>
          arrow_name <> "已带着破空之声，直射$n面门！",
        n1: character.name
      )

    conn
    |> put_character(character)
    |> assign(:prompt, false)
  end

  # 手持箭：inventory 中 handing 标记且 skill_type=="throwing" 的实例
  # （对应 LPC `me->query_temp("handing")` + `weapon->is_arrow()`）
  defp handing_arrow(character) do
    Enum.find(character.inventory, fn item ->
      is_map(item.meta) and
        Map.get(item.meta, :handing) and
        Map.get(item.meta, :skill_type) == "throwing"
    end)
  end

  defp arrow_amount(arrow), do: Map.get(arrow.meta, :amount) || 1

  # LPC: weapon->add_amount(-1)；数量归零则移除该实例。
  defp consume_arrow(character, arrow) do
    if arrow do
      inventory =
        character.inventory
        |> Enum.map(fn item ->
          if item == arrow do
            left = (Map.get(item.meta, :amount) || 1) - 1
            if left >= 1, do: %{item | meta: Map.put(item.meta, :amount, left)}, else: nil
          else
            item
          end
        end)
        |> Enum.reject(&is_nil/1)

      %{character | inventory: inventory}
    else
      character
    end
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
    _stats = character.meta.stats
    level = Map.get(data, :level, 0)
    skill = Map.get(data, :skill, 0)
    ap = Map.get(data, :ap, 0)
    jiali = Map.get(data, :jiali, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    stats = character.meta.stats
    dp = Stats.skill(stats, "dodge") + Stats.skill(stats, "parry")
    hit_val = div(ap, 2) + Engine.rand(rng, ap)
    hit = hit_val > dp

    character =
      if hit do
        wound = div(skill, 3) + Engine.rand(rng, div(skill, 3))
        vitals = Vitals.wound(character.meta.vitals, :qi, wound)
        vitals = Vitals.wound(vitals, :qi, jiali + 120)
        %{character | meta: %{character.meta | vitals: vitals}}
      else
        character
      end

    Performs.feedback(attacker, 80, 2)

    msg =
      if hit do
        "结果$p反应不及，中了$P" <> arrow_suffix() <> "一箭！"
      else
        "可是$p从容不迫，轻巧的闪过了$P这一箭。\n"
      end

    result = Messages.interpolate(msg, n1: attacker.name, n2: character.name)

    conn = Broadcast.publish(conn, result)
    conn = put_character(conn, character)
    conn
  end

  # LPC 用 `+` 拼出的独立字面量；此处用函数调用隔开以免被拼接。
  # hit 文案中 LPC 仅为「一箭」，不带武器名（武器名已在起手广播中出现）。
  defp arrow_suffix, do: ""

  # 核对说明 原始抽取事实（供核对；完成后删除）：
  #   %{"add_costs": [{"neili", "-80"}], "assign_refs": [{"skill", "xuanyuan-arrow"}], "busy_lines": ["me->start_busy(2);"], "level_gates": [{"xuanyuan-arrow", "100"}], "remote_damage": false, "resource_gates": [{"neili", "100"}]}

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # // baibu.c 百步穿杨
  # 
  # #include <ansi.h>
  # 
  # inherit F_SSERVER;
  # 
  # int perform(object me, object target)
  # {
  #         int skill;
  #         // int n, i;
  #         int my_exp, ob_exp;
  #         string pmsg;
  #         string msg;
  #         object weapon;
  # 
  #         if (! target) target = offensive_target(me);
  # 
  #         if (! target || ! me->is_fighting(target))
  #                 return notify_fail("百步穿杨只能在战斗中对对手使用。\n");
  # 
  #         if (! objectp(weapon = me->query_temp("handing")) ||
  #             ! weapon->is_arrow())
  #                 return notify_fail("你现在手中并没有拿着箭，怎么施展百步穿杨？\n");
  # 
  #         if (weapon->query_amount() < 3)
  #                 return notify_fail("至少要有一支箭你才能施展百步穿杨。\n");
  # 
  #         if ((skill = me->query_skill("xuanyuan-arrow", 1)) < 100)
  #                 return notify_fail("你的轩辕箭法不够娴熟，不会使用百步穿杨。\n");
  # 
  #         if ((int)me->query("neili") < 100)
  #                 return notify_fail("你内力不够了。\n");
  # 
  #        if (! living(target))
  #               return notify_fail("对方都已经这样了，用不着这么费力吧？\n");
  # 
  #         me->add("neili", -80);
  #         weapon->add_amount(-1);
  # 
  #         msg= HIY "突然间，$N" HIY "几个筋斗倒翻而去，已在$n" HIY
  #              "数丈之外。$n" HIY "正待追击，$N" HIY "忽然转身，好一个「百步穿杨」！\n"
  #              HIY "说时迟，那时快，" HIY + weapon->name() + HIY "已带着破空之声，直射$n"
  #              HIY "面门！\n" NOR;
  # 
  #         me->start_busy(2);
  #         my_exp = me->query("combat_exp") + skill * skill / 10 * skill;
  #         ob_exp = target->query("combat_exp");
  #         if (random(my_exp) > ob_exp)
  #         {
  #                 msg += HIR "结果$p" HIR "反应不及，中了$P" + HIR "一箭！\n" NOR;
  #                 target->receive_wound("qi", skill / 3 + random(skill / 3), me);
  #                 COMBAT_D->clear_ahinfo();
  #                 weapon->hit_ob(me, target,
  #                                me->query("jiali") + 120);
  #                 if (stringp(pmsg = COMBAT_D->query_ahinfo()))
  #                         msg += pmsg;
  #                 message_combatd(msg, me, target);
  #         } else
  #         {
  #                 msg += CYN "可是$p" CYN "从容不迟，轻巧的闪过了$P"
  #                        CYN "这一箭。\n" NOR;
  #                 message_combatd(msg, me, target);
  #         }
  # 
  #         me->reset_action();
  #         return 1;
  # }
end
