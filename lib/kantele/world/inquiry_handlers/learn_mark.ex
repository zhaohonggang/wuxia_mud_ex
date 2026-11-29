defmodule Kantele.World.InquiryHandlers.LearnMark do
  @moduledoc """
  「问询成功即写 can_learn 标记」类处理器（`kind = "learn_mark"`）。

  对应 LPC `hetieshou.c:753-786` 的 `ask_skill6`：

  - 已有 `can_learn/qianzhu-wandushou` → “我不是已经告诉过你了吗？”；
  - `combat_exp < min_exp` / `score < min_score` / `shen > max_shen` → 逐字拒绝；
  - 成功写标记、提升 `improve_skills`（默认 `martial-cognize`），私发 `learned`。

  UCL 配置：

      kind = "learn_mark"
      mark = "can_learn/qianzhu-wandushou"
      min_exp = 1000000
      min_exp_deny = "..."
      min_score = 100000
      score_deny = "..."
      max_shen = -200000
      max_shen_deny = "..."
      already = "..."
      learned = "..."
      improve_skills = ["martial-cognize"]
  """

  import Kalevala.Character.Conn, only: [render: 4, prompt: 4, put_character: 2]

  alias Kantele.Character.CommandView
  alias Kantele.Character.LearnGate
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records

  def run(conn, config, data) when is_map(config) and is_map(data) do
    character = current(conn)

    cond do
      Map.get(data, :asker_id) != character.id ->
        conn

      not is_binary(Map.get(config, "mark")) ->
        conn

      marked?(character, config["mark"]) ->
        reply(conn, text(config, "already", "我不是已经告诉过你了吗？"))

      exp(character) < int(config, "min_exp", 0) ->
        reply(conn, text(config, "min_exp_deny", "你现在经验太浅，何必来这凑热闹？"))

      score(character) < int(config, "min_score", 0) ->
        reply(conn, text(config, "score_deny", "你的江湖阅历还不够，以后再来找我吧。"))

      shen_too_high?(character, config) ->
        reply(conn, text(config, "max_shen_deny", "哼！你这样心慈手软能干成什么事？你不学也罢！"))

      true ->
        meta = PlayerMeta.put_mark(character.meta, config["mark"], 1)
        stats = improve_all(character.meta.stats, Map.get(config, "improve_skills") || [])
        character = %{character | meta: %{meta | stats: stats}}
        Records.save(character)

        conn
        |> put_character(character)
        |> reply(text(config, "learned", "你得到了学习「千蛛万毒手」的机会。"))
    end
  end

  def run(conn, _config, _data), do: conn

  defp current(%{character: character}), do: character

  defp marked?(character, mark) do
    Map.get(character.meta.marks || %{}, mark)
  end

  defp exp(character), do: Map.get(character.meta.stats || %{}, :combat_exp) || 0
  defp score(character), do: Map.get(character.meta.stats || %{}, :score) || 0
  defp shen(character), do: Map.get(character.meta.stats || %{}, :shen) || 0

  defp shen_too_high?(character, config) do
    case Map.get(config, "max_shen") do
      max when is_integer(max) -> shen(character) > max
      _ -> false
    end
  end

  defp improve_all(stats, skills) when is_list(skills) do
    Enum.reduce(skills, stats, fn
      skill, acc when is_binary(skill) and byte_size(skill) > 0 ->
        {acc, _} = LearnGate.improve_skill(acc, skill)
        acc

      _, acc ->
        acc
    end)
  end

  defp improve_all(stats, _), do: stats

  defp int(config, key, default) do
    case Map.get(config, key) do
      n when is_integer(n) -> n
      _ -> default
    end
  end

  defp text(config, key, default) do
    case Map.get(config, key) do
      value when is_binary(value) and byte_size(value) > 0 -> value
      _ -> default
    end
  end

  defp reply(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text <> "\n"})
    |> prompt(CommandView, "prompt", %{})
  end
end
