defmodule Kantele.Condition.Hunger do
  @moduledoc """
  饥饿/口渴 condition：对应 LPC `kungfu/condition/hunger.c`。

  当玩家 food <= 0 或 water <= 0 时由 `CombatEvent.regen/2` 施加，按持续时间分档发作：
  - duration == 4：轻度警告（饿得头晕眼花 / 渴得喉咙冒烟）
  - duration == 7：重度警告（饿得快死了 / 渴得要虚脱了）
  - duration >= 13：昏厥（unconcious）；巫师或 age < 16 的玩家自动设满 food/water 并移除条件
  - food > 0 且 water > 0 时由外部（CombatEvent.regen/2）移除条件，本 daemon 不自行过期

  文案逐字对齐 LPC `kungfu/condition/hunger.c`。
  """

  alias Kantele.Character.Conditions

  @cnd "hunger"

  # ---- LPC hunger.c duration 4 文案 ----
  @msg_self_hunger_4 "你饿得头晕眼花，看来要赶快找点吃的了。\n"
  @msg_self_water_4 "你渴得喉咙冒烟，看来要赶快喝点什么了。\n"
  @msg_self_both_4 "你饿得头晕眼花，渴得喉咙冒烟，看来要赶快找点吃喝的东西了。\n"

  # ---- LPC hunger.c duration 7 文案 ----
  @msg_self_hunger_7 "你饿得快死了。\n"
  @msg_self_water_7 "你渴得要虚脱了。\n"
  @msg_self_both_7 "你又饥又渴，觉得自己快要死了。\n"

  # ---- LPC hunger.c duration >= 13 文案 ----
  @msg_self_hunger_13 "你饿得晕了过去。\n"
  @msg_self_water_13 "你渴得晕了过去。\n"
  @msg_self_both_13 "你又饥又渴，终于晕了过去。\n"

  # ---- LPC hunger.c 巫师/未成年自动进食文案 ----
  @msg_wizard_full "你眼看快要饿死了，好在你是巫师，变！变！变！你三口两口把变出来的不知道什么东西给吞下肚，感觉好多了。\n"
  @msg_child_full "你眼看就要不行了，突然天下掉下馅饼牛奶，你一阵狂吃滥喝，感觉总算是好多了。\n"

  @doc "给 'hunger' 返回 {:ok, Hunger}"
  def daemon("hunger"), do: {:ok, __MODULE__}
  def daemon(_), do: :error

  @doc """
  生命周期：duration 递增，**不自行到期**。

  条件由外部在 food/water 均 > 0 时移除（CombatEvent.regen/2）。
  LPC `update_condition` 中 `apply_condition("hunger", duration + 1)` 等价。
  """
  def update_condition(info) do
    d = int(Map.get(info, "duration")) + 1
    {:continue, Map.put(info, "duration", d)}
  end

  @doc """
  每 tick：按 duration 分档发作（对应 LPC hunger.c update_condition 的 duration == 4 / 7 / >= 13 分支）。
  """
  def do_effect(state, _cnd, _para) do
    duration = duration(state)
    attrs = Map.get(state, :attributes) || %{}
    food = Map.get(attrs, :food, 0)
    water = Map.get(attrs, :water, 0)

    # food 和 water 均恢复正常时，不再发作（外部会移除条件）
    if food > 0 and water > 0 do
      {:ok, state}
    else
      both_zero = food <= 0 and water <= 0
      only_hunger = food <= 0
      only_thirst = water <= 0

      cond do
        duration >= 13 ->
          # 昏厥分支
          state =
            cond do
              # 巫师：自动进食饮水（LPC 魔法变出食物吞下）
              Map.get(attrs, :wizardp, false) ->
                state
                |> push_message({:tell, @msg_wizard_full})
                |> set_food_water_full()
                |> zero_duration()

              # age < 16：自动进食饮水（天下掉下馅饼牛奶）
              Map.get(attrs, :age, 99) < 16 ->
                state
                |> push_message({:tell, @msg_child_full})
                |> set_food_water_full()
                |> zero_duration()

              true ->
                msg =
                  cond do
                    both_zero -> @msg_self_both_13
                    only_hunger -> @msg_self_hunger_13
                    true -> @msg_self_water_13
                  end

                state
                |> push_message({:tell, msg})
                |> Map.put(:condition_unconcious, true)
                |> zero_duration()
            end

          {:ok, state}

        duration == 7 ->
          msg =
            cond do
              both_zero -> @msg_self_both_7
              only_hunger -> @msg_self_hunger_7
              true -> @msg_self_water_7
            end

          {:ok, push_message(state, {:tell, msg})}

        duration == 4 ->
          msg =
            cond do
              both_zero -> @msg_self_both_4
              only_hunger -> @msg_self_hunger_4
              true -> @msg_self_water_4
            end

          {:ok, push_message(state, {:tell, msg})}

        true ->
          {:ok, state}
      end
    end
  end

  # ---- internal ----

  defp duration(state) do
    case Conditions.query_condition(state, @cnd) do
      %{"duration" => d} -> int(d)
      info when is_map(info) -> int(Map.get(info, "duration"))
      _ -> 0
    end
  end

  defp push_message(state, msg) do
    Map.update(state, :condition_messages, [msg], fn msgs -> msgs ++ [msg] end)
  end

  defp zero_duration(state) do
    conditions = Map.get(state, :conditions) || %{}

    case Map.get(conditions, @cnd) do
      info when is_map(info) ->
        Map.put(state, :conditions, Map.put(conditions, @cnd, Map.put(info, "duration", 0)))

      _ ->
        state
    end
  end

  # 将 food/water 设为满值（写入 attributes，由宿主回写到 vitals）
  defp set_food_water_full(state) do
    attrs = Map.get(state, :attributes) || %{}
    max_food = Map.get(attrs, :max_food, 200)
    max_water = Map.get(attrs, :max_water, 200)

    state
    |> put_in([:attributes, :food], max_food)
    |> put_in([:attributes, :water], max_water)
  end

  defp ok(state), do: {:ok, state}

  defp int(nil), do: 0
  defp int(n) when is_integer(n), do: n
  defp int(n) when is_float(n), do: trunc(n)

  defp int(n) when is_binary(n) do
    case Integer.parse(String.trim(n)) do
      {v, _} -> v
      _ -> 0
    end
  end

  defp int(_), do: 0
end
