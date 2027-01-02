defmodule Kantele.Combat.Skills.Performs.GuxingJian.Lian do
  @moduledoc """
  九星连珠「lian」（对照 `kungfu/skill/guxing-jian/lian.c`，inherit F_SSERVER）
  
  孤星剑法（剑 sword）连击绝招：要求真气 >= 300、guxing-jian >= 100、剑已激发
  映射；按 sword 与 dodge 判定命中，随后连续 do_attack（attack_time 次）。
  
  LPC 命中后循环 do_attack(attack_time) 多次连击（attack_time 起始 4，随 ap/40
  增加，上限 8，消耗 neili = attack_time*20，busy = 1+random(attack_time)）。
  已落地：命中后经 Performs.feedback 回传 neili 自耗与忙乱，再逐轮重放 attack_time
  次攻击（Engine.attack_round + 伤害落地），期间置 is_attacking 防止 hit_ob 递归。
  """

  @behaviour Kantele.Combat.Perform

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Combat.Broadcast
  alias Kantele.Combat.Engine
  alias Kantele.Combat.Fighter
  alias Kantele.Combat.Messages
  alias Kantele.Combat.Performs
  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @perform_id "guxing-jian/lian"
  @move_name "「九星连珠」"

  @impl true
  def run(conn) do
    character = conn.character
    stats = character.meta.stats
    combat = character.meta.combat

    with :ok <- check_perform_known(stats),
         {:ok, target} <- target(combat),
         :ok <- check_weapon(combat),
         :ok <- check_skill_level(stats),
         :ok <- check_mapped(stats),
         :ok <- check_neili(character),
         :ok <- check_target_alive(target) do
      apply_perform(conn, character, target, stats)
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

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "#{@move_name}只能对战斗中的对手使用。\n"}
    end
  end

  defp check_weapon(combat) do
    weapon = Combat.weapon(combat)

    if weapon && Map.get(weapon, :skill_type) == "sword" do
      :ok
    else
      {:error, "你所使用的武器不对，难以施展#{@move_name}。\n"}
    end
  end

  defp check_skill_level(stats) do
    if Stats.skill(stats, "guxing-jian") < 100 do
      {:error, "你的孤星剑法不够娴熟，难以施展#{@move_name}。\n"}
    else
      :ok
    end
  end

  defp check_mapped(stats) do
    if Stats.mapped(stats, "sword") == "guxing-jian" do
      :ok
    else
      {:error, "你没有激发孤星剑法，难以施展#{@move_name}。\n"}
    end
  end

  defp check_neili(character) do
    if character.meta.vitals.neili < 300 do
      {:error, "你目前的真气不够，难以施展#{@move_name}。\n"}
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

  defp apply_perform(conn, character, target, stats) do
    combat = character.meta.combat
    weapon = Combat.weapon(combat)
    weapon_name = weapon && Map.get(weapon, :name)

    # LPC: msg = HIW "\n$N" HIW "蓦的一声清啸，施出绝学「" HIM "九星连珠"
    #            HIW "」，手中" + weapon->name() + HIW "呼呼作响。霎时间"
    #            "孤星剑法剑招连绵涌出，此起彼伏，剑气笼罩$n" HIW "全身。" NOR;
    # NOTE: weapon->name() 将起始文案拆成两段字面量。
    p1 = "\n$N蓦的一声清啸，施出绝学「九星连珠」，手中"
    p2 = "呼呼作响。霎时间孤星剑法剑招连绵涌出，此起彼伏，剑气笼罩$n全身。"
    start_msg = p1 <> (weapon_name || "") <> p2
    conn = Broadcast.publish(conn, start_msg, n1: character.name, n2: target.name)

    ap = Stats.skill(stats, "sword")
    dp = Stats.skill(target.meta.stats, "dodge")

    attacker_fighter = Fighter.from_character(character)

    # 核对说明： 连击循环 attack_time = 4 + random(ap/40)（上限 8），
    #                neili -= attack_time*20，命中后循环 do_attack。
    send(target.pid, %Event{
      from_pid: self(),
      topic: "combat/perform-incoming",
      data: %{
        attacker: ref(character),
        fighter: attacker_fighter,
        perform_id: @perform_id,
        ap: ap,
        dp: dp,
        rng: &:rand.uniform/1
      }
    })

    conn
    |> put_character(character)
    |> assign(:prompt, false)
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
    ap = Map.get(data, :ap, 0)
    dp = Map.get(data, :dp, 0)
    rng = Map.get(data, :rng, &:rand.uniform/1)
    attacker_fighter = Map.get(data, :fighter)

    if div(ap, 2) + Engine.rand(rng, max(ap, 1)) > dp do
      # LPC: msg = HIY "$n" HIY "见$P" HIY "剑势汹涌，寒意顿生，竟"
      #            "被逼得连连后退，狼狈不已。\n" NOR;
      hit_msg = "$n见$P剑势汹涌，寒意顿生，竟被逼得连连后退，狼狈不已。\n"
      conn = Broadcast.publish(conn, hit_msg, n1: attacker.name, n2: character.name)

      # LPC: attack_time = 4 + random(ap/40)，上限 8；neili -= attack_time*20；
      #       busy = 1 + random(attack_time)
      attack_time = min(4 + Engine.rand(rng, div(ap, 40)), 8)
      busy = 1 + Engine.rand(rng, attack_time)
      neili_cost = attack_time * 20

      Performs.feedback(attacker, %{neili_cost: neili_cost, busy: busy})

      # LPC: 循环 do_attack(attack_time) 次连击，期间置 is_attacking 防 hit_ob 递归
      {conn, character} =
        if attacker_fighter and attack_time > 0 do
          do_extra_attacks(conn, character, attacker, attacker_fighter, attack_time)
        else
          {conn, character}
        end

      conn
      |> put_character(character)
    else
      # LPC: msg = HIC "$n" HIC "见$N" HIC "这几剑来势迅猛无比，毫"
      #            "无破绽，只得小心应付。\n" NOR;
      miss_msg = "$n见$N这几剑来势迅猛无比，毫无破绽，只得小心应付。\n"
      conn = Broadcast.publish(conn, miss_msg, n1: attacker.name, n2: character.name)

      Performs.feedback(attacker, 80, 1)

      conn
      |> put_character(character)
    end
  end

  # ---- 连击：逐轮重放 do_attack（对应 LPC hit_ob 内直接调 COMBAT_D->do_attack）----

  defp do_extra_attacks(conn, character, attacker, fighter, count) do
    if count <= 0, do: {conn, character}

    # 追加攻击期间置 is_attacking，阻断 hit_ob 递归（对应 set_temp("is_attacking", 1)）
    fighter = %{fighter | is_attacking: true}

    Enum.reduce_while(1..count, {conn, character}, fn _, {conn, character} ->
      if not still_fighting?(character, attacker) do
        {:halt, {conn, character}}
      else
        {conn2, character2} = settle_extra_round(conn, character, attacker, fighter)
        # 目标已死则停止后续连击
        if Map.get(character2.meta.vitals, :qi, 0) <= 0 do
          {:halt, {conn2, character2}}
        else
          {:cont, {conn2, character2}}
        end
      end
    end)
  end

  defp settle_extra_round(conn, character, attacker, fighter) do
    victim_fighter = Fighter.from_character(character)
    round = Engine.attack_round(fighter, victim_fighter)

    bindings = [
      n1: attacker.name,
      n2: character.name,
      limb: round.limb,
      weapon: fighter.weapon_name || "拳头"
    ]

    text = Messages.interpolate(IO.iodata_to_binary(round.segments), bindings)
    conn = Broadcast.publish(conn, text)

    # 落持续状态（LPC affect_by）
    conn = apply_round_conditions(conn, character, round.conditions)
    character = read_character(conn)

    # 防守方内力削减（hit_ob extra[:victim_neili]）
    character = apply_victim_neili(character, round.victim_neili)
    conn = put_character(conn, character)

    # 伤害/创伤落地
    damage = round.damage + round.plain_damage

    {conn, character} =
      case {round.outcome, damage > 0 or round.wounded > 0} do
        {:hit, true} ->
          apply_extra_hit(conn, character, %{damage: damage, wounded: round.wounded})

        _ ->
          {conn, character}
      end

    {conn, character}
  end

  defp still_fighting?(%{meta: %{combat: %Combat{} = combat}}, attacker) do
    not combat.dead and Combat.enemy?(combat, attacker.id)
  end

  defp still_fighting?(_character, _attacker), do: false

  defp apply_round_conditions(conn, character, conditions) when is_list(conditions) do
    Enum.reduce(conditions, conn, fn
      {"busy", %{"rounds" => rounds}}, conn when is_integer(rounds) and rounds > 0 ->
        char = read_character(conn)
        combat = Combat.start_busy(char.meta.combat, rounds)
        put_character(conn, %{char | meta: %{char.meta | combat: combat}})

      {cnd, para}, conn when is_binary(cnd) and is_map(para) ->
        ConditionEvent.apply_poison_condition(conn, cnd, para)

      _other, conn ->
        conn
    end)
  end

  defp apply_round_conditions(_conn, _character, _conditions), do: _conn

  defp apply_victim_neili(character, amount) when is_integer(amount) and amount > 0 do
    vitals = character.meta.vitals
    put_vitals(character, %{vitals | neili: max(vitals.neili - amount, 0)})
  end

  defp apply_victim_neili(character, _amount), do: character

  defp apply_extra_hit(conn, character, data) do
    damage = Map.get(data, :damage, 0)
    wounded = Map.get(data, :wounded, 0)

    vitals =
      character.meta.vitals
      |> Vitals.damage(:qi, damage)
      |> Vitals.wound(:qi, wounded)

    character = put_vitals(character, vitals)

    # 命中后若目标忙乱且伤害>0，清忙（对应 combatd.c:1004）
    character =
      if damage > 0 and Combat.busy?(character.meta.combat) do
        put_combat(character, Combat.interrupt(character.meta.combat))
      else
        character
      end

    ratio = div(vitals.qi * 100, max(vitals.max_qi, 1))
    status_text = Messages.eff_status_msg(ratio)

    conn =
      conn
      |> Broadcast.publish("( $n#{status_text})\n", n2: character.name)
      |> put_character(character)
      |> render(CommandView, "vitals")

    {conn, character}
  end

  defp put_vitals(character, vitals) do
    %{character | meta: %{character.meta | vitals: vitals}}
  end

  defp put_combat(character, combat) do
    %{character | meta: %{character.meta | combat: combat}}
  end

  defp read_character(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp read_character(%{character: character}), do: character

  defp ref(character),
    do: %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
end
