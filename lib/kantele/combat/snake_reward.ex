defmodule Kantele.Combat.SnakeReward do
  @moduledoc """
  `inherit/char/snake.c die()` 的 GIFT_D 猎取奖励计算。

  原 LPC：

      if (ob->query("owner") == me->query("id") && me->query("combat_exp") <= 500000)
      {
          power = ob->query("power");
          if (power < 5) power = 5;
          if (power > 500) power = 500;
          GIFT_D->delay_bonus(me, (["prompt":"通过这次猎取" + ob->name() + HIG "的经历",
                                     "exp":random(power) + power,
                                     "pot":random(power / 3) + power / 3,
                                     "score":random(power / 4), ]));
      }

  ex 侧由 `Kantele.Character.CombatEvent.die/3` 在死亡进程算出 bonus，随
  `combat/enemy-died` 事件送到击杀者进程，与常规击杀奖励走同一落地通道。

  `owner` 是 LPC 捕兽夹（`clone/misc/bushoujia.c`）写进猎物的击杀者 id；
  端口里读 `meta.env["owner"]`（兼容 atom 键与 `meta.owner`）。没有 owner
  的野生蛇/舞蛇曲召出的蛇不发这笔奖励，与 LPC 一致。
  """

  alias Kantele.Combat.Engine
  alias Kantele.Util.ChineseNumber
  alias Kantele.World.Hunting
  alias Kantele.World.SnakeInit
  alias Kantele.Character.Stats

  @max_killer_exp 500_000
  @min_power 5
  @max_power 500

  @doc "LPC `snake->is_snake()`：与 `Kantele.World.SnakeInit.snake?/1` 同口径"
  def snake?(character), do: SnakeInit.snake?(character)

  @doc """
  计算蛇类猎取奖励；不满足 LPC 门控时返回 `%{}`（调用侧直接 `Map.merge`）。

  `rng` 用 `Kantele.Combat.Engine.rand/2` 的 LPC `random(n)` 语义（0..n-1）。
  """
  def bonus(victim, killer, rng \\ &:rand.uniform/1)

  def bonus(victim, killer, rng) do
    meta = Map.get(victim, :meta) || %{}
    owner = owner_of(meta)
    killer_id = id_of(killer)

    cond do
      not snake?(victim) ->
        %{}

      is_nil(owner) or is_nil(killer_id) ->
        %{}

      owner != killer_id ->
        %{}

      combat_exp_of(killer) > @max_killer_exp ->
        %{}

      true ->
        power = power_of(meta)
        pot_base = div(power, 3)
        score_base = div(power, 4)

        %{
          exp: power + Engine.rand(rng, power),
          potential: pot_base + Engine.rand(rng, pot_base),
          score: Engine.rand(rng, score_base),
          bonus_prompt: "通过这次猎取#{Map.get(victim, :name)}的经历"
        }
    end
  end

  @doc """
  蛇类死亡掉落（对应 LPC `inherit/char/snake.c::die()` 的 item1/item2/item3）。

  按 NPC meta 的 `drop_a`/`drop_b`/`drop_c`（UCL `id` 短名）与杀手 `hunting`
  技能掷骰，返回可掉落的 item_id 短名列表（如 `["sherou", "shedan"]`）。
  交给 `CombatEvent.die/3` 并入 reward `:drops`，由 `enemy_died/2` 直接进击杀者背包。

  LPC 原式：

      skill = me->query_skill("hunting", 1);
      if (ob->query("item1") && random(skill) > 10) { item1; item3 或 item2 二选一; }

  `rng.(n)` 约定返回 LPC `random(n)` 的 `[0, n-1]`；缺省用 `Hunting.lpc_rand/1`。
  """
  def drops(victim, killer, rng \\ nil) do
    meta = Map.get(victim, :meta) || %{}

    cond do
      not snake?(victim) ->
        []

      true ->
        case Hunting.drops_from_meta(meta) do
          nil -> []
          drops -> Hunting.roll(drops, hunting_skill(killer), rng)
        end
    end
  end

  defp hunting_skill(%{meta: %{stats: stats}}) when is_map(stats) do
    Stats.skill(stats, "hunting")
  end

  defp hunting_skill(%{skills: skills}) when is_map(skills) do
    Map.get(skills, "hunting") || Map.get(skills, :hunting) || 0
  end

  defp hunting_skill(_), do: 0

  @doc """
  按 `adm/daemons/giftd.c bonus/2` 的文案顺序拼出绿色奖励提示。

  LPC 在 prompt 后接 `HIG "，你获得了"`，只输出 exp/pot/score 三项，
  最后 `能力得到了提升。`；中文数字走 `Kantele.Util.ChineseNumber`。
  """
  def message(%{bonus_prompt: prompt} = bonus) when is_binary(prompt) do
    parts = []
    parts = append_part(parts, Map.get(bonus, :exp), "点经验、")
    parts = append_part(parts, Map.get(bonus, :potential), "点潜能、")
    parts = append_part(parts, Map.get(bonus, :score), "点江湖阅历、")

    body = prompt <> "，你获得了" <> Enum.join(parts) <> "能力得到了提升。\n"
    "{color foreground=\"green\"}#{body}{/color}"
  end

  def message(_), do: nil

  defp append_part(parts, amount, label) when is_integer(amount) and amount > 0 do
    parts ++ [ChineseNumber.to_chinese(amount) <> label]
  end

  defp append_part(parts, _amount, _label), do: parts

  # LPC `query("owner")`：UCL env 用字符串键落盘，测试/部分内部路径用 atom 键
  defp owner_of(meta) do
    env = Map.get(meta, :env) || Map.get(meta, "env") || %{}

    Map.get(env, "owner") || Map.get(env, :owner) ||
      Map.get(meta, :owner) || Map.get(meta, "owner")
  end

  # LPC `killer->query("id")`：CombatEvent 传来的是 Fighter 快照
  defp id_of(%{id: id}), do: id
  defp id_of(%{"id" => id}), do: id
  defp id_of(_), do: nil

  # LPC `me->query("combat_exp")`；Fighter 有现成字段，裸 map 从 meta.stats 兼容
  defp combat_exp_of(%{combat_exp: exp}) when is_integer(exp), do: exp

  defp combat_exp_of(%{meta: %{stats: %{combat_exp: exp}}}) when is_integer(exp), do: exp

  defp combat_exp_of(_), do: 0

  defp power_of(meta) do
    raw = Map.get(meta, :power) || Map.get(meta, "power") || 0
    value = if is_integer(raw), do: raw, else: 0
    min(max(value, @min_power), @max_power)
  end
end
