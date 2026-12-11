defmodule Kantele.Combat.Skills.DaojianGuizhen do
  @moduledoc """
  刀剑归真（对照 `kungfu/skill/daojian-guizhen.c`）

  刀剑双修载体：`valid_enable("blade")` / `valid_enable("sword")` / `valid_enable("parry")`。

  绝招实现见 `lib/kantele/combat/skills/performs/daojian_guizhen/`。

  核对说明：
  - LPC `valid_learn` 已迁移：性格须为「光明磊落」或「国士无双」/ int>=35 / dex>=25 /
    martial-cognize>=250 / max_neili>=4500 / sword>=250 且 blade>=250 /
    「刀剑均低于本技能」/「其一低于本技能」两道根基门；
  - LPC 首门「须持剑或持刀」未写入 `valid_learn`（`character` 快照不含持械信息），
    且 LPC `practice_skill` 亦未复查武器，故该门当前**无执行点**（已知差异）；
  - LPC 第二门「性格须为『光明磊落』或『国士无双』」现由 `meta.character`
    （LPC `query("character")`，见 `Kantele.Character.PlayerMeta`）承载，**已迁移**；
  - LPC 末门允许 `ultrap(me)` 且刀剑均 >=320 时只需其一达标；`ultrap` 已由
    `Kantele.Character.Reborn.ultrap?/1`（LPC `opinion/ultra`）忠实建模，本门按
    `if (!ultrap(me) || lvls < 320 || lvlb < 320)` 逐条对齐；
  - LPC `practice_skill` 已迁移：qi 85 / neili 85；
  - 招式表未建模。
  """

  use Kantele.Combat.Skill

  # LPC daojian-guizhen.c: string main_skill() { return "daojian-guizhen"; }
  @impl true
  def main_skill, do: "daojian-guizhen"

  alias Kantele.Character.Stats

  alias Kantele.Character.Reborn

  alias Kantele.Combat.Skill

  @impl true
  def id(), do: "daojian-guizhen"

  # LPC daojian-guizhen.c mapping sub_skills：技能升级时整表失效，需重新演练合成。
  @sub_skills ~w(miaojia-jian hujia-daofa)

  @impl true
  def skill_improved(stats) do
    Enum.reduce(@sub_skills, stats, fn name, acc -> Stats.delete_skill(acc, name) end)
  end

  # LPC `hit_ob(me, victim, damage_bonus)`（kungfu/skill/daojian-guizhen.c:271）
  #
  # 三道门：`damage<150` / `damage/4 < 对手 int` / 没有
  # `query_temp("daojian-guizhen/max_pfm")` 标记。标记由绝招「天下有血」
  # （`daojian-guizhen/xue.c:67`）在 9 击期间 set、打完 delete；EX 的
  # xue.ex 经 `combat/perform-feedback` 写 `meta.temp`，由 `Fighter.temp` 带到
  # 防守方进程的 hit_ob。门未过时 LPC 无 return（mixed 默认 0）→ 无任何效果。
  @msg_a "只听「噗嗤」一声，一股鲜血至$n胸前射出。\n"
  @msg_b "霎时只见寒光一闪，一柱鲜血至$n胸前射出。\n"

  @impl true
  def hit_ob(attacker, victim, damage, _factor, rng) do
    temp = Map.get(attacker, :temp) || %{}

    if damage < 150 or div(damage, 4) < (Map.get(victim, :int) || 0) or
         not truthy_temp?(Map.get(temp, "daojian-guizhen/max_pfm")) do
      {0, nil}
    else
      text = if Skill.lpc_random(rng, 2) == 1, do: @msg_a, else: @msg_b
      {div(damage - 80, 2), text, [], %{}}
    end
  end

  defp truthy_temp?(value), do: value not in [nil, false, 0]

  @impl true
  def valid_enable(usage), do: usage in ["blade", "sword", "parry"]

  @impl true
  def valid_learn(stats, character) do
    max_neili = max_neili_of(character)
    self_lvl = Stats.skill(stats, id())
    sword = Stats.skill(stats, "sword")
    blade = Stats.skill(stats, "blade")
    personality = personality_of(character)

    cond do
      # 源：`query("character") != "光明磊落" && != "国士无双"`（薪有所属加的国士无双分支）
      personality != "光明磊落" and personality != "国士无双" ->
        {:error, "你练习了半天，心中暗道：什么刀剑合一，竟如此难练，这东西不练也罢。\n"}

      Stats.int(stats) < 35 ->
        {:error, "你研究了半天，却只感剑法和刀法毫无牵连，看来是自己天资不足。\n"}

      Stats.dex(stats) < 25 ->
        {:error, "你研究了半天，只觉依自己的身法灵动性，根本无法修习这门武功。\n"}

      Stats.skill(stats, "martial-cognize") < 250 ->
        {:error, "你觉得苗家剑法和胡家刀法都极其深奥，依照自己武学修养难以理解。\n"}

      not is_nil(max_neili) and max_neili < 4500 ->
        {:error, "你的内力太弱，无法将苗家剑法和胡家刀法二者合一学习。\n"}

      sword < 250 or blade < 250 ->
        {:error, "你的刀剑根基火候不足，难以修炼刀剑归真。\n"}

      sword < self_lvl and blade < self_lvl ->
        {:error, "你的刀剑根基火候不足，无法领会更高深的刀剑归真。\n"}

      sword < self_lvl or blade < self_lvl ->
        # 源：`if (!ultrap(me) || lvls < 320 || lvlb < 320)` 才拒；大宗师且刀剑
        # 均 >=320 时只需其一支持即可。
        if not Reborn.ultrap?(character) or sword < 320 or blade < 320 do
          {:error, "你的刀法或剑法火候不足，无法领会更高深的刀剑归真。\n"}
        else
          :ok
        end

      true ->
        :ok
    end
  end

  defp max_neili_of(%{meta: %{vitals: %{max_neili: max_neili}}}) when is_integer(max_neili),
    do: max_neili

  defp max_neili_of(_), do: nil

  # LPC `me->query("character")`：天性/人格（PlayerMeta.character；未设 → nil，等价 LPC 0）
  defp personality_of(%{meta: meta}) when is_map(meta), do: Map.get(meta, :character)
  defp personality_of(_character), do: nil

  @doc "练招消耗：LPC practice_skill 扣 qi 85 / neili 85"
  @impl true
  def practice_cost(), do: %{qi: 85, neili: 85}

  @impl true
  def practice_check(character) do
    cond do
      Skill.wielded_skill_type(character) not in ["sword", "blade"] ->
        {:error, "你必须先找一柄剑或一柄刀才能够练习。\n"}

      character.meta.vitals.qi < 100 ->
        {:error, "你的体力不够练刀剑归真。\n"}

      character.meta.vitals.neili < 100 ->
        {:error, "你的内力不够练刀剑归真。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def perform_list() do
    %{
      "daojian" => Kantele.Combat.Skills.Performs.DaojianGuizhen.Daojian,
      "xue" => Kantele.Combat.Skills.Performs.DaojianGuizhen.Xue
    }
  end
end
