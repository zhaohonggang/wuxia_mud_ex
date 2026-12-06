defmodule Kantele.Combat.Skills.Performs.XuanmingZhang.Xing do
  @moduledoc """
  perform「玄冥双行」（source xuanming-zhang/xing.c，inherit F_SSERVER）

  门序按 LPC：已学此招 → 目标在战斗中 → 空手 → 玄冥神功>=220 → 玄冥神掌>=220 →
  最大内力>=4000 → 激发 `force` 为玄冥神功 → 准备 `strike` 为玄冥神掌 →
  真气>=800 → 目标存活。

  `ap = (strike + force) * (1 + improve)`，`improve = 五个有效 strike 技能之和 * 3 / 100 / lvls`，
  `lvls = pow(combat_exp*10, 1/3) * 4 / 5`；`dp = 目标 dodge + 目标 force`。
  第一掌 `ap*3/5 + random(ap) > dp`，第二掌 `ap/2 + random(ap) > dp`。

  核对说明：
  - LPC 只在两掌前调用一次 `me->start_busy(4)`，回执只随第一掌发送 busy=4，
    第二掌回执 busy=0；
  - `do_damage(..., 60/80, (: final1/final2 ...))` 折算为 qi 伤害 + 60%/80% 创伤，
    并按 `final1/final2` 落 `xuanming_poison`（`level = jiali*3`，
    `duration = lvl/40 + random(lvl/20)`，`id = 攻击方 id`）；
  - `valid_enable("strike")` 通过 `Skills.get/1` 动态探测，兼容 `valid_enable/2`
    与 `valid_enable/1` 两种实现，最多取五个技能；LPC `keys()` 顺序不固定，
    本版按技能等级降序取前五，保证同一角色结果稳定；
  - 空手门按 LPC `query_temp("weapon") || query_temp("secondary_weapon")`
    同时检查主手与副手；
  - LPC 起手与两掌文案分别 `message_sort`；本版起手在攻击方广播、两掌在
    目标侧广播，`$N/$n/$p` 由 `Messages.interpolate/2` 渲染；
  - `living(target)` 在攻击方无 meta 可查，由目标侧死亡检查兜底。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Character.CommandView
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Broadcast
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Messages
  alias Kantele.Combat.Performs
  alias Kantele.Combat.Skill
  alias Kantele.Combat.Skills

  @perform_id "xuanming-zhang/xing"
  @move_name "「玄冥双行」"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    combat = character.meta.combat
    stats = character.meta.stats
    rng = &:rand.uniform/1
    lvl = Stats.skill(stats, "xuanming-zhang")
    ap = attack_power(character, stats)

    with :ok <- check_perform_known(character),
         {:ok, target} <- target(combat),
         :ok <- check_weapon(character),
         :ok <- check_levels(stats),
         :ok <- check_max_neili(character),
         :ok <- check_mapped(stats),
         :ok <- check_prepared(stats),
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
          lvl: lvl,
          jiali: combat.jiali,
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

  # LPC: lvls = to_int(pow(combat_exp*10, 1.0/3)) * 4 / 5;
  #      improve = sum(top5 valid_enable("strike") skills) * 3 / 100 / lvls;
  #      ap += ap * improve;
  defp attack_power(character, stats) do
    base = Stats.skill(stats, "strike") + Stats.skill(stats, "force")
    lvls = div(trunc(:math.pow(max(stats.combat_exp, 1) * 10, 1 / 3)) * 4, 5)

    skill_sum =
      stats.skills
      |> Enum.filter(fn {skill_id, _level} -> strike_valid?(skill_id, character) end)
      |> Enum.sort_by(fn {_skill_id, level} -> -level end)
      |> Enum.take(5)
      |> Enum.map(fn {_skill_id, level} -> level end)
      |> Enum.sum()

    improve = skill_sum * 3 / 100 / max(lvls, 1)
    trunc(base * (1 + improve))
  end

  defp strike_valid?(skill_id, character) do
    case Skills.get(skill_id) do
      nil ->
        false

      module ->
        cond do
          not is_atom(module) ->
            false

          function_exported?(module, :valid_enable, 2) ->
            module.valid_enable("strike", character)

          function_exported?(module, :valid_enable, 1) ->
            module.valid_enable("strike")

          true ->
            false
        end
    end
  end

  defp check_perform_known(character) do
    if Stats.perform_known?(character.meta.stats, @perform_id) do
      :ok
    else
      {:error, "你所使用的外功中没有这种功能。\n"}
    end
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "#{@move_name}只能对战斗中的对手使用。\n"}
    end
  end

  # LPC: if (me->query_temp("weapon") || me->query_temp("secondary_weapon"))
  defp check_weapon(character) do
    if Skill.wielding?(character) or Skill.secondary_wielding?(character) do
      {:error, "#{@move_name}只能空手施展。\n"}
    else
      :ok
    end
  end

  defp check_levels(stats) do
    cond do
      Stats.skill(stats, "xuanming-shengong") < 220 ->
        {:error, "你的玄冥神功火候不够，无法施展#{@move_name}。\n"}

      Stats.skill(stats, "xuanming-zhang") < 220 ->
        {:error, "你的玄冥神掌不够熟练，无法施展#{@move_name}。\n"}

      true ->
        :ok
    end
  end

  defp check_max_neili(character) do
    if character.meta.vitals.max_neili < 4000 do
      {:error, "你的内力修为不足，无法施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_mapped(stats) do
    if Stats.mapped(stats, "force") != "xuanming-shengong" do
      {:error, "你没有激发玄冥神功为内功，无法施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_prepared(stats) do
    case Stats.prepared_perform(stats, "strike") do
      nil ->
        {:error, "你没有准备玄冥神掌，无法施展#{@move_name}。\n"}

      value ->
        if String.split(value, "/") |> hd() == "xuanming-zhang" do
          :ok
        else
          {:error, "你没有准备玄冥神掌，无法施展#{@move_name}。\n"}
        end
    end
  end

  defp check_neili(character) do
    if character.meta.vitals.neili < 800 do
      {:error, "你的真气不够，无法施展#{@move_name}。\n"}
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
    # LPC: msg = HIW "\n$N" HIW "默运玄冥神功，展出绝招「玄冥双行」，……已拍向$n" HIW "！\n" NOR;
    Broadcast.publish(
      conn,
      "\n$N默运玄冥神功，展出绝招「玄冥双行」，猛然间欺身向前，双掌齐出，掌风阴寒无比，掌未到，风先至，瞬息间双掌已拍向$n！\n",
      n1: character.name,
      n2: target.name
    )
    |> assign(:prompt, false)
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
    lvl = Map.get(data, :lvl, 0)
    jiali = Map.get(data, :jiali, 0)
    dp = Stats.skill(stats, "dodge") + Stats.skill(stats, "force")

    {conn, character} = first_strike(conn, character, attacker, ap, dp, rng, lvl, jiali)
    second_strike(conn, character, attacker, ap, dp, rng, lvl, jiali)
  end

  # 第一掌：LPC 命中 200 真气 / 60% 创伤 / final1 寒毒，落空 100 真气。
  defp first_strike(conn, character, attacker, ap, dp, rng, lvl, jiali) do
    hit? = div(ap * 3, 5) + Engine.rand(rng, ap) > dp

    {conn, character} =
      if hit? do
        damage = div(ap, 2) + Engine.rand(rng, ap)

        vitals =
          character.meta.vitals
          |> Vitals.damage(:qi, damage)
          |> Vitals.wound(:qi, div(damage * 60, 100))

        character = %{character | meta: %{character.meta | vitals: vitals}}
        conn = apply_xuanming_poison(conn, attacker, lvl, jiali, rng)

        # LPC: me->start_busy(4) 在两掌前只调用一次。
        Performs.feedback(attacker, %{neili_cost: 200, busy: 4})
        {conn, character}
      else
        Performs.feedback(attacker, %{neili_cost: 100, busy: 4})
        {conn, character}
      end

    msg =
      if hit? do
        "$n正欲闪躲，却见$N突然绕到$p身后，$n心中一惊，背后中掌，顿觉脊梁处一股寒气升起，尽损三焦六脉。\n"
      else
        "$n看见$N来势汹涌，急忙提气跃开。\n"
      end

    body =
      Messages.interpolate(
        "\n$N右掌向内一转，忽又向前，猛然间直袭$n面门。\n" <> msg,
        n1: attacker.name,
        n2: character.name
      )

    {Broadcast.publish(conn, body), character}
  end

  # 第二掌：LPC 命中 300 真气 / 80% 创伤 / final2 寒毒，落空 150 真气。
  defp second_strike(conn, character, attacker, ap, dp, rng, lvl, jiali) do
    hit? = div(ap, 2) + Engine.rand(rng, ap) > dp

    {conn, character} =
      if hit? do
        damage = div(ap * 3, 5) + Engine.rand(rng, ap)

        vitals =
          character.meta.vitals
          |> Vitals.damage(:qi, damage)
          |> Vitals.wound(:qi, div(damage * 80, 100))

        conn = apply_xuanming_poison(conn, attacker, lvl, jiali, rng)
        Performs.feedback(attacker, %{neili_cost: 300, busy: 0})
        {conn, %{character | meta: %{character.meta | vitals: vitals}}}
      else
        Performs.feedback(attacker, %{neili_cost: 150, busy: 0})
        {conn, character}
      end

    msg =
      if hit? do
        "$n但见$N右掌已攻出，正欲反击。突然间胸口一震，不禁暗暗叫苦，顿感胸口处一股寒气升起，尽损三焦六脉。\n"
      else
        "$n看见$N来势汹涌，急忙提气跃开。\n"
      end

    body =
      Messages.interpolate(
        "\n$N长舒一口气，左掌紧跟而出，风到掌到，正拍向$n胸口。\n" <> msg,
        n1: attacker.name,
        n2: character.name
      )

    conn
    |> Broadcast.publish(body)
    |> put_character(character)
  end

  # LPC final1/final2: target->affect_by("xuanming_poison", ([level: jiali*3,
  # id: me->query("id"), duration: lvl/40 + random(lvl/20)]))
  defp apply_xuanming_poison(conn, attacker, lvl, jiali, rng) do
    para = %{
      "level" => jiali * 3,
      "duration" => div(lvl, 40) + Engine.rand(rng, div(lvl, 20)),
      "id" => attacker.id
    }

    ConditionEvent.apply_poison_condition(conn, "xuanming_poison", para)
  end

  # 原始抽取事实（保留供核对）：
  #   %{"add_costs": [{"neili", "-100"}, {"neili", "-150"}, {"neili", "-200"}, {"neili", "-300"}], "affect_by": ["xuanming_poison"], "assign_refs": [{"ap", "strike"}, {"dp", "dodge"}], "busy_lines": ["me->start_busy(4);"], "level_gates": [{"xuanming-shengong", "220"}, {"xuanming-zhang", "220"}], "map_gates": [{"force", "xuanming-shengong"}, {"strike", "xuanming-zhang"}], "prepared_gates": [{"strike", "xuanming-zhang"}], "remote_damage": true, "resource_gates": [{"max_neili", "4000"}, {"neili", "800"}]}
end
