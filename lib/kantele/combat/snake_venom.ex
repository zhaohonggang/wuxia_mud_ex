defmodule Kantele.Combat.SnakeVenom do
  @moduledoc """
  `inherit/char/snake.c hit_ob(me, ob, damage)` 的蛇毒注入实装。

  原 LPC：

      p = me->query("snake_poison");
      if (!p) return;
      if (damage / 3 + random(damage * 2 / 3) <
          (int)ob->query_temp("apply/armor")) return;

      dur = p["perhit"];  if (dur > p["remain"]) dur = p["remain"];
      p["remain"] = p["remain"] - dur;
      me->apply_condition("poison-supply", 1);
      if (!dur) return;

      force = (int)ob->query_skill("force");
      if (random(force / 2) + force / 2 >= p["level"] &&
          ob->query("neili") > damage / 5) {
          // 体力/精神/内力不足各出一条文案；否则耗内力 + 掉 20 气 10 精
      }

      if (ob->affect_by("poison", (["level": p["level"], "name": "蛇毒",
                                    "id": "nature poison", "duration": dur])))
          msg += "$n脸色一变，只觉被咬中的地方一阵麻木。\n";
      return msg;

  ## 落点

  本模块在 `Kantele.Character.Events.CombatEvent.resolve_incoming/5` 的
  `Engine.attack_round/3` 之后调用：蛇毒判定依赖本轮的 `damage`，而防守方
  的 vitals / skills / applies 都在本进程（不是 Fighter 快照）里，故签名
  收攻击方 Fighter + 防守方 Fighter + 防守方角色。

  返回的 map 交给 CombatEvent 按与 `Round` 同一路径落地：

  - `conditions` → `apply_round_conditions/2`（`affect_by("poison", ...)`）
  - `victim_neili` / `plain_damage` / `victim_jing` → 防守方 vitals
  - `env_updates` / `temp_updates` → 经 `combat/attacker-cost` 回传蛇进程
    （扣 `snake_poison/remain`、打 `condition/poison-supply` 标记）

  ## 未建模

  LPC 的 `poison-supply` 条件守护进程源码不在可读 LPC 中（仅蛇/worm 两处
  `apply_condition` 调用点），故「过一段时间恢复 supply 毒液」的定时器
  不发明；这里只按同仓 `shedu_qiqiao/liandu.ex` 的先例把条件标记落成
  `meta.temp["condition/poison-supply"] = 1`。
  """

  alias Kantele.Combat.Engine

  @empty %{
    conditions: [],
    text: nil,
    victim_neili: 0,
    victim_jing: 0,
    plain_damage: 0,
    env_updates: %{},
    temp_updates: %{}
  }

  @doc """
  蛇咬命中回调。非蛇 / 未命中 / 护甲挡下 → 返回全空 map。
  """
  def strike(attacker, victim_fighter, victim, outcome, damage, rng \\ &:rand.uniform/1)

  def strike(%{snake_poison: p}, victim_fighter, victim, outcome, damage, rng)
      when outcome == :hit and is_map(p) and map_size(p) > 0 and is_integer(damage) do
    armor =
      Map.get(victim_fighter.applies || %{}, :armor) ||
        Map.get(victim_fighter.applies || %{}, "armor") || 0

    if div(damage, 3) + Engine.rand(rng, div(damage * 2, 3)) < armor do
      @empty
    else
      resolve(p, victim_fighter, victim, damage, rng)
    end
  end

  def strike(_attacker, _victim_fighter, _victim, _outcome, _damage, _rng), do: @empty

  defp resolve(p, victim_fighter, victim, damage, rng) do
    level = int(Map.get(p, "level") || Map.get(p, :level))
    perhit = int(Map.get(p, "perhit") || Map.get(p, :perhit))
    remain = int(Map.get(p, "remain") || Map.get(p, :remain))

    dur = min(perhit, remain)
    remain_after = remain - dur

    # LPC 在 resist 判定之前就扣毒液并打 poison-supply 标记，故两条分支都要带。
    base = %{
      @empty
      | env_updates: %{"snake_poison/remain" => remain_after},
        temp_updates: %{"condition/poison-supply" => 1}
    }

    cond do
      dur <= 0 ->
        base

      resist?(victim_fighter, victim, level, damage, rng) ->
        Map.merge(base, resist_effect(victim, damage))

      true ->
        Map.put(base, :conditions, [
          {"poison",
           %{
             "level" => level,
             "name" => "蛇毒",
             "id" => "nature poison",
             "duration" => dur
           }}
        ])
        |> Map.put(:text, "$n脸色一变，只觉被咬中的地方一阵麻木。\n")
    end
  end

  # LPC: random(force/2) + force/2 >= p["level"] && neili > damage/5
  defp resist?(victim_fighter, victim, level, damage, rng) do
    force =
      Map.get(victim_fighter.skills || %{}, "force") ||
        Map.get(victim_fighter.skills || %{}, :force) || 0

    neili = vitals_of(victim, :neili)

    Engine.rand(rng, div(force, 2)) + div(force, 2) >= level and neili > div(damage, 5)
  end

  # LPC 四支：qi<150 / jing<60 / neili<damage/5+50 / 否则运功化解。
  defp resist_effect(victim, damage) do
    qi = vitals_of(victim, :qi)
    jing = vitals_of(victim, :jing)
    neili = vitals_of(victim, :neili)
    cost = div(damage, 5)

    cond do
      qi < 150 ->
        %{text: "你觉得伤口有些发麻，连忙运功化解，但是一时体力不支，难以施为。\n"}

      jing < 60 ->
        %{text: "你觉得伤口有些发麻，连忙运功化解，但是一时精神不济，难以施为。\n"}

      neili < cost + 50 ->
        %{text: "你觉得伤口有些发麻，连忙运功化解，但是一时内力不足，难以施为。\n"}

      true ->
        %{
          text: "你觉得被咬中的地方有些发麻，连忙运功化解毒性。\n",
          victim_neili: cost,
          victim_jing: 10,
          plain_damage: 20
        }
    end
  end

  defp vitals_of(victim, key) do
    vitals = Map.get(victim, :vitals) || %{}
    Map.get(vitals, key) || Map.get(vitals, to_string(key)) || 0
  end

  defp int(value) when is_integer(value), do: value
  defp int(_), do: 0
end
