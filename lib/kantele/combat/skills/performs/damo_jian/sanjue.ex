defmodule Kantele.Combat.Skills.Performs.DamoJian.Sanjue do
  @moduledoc """
  达摩三绝剑「sanjue」（对照 `kungfu/skill/damo-jian/sanjue.c`，inherit F_SSERVER）

  达摩剑法（剑 sword）连击绝技：三次 do_attack（apply/attack 0/100/200 后回退
  -300）；要求 dex>=30、force>=200、dodge>=200、sword>=200、neili>=150、
  sword 已激发映射 damo-jian。消耗内力 75，出招后忙乱 1+random(3)。
  三次连击在目标侧经 `Engine.attack_round/3` 结算，每轮 carry 累加的
  apply/attack 加成（0/100/300 相对基础值）。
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
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @perform_id "damo-jian/sanjue"

  @impl true
  @spec run(Kalevala.Character.Conn.t()) :: Kalevala.Character.Conn.t()
  def run(conn) do
    character = conn.character
    stats = character.meta.stats
    combat = character.meta.combat

    with {:ok, target} <- target(combat),
         :ok <- check_weapon(combat),
         :ok <- check_dex(stats),
         :ok <- check_force(stats),
         :ok <- check_dodge(stats),
         :ok <- check_sword(stats),
         :ok <- check_neili(character),
         :ok <- check_mapped(stats) do
      apply_perform(conn, character, target)
    else
      {:error, message} ->
        conn
        |> render(CommandView, "text", %{text: message})
        |> assign(:prompt, false)
    end
  end

  defp target(combat) do
    case combat.enemies do
      [enemy | _] -> {:ok, enemy}
      [] -> {:error, "「达摩三绝剑」只能在战斗中对对手使用。\n"}
    end
  end

  defp check_weapon(combat) do
    weapon = Combat.weapon(combat)

    if weapon && Map.get(weapon, :skill_type) == "sword" do
      :ok
    else
      {:error, "你使用的武器不对。\n"}
    end
  end

  defp check_dex(stats) do
    if Stats.query_dex(stats) < 30 do
      {:error, "你的身法不够，目前还不能使用这项绝技！\n"}
    else
      :ok
    end
  end

  defp check_force(stats) do
    if Stats.skill(stats, "force") < 200 do
      {:error, "你的内功的修为不够，不能使用这一绝技！\n"}
    else
      :ok
    end
  end

  defp check_dodge(stats) do
    if Stats.skill(stats, "dodge") < 200 do
      {:error, "你的轻功修为不够，不能使用达摩三绝剑！\n"}
    else
      :ok
    end
  end

  defp check_sword(stats) do
    if Stats.skill(stats, "sword") < 200 do
      {:error, "你的剑法修为不够，目前不能使用达摩三绝剑！\n"}
    else
      :ok
    end
  end

  defp check_neili(character) do
    if character.meta.vitals.neili < 150 do
      {:error, "你的真气不够，不能使用达摩三绝剑！\n"}
    else
      :ok
    end
  end

  defp check_mapped(stats) do
    if Stats.mapped(stats, "sword") == "damo-jian" do
      :ok
    else
      {:error, "你没有激发达摩剑，不能使用达摩三绝剑！\n"}
    end
  end

  defp apply_perform(conn, character, target) do
    # LPC: msg = HIC "$N" HIC "使出达摩剑的绝技「达摩三绝剑」，攻速陡然加快！\n" NOR;
    start_msg = "$N使出达摩剑的绝技「达摩三绝剑」，攻速陡然加快！\n"
    conn = Broadcast.publish(conn, start_msg, n1: character.name)

    # LPC: me->add("neili", -75);
    vitals = %{character.meta.vitals | neili: character.meta.vitals.neili - 75}
    character = %{character | meta: %{character.meta | vitals: vitals}}

    # 把攻击方 Fighter 快照发给目标，由目标侧 resolve_incoming 结算三次 do_attack
    attacker_fighter = Fighter.from_character(character)

    send(target.pid, %Event{
      from_pid: self(),
      topic: "combat/perform-incoming",
      data: %{
        attacker: ref(character),
        perform_id: @perform_id,
        fighter: attacker_fighter,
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
    rng = Map.get(data, :rng, &:rand.uniform/1)
    attacker_fighter = Map.get(data, :fighter)
    victim_fighter = Fighter.from_character(character)

    # 三次 do_attack，apply/attack 累加加成：0 / 100 / 300（相对基础值）
    # LPC: add_temp("apply/attack", 0) -> do_attack -> add_temp(100) -> do_attack
    #      -> add_temp(200) -> do_attack -> add_temp(-300) 恢复
    base_attack = Map.get(attacker_fighter.applies, :attack, 0)

    {total_damage, total_wounded, all_segments} =
      Enum.reduce([0, 100, 300], {0, 0, []}, fn attack_bonus, {dmg_acc, wound_acc, seg_acc} ->
        round_attacker = %Fighter{
          attacker_fighter
          | applies: Map.put(attacker_fighter.applies, :attack, base_attack + attack_bonus)
        }

        round = Engine.attack_round(round_attacker, victim_fighter, rng: rng)

        {dmg_acc + round.damage, wound_acc + round.wounded, seg_acc ++ round.segments}
      end)

    # 应用伤害到受击方
    vitals =
      character.meta.vitals
      |> Vitals.damage(:qi, total_damage)
      |> Vitals.wound(:qi, total_wounded)

    character = %{character | meta: %{character.meta | vitals: vitals}}

    # 攻击方忙乱 1+random(3)（经 perform-feedback 回传，对应 LPC start_busy 在连击之后）
    busy = 1 + Engine.rand(rng, 3)
    Performs.feedback(attacker, 0, busy)

    # 广播三段攻击文案（$N/$n/$l/$w 已在 Round.segments 中，interpolate 替换为真实名字）
    bindings = [n1: attacker.name, n2: character.name]
    text = all_segments |> IO.iodata_to_binary() |> Messages.interpolate(bindings)
    conn = Broadcast.publish(conn, text)

    conn
    |> put_character(character)
  end

  defp ref(character) do
    %{id: character.id, pid: character.pid, name: character.name, room_id: character.room_id}
  end
end
