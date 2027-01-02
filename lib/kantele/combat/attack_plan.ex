defmodule Kantele.Combat.AttackPlan do
  @moduledoc """
  LPC `adm/daemons/combatd.c#fight()` 的出招决策（纯函数）。

  把「攻击方用哪只手/哪路拳术出招、是否双招、要不要改为防守」从进程状态里
  抽出来，便于定向测试。`CombatEvent.incoming/2` 把防守方实时状态（busy、
  str、是否死亡）喂进来，等价于 LPC 在同一进程里直接读 `victim->is_busy()`、
  `victim->query_str()`、`living(victim)`。

  严格对照 `combatd.c:1332-1400` 的求值顺序：

  1. `prepare = me->query_skill_prepare()` 只取空手组合键（EX 的
     `Stats.prepared/1` 同时存组合与预备绝招，故这里按六种拳脚 usage 过滤）；
  2. 持械时武器 `skill_type` 优先，`pin` 归一为 `sword`；空手无组合为 `unarmed`；
  3. `askill = me->query_skill_mapped(askill)`，且必须先有映射技能才掷
     `random(dex) >= 8`；双招条件为「无武器且组合≥2」或技能 `double_attack()`；
  4. 防守方忙/非活物 → `TYPE_QUICK` 强攻；否则 `str > random(victim.str*3/4)`
     → `TYPE_REGULAR`；否则未守卫时广播 `guard_msg` 并置 `guarding=1`。

  `guard_msg` 的 LPC 原文带 `append_color(CYN … NOR, CYN)`；本端口沿用战斗
  文案一贯做法剥离色码，只保留 `$N/$n` 占位符与换行。
  """

  alias Kantele.Combat.Skill
  alias Kantele.Combat.Skills

  @combat_usages ["finger", "hand", "cuff", "claw", "strike", "unarmed"]

  @guard_msgs [
    "$N注视著$n的行动，企图寻找机会出手。\n",
    "$N正盯著$n的一举一动，随时准备发动攻势。\n",
    "$N缓缓地移动脚步，想要找出$n的破绽。\n",
    "$N目不转睛地盯著$n的动作，寻找进攻的最佳时机。\n",
    "$N慢慢地移动著脚步，伺机出手。\n"
  ]

  @type plan :: %{
          attack: boolean(),
          quick: boolean(),
          double_attack: boolean(),
          types: {String.t(), String.t()},
          guard_msg: String.t() | nil
        }

  @doc """
  从 `Stats.prepared/1`（或已快照的 `Fighter.prepared`）里只取空手组合键。

  D4 预备绝招也写在同一张 map 里（如 `"sword" => "huashan-jian/jie"`），
  绝不能让它们参与 `query_skill_prepare()` 的双持判定。
  """
  @spec combination(map() | nil) :: map()
  def combination(prepared) when is_map(prepared), do: Map.take(prepared, @combat_usages)
  def combination(_), do: %{}

  @doc """
  返回 `{首击 usage, 次击 usage}`（对应 `keys(prepare)[action_flag]`）。

  LPC 的 mapping 迭代序无法逐位复刻；EX 用 `Map.keys/1` 的稳定顺序，
  并在双组合时用 `action_flag` 在两键间切换（`reset_action` 同款）。
  """
  @spec attack_types(map()) :: {String.t(), String.t()}
  def attack_types(attacker) when is_map(attacker) do
    combo = combination(Map.get(attacker, :prepared))
    weapon = weapon_skill_type(attacker)

    cond do
      is_binary(weapon) ->
        {weapon, weapon}

      map_size(combo) == 0 ->
        {"unarmed", "unarmed"}

      true ->
        keys = Map.keys(combo)
        first_index = min(int(Map.get(attacker, :action_flag)), length(keys) - 1)
        first = Enum.at(keys, first_index)

        second =
          if length(keys) >= 2 do
            Enum.at(keys, if(first_index == 0, do: 1, else: 0))
          else
            first
          end

        {first, second}
    end
  end

  @doc """
  是否触发双招（LPC `double_attack`）。

  注意短路顺序：没有映射技能时**不掷** `random(dex)`，且即便已组合两门拳法
  也仍为 `false`（`askill && …` 的外层门）。
  """
  @spec double_attack?(map(), (pos_integer() -> pos_integer())) :: boolean()
  def double_attack?(attacker, rng) when is_function(rng, 1) do
    {first, _second} = attack_types(attacker)
    combo = combination(Map.get(attacker, :prepared))
    askill = mapped_skill(attacker, first)
    weapon? = weapon_skill_type(attacker) != nil

    if is_binary(askill) and Skill.lpc_random(rng, int(Map.get(attacker, :dex))) >= 8 do
      (not weapon? and map_size(combo) >= 2) or skill_double_attack?(askill)
    else
      false
    end
  end

  @doc """
  LPC `fight()` 的完整三分支决策；`victim` 至少含 `:str`、`:busy`、`:dead`。

  RNG 消耗顺序与 LPC 一致：先 `random(dex)`（有映射技能时）、再力量对抗
  `random(str*3/4)`、最后（仅守卫分支）`random(sizeof(guard_msg))`。
  """
  @spec decide(map(), map(), (pos_integer() -> pos_integer())) :: plan()
  def decide(attacker, victim, rng) when is_map(attacker) and is_map(victim) do
    {first, second} = attack_types(attacker)
    double = double_attack?(attacker, rng)
    victim_str = int(Map.get(victim, :str))

    base = %{
      attack: false,
      quick: false,
      double_attack: double,
      types: {first, second},
      guard_msg: nil
    }

    cond do
      truthy(Map.get(victim, :busy)) or truthy(Map.get(victim, :dead)) ->
        %{base | attack: true, quick: true}

      int(Map.get(attacker, :str)) > Skill.lpc_random(rng, div(victim_str * 3, 4)) ->
        %{base | attack: true}

      not guarding?(attacker) ->
        %{base | guard_msg: guard_msg(rng)}

      true ->
        base
    end
  end

  @doc "把决策出的 usage/出招位写进攻击方快照（第二击 `action_flag=1`）。"
  def fighter_for(attacker, {first, second}, flag) do
    type = if flag == 1, do: second, else: first

    attacker
    |> Map.put(:attack_skill, type)
    |> Map.put(:action_flag, flag)
  end

  @doc "按 LPC `guard_msg[random(sizeof(guard_msg))]` 取一条守卫文案。"
  @spec guard_msg((pos_integer() -> pos_integer())) :: String.t()
  def guard_msg(rng) when is_function(rng, 1) do
    Enum.at(@guard_msgs, Skill.lpc_random(rng, length(@guard_msgs)))
  end

  defp weapon_skill_type(attacker) do
    case Map.get(attacker, :weapon_skill_type) do
      "pin" -> "sword"
      type when is_binary(type) -> type
      _ -> nil
    end
  end

  defp mapped_skill(attacker, type), do: Map.get(Map.get(attacker, :mapped) || %{}, type)

  defp skill_double_attack?(id) do
    case Skills.get(id) do
      mod when is_atom(mod) and not is_nil(mod) ->
        if function_exported?(mod, :double_attack, 0),
          do: mod.double_attack() == true,
          else: false

      _ ->
        false
    end
  end

  defp guarding?(attacker) do
    temp = Map.get(attacker, :temp) || %{}
    truthy(Map.get(temp, "guarding") || Map.get(temp, :guarding))
  end

  defp truthy(nil), do: false
  defp truthy(false), do: false
  defp truthy(0), do: false
  defp truthy(_), do: true

  defp int(nil), do: 0
  defp int(n) when is_integer(n), do: max(n, 0)
  defp int(_), do: 0
end
