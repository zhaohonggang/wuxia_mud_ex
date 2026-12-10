defmodule Kantele.Character.Vitals do
  @moduledoc """
  Character vital information

  Wuxia four vital lines:

  - qi - HP, death at 0
  - jing - Energy, affects actions (LPC jing; learn/study consumes)
  - jingli - Energy cultivation, improved by meditation (LPC jingli; non-recovery line)
  - neili - Internal force, used for special moves/internal skills

  Hunger/thirst (饥饿/口渴):

  - food - 饱食度，心跳每 tick 扣 1，为 0 时玩家停止自然回复
  - water - 饮水度，心跳每 tick 扣 1，为 0 时玩家停止自然回复

  两者上限由 `Kantele.Feature.Damage.max_food_capacity/1` /
  `max_water_capacity/1` 计算（`str*10+100` 起），由进食/饮水命令在摄入时封顶。
  """

  @derive Jason.Encoder
  defstruct [
    :qi,
    :max_qi,
    :base_qi,
    :jing,
    :max_jing,
    :base_jing,
    :jingli,
    :max_jingli,
    :neili,
    :max_neili,
    :base_neili,
    :food,
    :water
  ]

  @doc """
  Player default constitution: enough to survive a few rounds against Black Tiger

  base_* are the minimum below which wounds don't drop, natural recovery slowly raises max_* back to base

  新角色出生时饱食度/饮水度均为满值（200），后续由心跳扣减、进食/饮水恢复。
  """
  def new() do
    %__MODULE__{
      qi: 150,
      max_qi: 150,
      base_qi: 150,
      jing: 120,
      max_jing: 120,
      base_jing: 120,
      jingli: 0,
      max_jingli: 0,
      neili: 200,
      max_neili: 200,
      base_neili: 200,
      food: 200,
      water: 200
    }
  end

  @doc """
  Receive direct damage (LPC receive_damage/2), HP minimum 0
  """
  def damage(%__MODULE__{} = vitals, :qi, amount) when amount >= 0 do
    %{vitals | qi: max(vitals.qi - amount, 0)}
  end

  def damage(%__MODULE__{} = vitals, :jing, amount) when amount >= 0 do
    %{vitals | jing: max(vitals.jing - amount, 0)}
  end

  def damage(%__MODULE__{} = vitals, :jingli, amount) when amount >= 0 do
    %{vitals | jingli: max(vitals.jingli - amount, 0)}
  end

  @doc """
  Wound reduces max (LPC receive_wound/2 effect on eff_qi), clamps current value
  """
  def wound(%__MODULE__{} = vitals, :qi, amount) when amount >= 0 do
    max_qi = max(vitals.max_qi - amount, 1)
    vitals = %{vitals | max_qi: max_qi}
    %{vitals | qi: min(vitals.qi, max_qi)}
  end

  @doc """
  Wound reduces max_jing (LPC receive_wound/2 effect on eff_jing), clamps current value
  """
  def wound(%__MODULE__{} = vitals, :jing, amount) when amount >= 0 do
    max_jing = max(vitals.max_jing - amount, 1)
    vitals = %{vitals | max_jing: max_jing}
    %{vitals | jing: min(vitals.jing, max_jing)}
  end

  @doc """
  Direct damage with armor pierce (LPC COMBAT_D->do_damage percent).

  `percent` is the armor-pierce ratio (0-100): `damage * percent / 100` pierces
  armor and deals full damage; the remaining `damage * (100 - percent) / 100`
  is reduced by `armor` before applying. Armor cannot reduce below 0 damage.
  """
  def damage_pierce(%__MODULE__{} = vitals, :qi, damage, percent, armor)
      when damage >= 0 and percent >= 0 and percent <= 100 and armor >= 0 do
    pierce = div(damage * percent, 100)
    normal = damage - pierce
    actual = pierce + max(normal - armor, 0)
    %{vitals | qi: max(vitals.qi - actual, 0)}
  end

  def damage_pierce(%__MODULE__{} = vitals, :jing, damage, percent, armor)
      when damage >= 0 and percent >= 0 and percent <= 100 and armor >= 0 do
    pierce = div(damage * percent, 100)
    normal = damage - pierce
    actual = pierce + max(normal - armor, 0)
    %{vitals | jing: max(vitals.jing - actual, 0)}
  end

  @doc """
  Healing effect (LPC receive_heal/3): raise current value toward max_*, not exceeding cap

  Opposite of damage, only raises current value, doesn't move wound cap.
  """
  def heal(%__MODULE__{} = vitals, :qi, amount) when amount >= 0,
    do: %{vitals | qi: min(vitals.qi + amount, vitals.max_qi)}

  def heal(%__MODULE__{} = vitals, :jing, amount) when amount >= 0,
    do: %{vitals | jing: min(vitals.jing + amount, vitals.max_jing)}

  def heal(%__MODULE__{} = vitals, :neili, amount) when amount >= 0,
    do: %{vitals | neili: min(vitals.neili + amount, vitals.max_neili)}

  @doc """
  Cure wound (LPC receive_curing/4 effect on eff_*): raise max_* lowered by wound
  back toward base_*, clamping current value to new max
  """
  def curing(%__MODULE__{} = vitals, :qi, amount) when amount >= 0 do
    max_qi = min(vitals.max_qi + amount, vitals.base_qi)
    %{vitals | max_qi: max_qi, qi: min(vitals.qi, max_qi)}
  end

  def curing(%__MODULE__{} = vitals, :jing, amount) when amount >= 0 do
    max_jing = min(vitals.max_jing + amount, vitals.base_jing)
    %{vitals | max_jing: max_jing, jing: min(vitals.jing, max_jing)}
  end

  def curing(%__MODULE__{} = vitals, :neili, amount) when amount >= 0 do
    max_neili = min(vitals.max_neili + amount, vitals.base_neili)
    %{vitals | max_neili: max_neili, neili: min(vitals.neili, max_neili)}
  end

  @doc """
  Natural regeneration: slow recovery of three lines in non-combat (simplified heal_up/9)

  Wounded max_* slowly recover toward base_*
  """
  def regenerate(%__MODULE__{} = vitals, stats, fighting?) do
    con = stats.con

    vitals
    |> regen(:qi, div(con * 2 + 10, regen_scale(fighting?)), vitals.max_qi)
    |> regen(:jing, div(con + 5, regen_scale(fighting?)), vitals.max_jing)
    |> regen(:neili, div(con * 2 + force_bonus(stats), regen_scale(fighting?)), vitals.max_neili)
    |> recover_max(:max_qi, :base_qi, max(div(con, 2), 1))
    |> recover_max(:max_jing, :base_jing, max(div(con, 2), 1))
    |> recover_max(:max_neili, :base_neili, max(div(con, 2), 1))
  end

  @doc """
  Recalculate max neili based on current force level (LPC query_max_neili)

  force base + special force bonus; called after meditation/training.
  """
  def recalculate_max_neili(%__MODULE__{} = vitals, stats, character \\ nil) do
    alias Kantele.Character.NeiliLimit

    new_max = NeiliLimit.current(stats, character)

    # Meditation can store up to 2x max, recalculation clamps current value to new max x2
    neili = min(vitals.neili, new_max * 2)

    %{vitals | max_neili: new_max, neili: neili}
  end

  defp force_bonus(stats), do: div(Map.get(stats.skills, "force", 0), 3)
  defp regen_scale(true), do: 4
  defp regen_scale(false), do: 1

  defp regen(vitals, _key, _amount, 0), do: vitals

  defp regen(vitals, key, amount, max) do
    current = Map.get(vitals, key)

    # Meditation can let neili temporarily store up to 2x max, natural recovery only tops up, doesn't reduce
    if current < max do
      %{vitals | key => min(current + amount, max)}
    else
      vitals
    end
  end

  defp recover_max(vitals, max_key, base_key, amount) do
    base = Map.get(vitals, base_key)
    max = Map.get(vitals, max_key)

    # Only recover when wound reduced max (max < base); healthy state (including meditation stored neili > max) untouched
    if is_integer(base) and base > max do
      new_max = min(max + amount, base)
      vitals = %{vitals | max_key => new_max}
      clamp_current(vitals, max_key)
    else
      vitals
    end
  end

  defp clamp_current(vitals, :max_qi), do: %{vitals | qi: min(vitals.qi, vitals.max_qi)}
  defp clamp_current(vitals, :max_jing), do: %{vitals | jing: min(vitals.jing, vitals.max_jing)}

  defp clamp_current(vitals, :max_neili),
    do: %{vitals | neili: min(vitals.neili, vitals.max_neili)}
end
