defmodule Kantele.Character.DeathPenalty do
  @moduledoc """
  死亡惩罚与死亡保护（对应 LPC `adm/daemons/combatd.c:1930-2010` +
  `feature/skill.c:185`）。

  ## T1 死亡保护状态建模

  - `skybook/guard/death` —— 死亡保护丹计数（天书/文庙/武庙发放），存
    `meta.env["skybook/guard/death"]`（string-key，与 `skybook/tianlong/jiumozhi` 同构）。
  - `guard_death` —— 巫师死亡保护临时标记，存 `PlayerMeta` temp（`nodie` 命令写入）。
  - `skybook/no_death` —— 累计「受保护死亡」次数，存 `meta.env["skybook/no_death"]`。
  - `death` —— 生死玄关标志（打通后死亡掉技能概率递减），存 `meta.env[:death]`（原子键，
    与 `animaout` 一致；转世时由 `Reborn` 的 `@clear_env_keys` 清除）。

  ## T2 惩罚结算（纯函数 `penalize/2`）

  逐条对齐 `combatd.c:1937-2010`：

      shen        -= shen / 10
      max_neili   -= 20（不足 20 归 0）
      combat_exp  -= combat_exp * 3 / 100
      weiwang     -= weiwang / 10
      score       -= score / 10
      potential   若 > learned_points，则砍掉一半差额
      掉技能：未打通生死玄关 → 100%；已打通 → 按 combat_exp 分档（5 亿 0%…）

  受保护（`skybook/guard/death >= 1` 或 `guard_death`）→ 不扣属性，消耗一次保护
  （非巫师保护时 `guard/death -1`，两种保护都 `no_death +1`）。

  注：LPC `experience` / `learned_experience` 这对「体会」货币 EX 未建模
  （属技能学习的既有架构简化），故该项无对应字段，此处不处理。
  """

  alias Kantele.Admin.Access
  alias Kantele.Character.PlayerMeta
  alias Kantele.Combat.Skills

  @guard_death_key "skybook/guard/death"
  @no_death_key "skybook/no_death"

  # LPC combatd.c:1997-2005 生死玄关后的掉技能概率分档（按实战经验）
  @skill_loss_tiers [
    {50_000_000, 0},
    {30_000_000, 10},
    {20_000_000, 20},
    {15_000_000, 30},
    {10_000_000, 40},
    {5_000_000, 50}
  ]
  @skill_loss_default 70

  # ---------------------------------------------------------------------------
  # T1：死亡保护状态
  # ---------------------------------------------------------------------------

  @doc "死亡保护丹计数（`skybook/guard/death`）"
  def protection_count(character) do
    env = get_env(character)
    get_int(env, @guard_death_key)
  end

  @doc "受保护死亡累计（`skybook/no_death`）"
  def no_death_count(character) do
    env = get_env(character)
    get_int(env, @no_death_key)
  end

  @doc "巫师死亡保护（`guard_death` temp，`nodie` 写入）"
  def wizard_protected?(character) do
    truthy?(PlayerMeta.get_temp(character.meta, "guard_death"))
  end

  @doc "是否处于死亡保护（丹 >= 1 或巫师 temp）"
  def protected?(character) do
    protection_count(character) >= 1 or wizard_protected?(character)
  end

  @doc "是否已打通生死玄关（`meta.env[:death]`）"
  def death_gate?(character) do
    env = get_env(character)
    Map.get(env, :death, false) == true or Map.get(env, "death", false) == true
  end

  @doc "设置死亡保护丹计数（供天书/文庙/武庙发放）"
  def put_protection(character, count) when is_integer(count) do
    put_env(character, @guard_death_key, max(count, 0))
  end

  @doc "设置生死玄关标志（供 `death` 命令写入）"
  def put_death_gate(character, value \\ true) do
    put_env(character, :death, value)
  end

  # ---------------------------------------------------------------------------
  # T2：惩罚结算
  # ---------------------------------------------------------------------------

  @doc """
  对死亡角色执行惩罚结算，返回 `{character, outcome}`：

  - `:wizard`    —— 巫师，完全不惩罚（LPC `skill_death_penalty` 对 wizard 返回 0；
    属性扣减也一并不做，避免影响巫师调试）
  - `:protected` —— 有死亡保护，不扣属性，消耗一次保护
  - `:penalized` —— 已按公式扣属性，并按概率掉技能

  `rand_fn` 注入形如 `fn 100 -> 1 end` 可强制命中掉技能（返回 1..n 的均匀随机）。
  """
  def penalize(character, rand_fn \\ &:rand.uniform/1) do
    cond do
      Access.wizardp(character) -> {character, :wizard}
      protected?(character) -> {consume_protection(character), :protected}
      true -> {apply_penalty(character, rand_fn), :penalized}
    end
  end

  defp apply_penalty(character, rand_fn) do
    stats = character.meta.stats
    vitals = character.meta.vitals

    stats =
      stats
      |> penalize_stats()
      |> maybe_penalize_skills(character, rand_fn)

    vitals = penalize_vitals(vitals)

    %{character | meta: %{character.meta | stats: stats, vitals: vitals}}
  end

  defp penalize_stats(stats) do
    shen = get_int(stats, :shen)
    weiwang = get_int(stats, :weiwang)
    combat_exp = get_int(stats, :combat_exp)
    score = get_int(stats, :score)
    potential = get_int(stats, :potential)
    learned_points = get_int(stats, :learned_points)

    new_potential =
      if potential > learned_points do
        potential + div(learned_points - potential, 2)
      else
        potential
      end

    %{
      stats
      | shen: shen - div(shen, 10),
        weiwang: weiwang - div(weiwang, 10),
        combat_exp: combat_exp - div(combat_exp * 3, 100),
        score: score - div(score, 10),
        potential: new_potential
    }
  end

  defp penalize_vitals(vitals) do
    max_neili = get_int(vitals, :max_neili)
    %{vitals | max_neili: if(max_neili >= 20, do: max_neili - 20, else: 0)}
  end

  defp maybe_penalize_skills(stats, character, rand_fn) do
    flag = skill_loss_chance(character)

    # LPC `random(100) < flag`：rand_fn.(100) 返回 1..100，减 1 得 0..99
    if rand_fn.(100) - 1 < flag do
      skills = Map.get(stats, :skills) || %{}
      {new_skills, _learned} = Skills.skill_death_penalty(skills, %{})
      %{stats | skills: new_skills}
    else
      stats
    end
  end

  @doc "掉技能概率：未打通生死玄关 → 100；已打通 → 按实战经验分档"
  def skill_loss_chance(character) do
    if death_gate?(character) do
      combat_exp = get_int(character.meta.stats, :combat_exp)

      Enum.find_value(@skill_loss_tiers, @skill_loss_default, fn {threshold, flag} ->
        if combat_exp >= threshold, do: flag
      end)
    else
      100
    end
  end

  # ---------------------------------------------------------------------------
  # 保护消耗
  # ---------------------------------------------------------------------------

  defp consume_protection(character) do
    # LPC combatd.c:2004-2008：
    #   if (!guard_death temp) guard/death -= 1;
    #   no_death += 1;
    character =
      if wizard_protected?(character) do
        character
      else
        put_env(character, @guard_death_key, max(protection_count(character) - 1, 0))
      end

    put_env(character, @no_death_key, no_death_count(character) + 1)
  end

  # ---------------------------------------------------------------------------
  # 辅助
  # ---------------------------------------------------------------------------

  defp get_env(character) do
    Map.get(character.meta, :env) || %{}
  end

  defp put_env(character, key, value) do
    meta = character.meta
    env = Map.put(get_env(character), key, value)
    %{character | meta: %{meta | env: env}}
  end

  defp get_int(map, key) when is_map(map) do
    case Map.get(map, key) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true
end
