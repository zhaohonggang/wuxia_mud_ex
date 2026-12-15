defmodule Kantele.Character.LandscapeRewardEvent do
  @moduledoc """
  景观事件在玩家进程内的奖励/传闻落地（对应 LPC 五个 event 脚本的 `do_bonus` /
  `MAP_D->record_rumor`）。

  守护进程只负责挑选在线玩家并投递本事件；`meta` 只能由角色进程安全修改并落盘，
  所以奖励、技能门槛、`can_perform` 绝技、地图册传闻都在这里执行。

  效果词汇（由 `Kantele.World.LandscapeEvent` 产出）：

    * `{:add_potential, n}` / `{:add_combat_exp, n}` —— LPC `add("potential"/"combat_exp", n)`
    * `{:improve_potential, n}` —— LPC `improve_potential(n)`（受 `potential_limit` 限制）
    * `{:improve_experience, n}` —— LPC `improve_experience(n)`（LPC `user.c` 独立成长曲线，
      EX 以 `meta.env[:experience]` / `[:learned_experience]` 保存）
    * `{:lpc_improve_skill, skill}` —— LPC `improve_skill(skill, 大量经验)`，单次最多 +1
    * `{:set_skill_if_at_least, skill, level}` —— LPC `set_skill(skill, lvl+1)` 且 lvl 达标
    * `{:learn_perform_if, skill, level, env_key, perform_id, text}`
    * `{:record_rumor, topic, detail}` —— LPC `MAP_D->record_rumor`
    * `{:text, text}` —— LPC `tell_object`

  """
  import Kalevala.Character.Conn

  alias Kantele.Character.CommandView
  alias Kantele.Character.LearnGate
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats

  @doc "事件 topic（供守护进程与测试引用）"
  def topic, do: "character/landscape_reward"

  @doc "角色进程内执行一批景观奖励"
  def run(conn, %{data: data}) do
    original = current(conn)
    {character, private_texts} = apply_effects(original, Map.get(data, :effects, []))

    if character != original do
      Records.save(character)
    end

    text = Map.get(data, :text, "")
    texts = (if is_binary(text) and text != "", do: [text], else: []) ++ private_texts

    conn =
      Enum.reduce(texts, put_character(conn, character), fn line, acc ->
        render(acc, CommandView, "text", %{text: line})
      end)

    prompt(conn, CommandView, "prompt", %{})
  end

  def run(conn, _event), do: conn

  # put_character/2 只写 private.update_character；本事件一次性算完角色再写回，
  # 不依赖 conn.character 的中途变化。
  defp current(conn), do: conn.private.update_character || conn.character

  defp apply_effects(character, effects) when is_list(effects) do
    Enum.reduce(effects, {character, []}, fn effect, {character, texts} ->
      apply_effect(character, effect, texts)
    end)
  end

  # ---- 成长奖励 ----

  defp apply_effect(character, {:add_potential, amount}, texts) when is_integer(amount) do
    meta = character.meta
    stats = Stats.add_potential(meta.stats, amount)
    {%{character | meta: %{meta | stats: stats}}, texts}
  end

  defp apply_effect(character, {:add_combat_exp, amount}, texts) when is_integer(amount) do
    meta = character.meta
    exp = max(0, (meta.stats.combat_exp || 0) + amount)
    stats = %{meta.stats | combat_exp: exp}
    {%{character | meta: %{meta | stats: stats}}, texts}
  end

  defp apply_effect(character, {:improve_potential, amount}, texts) when is_integer(amount) do
    meta = character.meta
    stats = Stats.improve_potential(meta.stats, amount, character)
    {%{character | meta: %{meta | stats: stats}}, texts}
  end

  defp apply_effect(character, {:improve_experience, amount}, texts) when is_integer(amount) do
    meta = character.meta
    env = meta.env || %{}
    learned = int_value(env_get(env, :learned_experience))
    limit = experience_limit(meta.stats, env, learned)
    current_exp = int_value(env_get(env, :experience))
    gained = min(max(amount, 0), max(limit - current_exp, 0))
    new_env = Map.put(env, :experience, current_exp + gained)
    {%{character | meta: %{meta | env: new_env}}, texts}
  end

  defp apply_effect(character, {:lpc_improve_skill, skill}, texts) when is_binary(skill) do
    meta = character.meta
    {stats, _improved?} = LearnGate.improve_skill(meta.stats, skill)
    {%{character | meta: %{meta | stats: stats}}, texts}
  end

  defp apply_effect(character, {:set_skill_if_at_least, skill, level}, texts)
       when is_binary(skill) and is_integer(level) do
    meta = character.meta

    stats =
      if Stats.skill(meta.stats, skill) >= level do
        Stats.set_skill(meta.stats, skill, level + 1)
      else
        meta.stats
      end

    {%{character | meta: %{meta | stats: stats}}, texts}
  end

  defp apply_effect(
         character,
         {:learn_perform_if, skill, level, env_key, perform_id, text},
         texts
       )
       when is_binary(skill) and is_integer(level) and is_binary(env_key) and
              is_binary(perform_id) and is_binary(text) do
    meta = character.meta
    env = meta.env || %{}

    cond do
      Stats.skill(meta.stats, skill) < level ->
        {character, texts}

      truthy(env_get(env, env_key)) ->
        {character, texts}

      true ->
        stats = Stats.learn_perform(meta.stats, perform_id)
        env = Map.put(env, env_key, 1)
        {%{character | meta: %{meta | stats: stats, env: env}}, texts ++ [text]}
    end
  end

  # ---- 地图册传闻 ----

  defp apply_effect(character, {:record_rumor, topic, detail}, texts)
       when is_binary(topic) and is_binary(detail) do
    meta = character.meta
    env = meta.env || %{}

    cond do
      not out_family?(meta) ->
        {character, texts}

      is_map(env_get(env, topic)) ->
        {character, texts}

      Map.has_key?(rumor_map(env), topic) ->
        {character, texts}

      true ->
        rumor = Map.put(rumor_map(env), topic, detail)
        new_env = Map.put(env, :rumor, rumor)
        text = "你掏出地图册，翻到最后面，写下了有关『#{topic}』的记录。\n"
        {%{character | meta: %{meta | env: new_env}}, texts ++ [text]}
    end
  end

  defp apply_effect(character, {:text, text}, texts) when is_binary(text),
    do: {character, texts ++ [text]}

  defp apply_effect(character, _unknown, texts), do: {character, texts}

  # ---- helpers ----

  defp rumor_map(env) do
    case env_get(env, :rumor) do
      map when is_map(map) -> map
      _ -> %{}
    end
  end

  defp out_family?(meta) do
    env = meta.env || %{}
    truthy(env_get(env, :out_family)) or truthy(env_get(env, "out_family")) or
      truthy(PlayerMeta.mark(meta, "out_family")) or truthy(PlayerMeta.mark(meta, :out_family))
  end

  defp env_get(env, key), do: Map.get(env || %{}, key)

  defp truthy(nil), do: false
  defp truthy(false), do: false
  defp truthy(0), do: false
  defp truthy(_), do: true

  defp int_value(value) when is_integer(value), do: value
  defp int_value(value) when is_float(value), do: trunc(value)

  defp int_value(value) when is_binary(value) do
    case Integer.parse(String.trim(value)) do
      {parsed, _} -> parsed
      _ -> 0
    end
  end

  defp int_value(_), do: 0

  # LPC `query_experience_limit()`（clone/user/user.c:533-570），保留原版
  # `if (p > 80000) p = 8000;` 的上限写法，不用"看起来合理"的 80000。
  defp experience_limit(stats, env, learned) do
    base =
      cond do
        truthy(env_get(env, :reborn)) -> 200_000
        ultrap?(env) -> 100_000
        true -> score_limit(int_value(stats.score))
      end

    base + learned
  end

  defp ultrap?(env) do
    truthy(env_get(env, :ultrap)) or truthy(env_get(env, :"opinion/ultra")) or
      truthy(env_get(env, "opinion/ultra"))
  end

  defp score_limit(score) do
    p =
      cond do
        score < 1000 -> div(score, 2)
        score < 3000 -> div(score, 4) + 250
        score < 11000 -> div(score - 300, 8) + 1000
        true -> div(score - 1100, 16) + 2000
      end

    if p > 80_000, do: 8_000, else: p
  end
end
