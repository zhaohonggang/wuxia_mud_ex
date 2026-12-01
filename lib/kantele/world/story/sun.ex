defmodule Kantele.World.Story.Sun do
  @moduledoc """
  story:sun 日灾——九日并出，火弹坠地（LPC sun.c）

  与旧版「简化赠礼版」的区别：

  - 旧版误掉 `gift/str2`，LPC 本**不赠物品**，已删除。
  - **选人**（LPC `select_character`）：`environment` 存在 ∧ `outdoors` ∧ `!story/sun`
    （ex 中 `outdoors` 与 `!doing` 不单独建模，近似为有房间+未持标记）。
  - **效果**（LPC `random_gift` 三分支，与 feng 同结构，属性为 str）：
    - `gift/sun 已持 或 !random(kar)` → 内层 `qi<1000 或 !random(kar)` → 昏倒
    - 外层 else → `str+1` 且 `gift/sun+1`
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.World.Story.{Lines, PlayerEffect}

  @attr :str
  @mark "gift/sun"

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
      "晴空万里，忽然间天上竟多出了九个太阳，烤得大地滋滋冒烟。",
      "$N抬头望去，只见一轮烈阳越滚越大，猛地朝头顶坠了下来！",
      "后羿弯弓搭箭，「嗖」的一声，射落其中一枚火弹，余火残光洒落人间。",
      "火光收歇，/$N脚边的焦土里，却透出一点温润的光。",
      "你俯身看去，竟是一颗被烈火淬炼过的丹药。",
      {:action, fn -> grant(inner) end}
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC random_gift：与 feng.c 同结构，属性为 str。
  defp grant(inner) do
    {effects, text} = outcome(inner)

    case PlayerEffect.dispatch(inner[:id], effects) do
      :sent ->
        case text do
          nil -> :ok
          t -> PlayerEffect.dispatch(inner[:id], [{:text, t}])
        end

      :offline ->
        :ok
    end

    nil
  end

  @doc false
  def outcome(inner, rng \\ &:rand.uniform/1) do
    kar = to_int(inner[:kar])
    marks = Map.get(inner, :marks) || %{}
    already = marked?(marks, @mark)

    cond do
      already or random_falsy?(rng, kar) ->
        if qi_low?(inner) or random_falsy?(rng, kar) do
          # 昏倒
          {
            [
              {:set_vitals, %{qi: 10, max_qi: 10, jing: 1, max_jing: 1}},
              {:faint}
            ],
            nil
          }
        else
          # 「有惊无险」
          {
            [],
            "{color foreground=\"yellow\"}有惊无险{/color}\n"
          }
        end

      true ->
        # 外层 else：str+1 + gift/sun+1
        {
          [{:add, @attr, 1}, {:set_mark, @mark, 1}],
          nil
        }
    end
  end

  # ---- LPC select_character 的 Ex 等价（作用于 Presence 的裁剪快照）----

  @doc false
  def eligible?(player) do
    # LPC select_character：environment 存在 ∧ outdoors ∧ !doing。
    # ex 中 outdoors/doing 不单独建模，近似为有房间。
    # 不查 story/sun（该标记由效果层 set，select_character 不查）。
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
