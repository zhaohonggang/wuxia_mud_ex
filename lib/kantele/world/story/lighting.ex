defmodule Kantele.World.Story.Lighting do
  @moduledoc """
  story:lighting 雷灾——九天玄雷劈下（LPC lighting.c）

  与旧版「简化赠礼版」的区别：

  - 旧版误掉 `gift/con2`，LPC 本**不赠物品**，已删除。
  - **选人**（LPC `select_character`）：`environment` 存在 ∧ `outdoors` ∧ `!story/lighting`
    （ex 中 `outdoors` 与 `!doing` 不单独建模，近似为有房间+未持标记）。
  - **效果**（LPC `random_gift` 三分支，与 feng 同结构，属性为 con）：
    - `gift/lighting 已持 或 !random(kar)` → 内层 `qi<1000 或 !random(kar)` → 昏倒
    - 外层 else → `con+1` 且 `gift/lighting+1`
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.World.Story.{Gift, Lines, PlayerEffect}

  @attr :con
  @mark "gift/lighting"

  @impl true
  def init_state() do
    case Gift.random_player(&eligible?/1) do
      nil ->
        %{skip: true}

      player ->
        %{
          name: player.name,
          id: player.id,
          room_id: player.room_id,
          qi: qi(player),
          kar: kar(player),
          marks: marks(player)
        }
    end
  end

  @impl true
  def prompt(), do: "{color foreground=\"red\"}【天灾人祸】{/color}"

  @impl true
  def step(_index, %{skip: true} = inner), do: {:done, inner}

  def step(index, inner) do
    lines = [
      "电母：这...这是啥？",
      "雷公：怎么了你？",
      "电母杏目圆睁：岂有此理！快说，你背地里都瞒着我干些什么？",
      "雷公：变态！",
      "电母：你...",
      "...",
      "嘿...",
      "哎呦...",
      "噼哑！！！！！！！！！！！~~~~~~~~~~",
      {:action, fn -> grant(inner) end}
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC random_gift：与 feng.c 同结构，属性为 con。
  defp grant(inner) do
    {effects, text} = outcome(inner)

    case PlayerEffect.find_player(inner[:id]) do
      nil ->
        nil

      _player ->
        if effects != [] do
          PlayerEffect.dispatch(inner[:id], effects)
        end

        text
    end
  end

  @doc false
  def outcome(inner, rng \\ &:rand.uniform/1) do
    kar = to_int(inner[:kar])
    marks = Map.get(inner, :marks) || %{}
    already = marked?(marks, @mark)
    name = inner[:name]

    cond do
      already or random_falsy?(rng, kar) ->
        if qi_low?(inner) or random_falsy?(rng, kar) do
          # 昏倒
          {
            [
              {:set_vitals, %{qi: 10, max_qi: 10, jing: 1, max_jing: 1}},
              {:faint}
            ],
            "{color foreground=\"red\"}#{name}一声惨叫，软软的倒了下去。{/color}"
          }
        else
          # 「有惊无险」
          {
            [],
            "{color foreground=\"red\"}#{name}有惊无险的避过了天灾，毫发无损。{/color}"
          }
        end

      true ->
        # 外层 else：con+1 + gift/lighting+1
        {
          [{:add, @attr, 1}, {:set_mark, @mark, 1}],
          "{color foreground=\"cyan\"}霎那间#{name}浑身火花四射，犹如天神一般，神威凛凛。{/color}"
        }
    end
  end

  # ---- LPC select_character 的 Ex 等价（作用于 Presence 的裁剪快照）----

  @doc false
  def eligible?(player) do
    # LPC select_character：environment 存在 ∧ outdoors ∧ !doing。
    # ex 中 outdoors/doing 不单独建模，近似为有房间。
    # 不查 story/lighting（该标记由效果层 set，select_character 不查）。
    is_binary(player.room_id)
  end

  defp qi(player) do
    vitals = Map.get(Map.get(player, :meta) || %{}, :vitals) || %{}
    to_int(Map.get(vitals, :qi))
  end

  defp kar(player) do
    stats = Map.get(Map.get(player, :meta) || %{}, :stats) || %{}
    to_int(Map.get(stats, :kar))
  end

  defp qi_low?(inner) do
    to_int(inner[:qi]) < 1000
  end

  defp random_falsy?(rng, n) when is_integer(n) and n > 0 do
    rng.(n) == 1
  end

  defp random_falsy?(_rng, 0), do: true
  defp random_falsy?(_rng, n) when is_integer(n) and n < 0, do: true

  defp marked?(marks, key) do
    Map.get(marks, key) not in [nil, 0, false]
  end

  defp marks(player) do
    Map.get(Map.get(player, :meta) || %{}, :marks) || %{}
  end

  defp to_int(n) when is_integer(n), do: n
  defp to_int(n) when is_float(n), do: trunc(n)

  defp to_int(n) when is_binary(n) do
    case Integer.parse(n) do
      {int, _} -> int
      :error -> 0
    end
  end

  defp to_int(_), do: 0
end
