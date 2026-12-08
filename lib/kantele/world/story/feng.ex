defmodule Kantele.World.Story.Feng do
  @moduledoc """
  story:feng 风灾——风伯过境，卷起漫天风沙（LPC feng.c）

  与旧版「简化赠礼版」的区别：

  - 旧版误掉 `gift/dex2`，LPC 本**不赠物品**，已删除。
  - **选人**（LPC `select_character`）：`environment` 存在 ∧ `outdoors` ∧ `!story/feng`
    （ex 中 `outdoors` 与 `!doing` 不单独建模，近似为有房间+未持标记）。
  - **效果**（LPC `random_gift` 三分支）：
    - `gift/feng 已持 或 !random(kar)` → 内层 `qi<1000 或 !random(kar)` → 昏倒
      （set_vitals qi=10/max_qi=10/jing=1/max_jing=1 + {:faint}），否则「有惊无险」
    - 外层 else → `dex+1` 且 `gift/feng+1`
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.World.Story.{Gift, Lines, PlayerEffect}

  @attr :dex
  @mark "gift/feng"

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
      "路人：这位大哥，这附近最近有什么奇怪的事情发生吗？",
      "樵夫：听说最近东边的湖畔经常会飞来一只凤凰。",
      "路人：原来真有这事....",
      "樵夫：唉！又是个来送死的。",
      "路人：听说上回老五看到了凤凰起舞，结果身法大涨，现在寻常人都打不过他了。",
      "......",
      "湖边，凤凰看着水中的倒影，陶醉在自己的美丽中，翩翩起舞。",
      "周围随着凤舞刮起了旋风。",
      "呼~~~~~~~~",
      {:action, fn -> grant(inner) end}
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC random_gift：
  #     int kar = ob->query_kar();
  #     if (query("gift/feng", ob) || !random(kar)) {
  #         if (ob->query("qi") < 1000 || !random(kar)) {
  #             ob->set("qi", 10); ob->set("eff_qi", 10);
  #             ob->set("jing", 1); ob->set("eff_jing", 1);
  #             ob->unconcious();
  #         } else {
  #             tell_object(ob, "有惊无险\n");
  #         }
  #     } else {
  #         ob->add("dex", 1);
  #         ob->add("gift/feng", 1);
  #     }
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
      # 外层：gift/feng 已持 或 !random(kar)
      already or random_falsy?(rng, kar) ->
        # 内层：qi<1000 或 !random(kar)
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
        # 外层 else：dex+1 + gift/feng+1
        {
          [{:add, @attr, 1}, {:set_mark, @mark, 1}],
          "{color foreground=\"green\"}听说#{name}无意中看到了凤凰起舞。{/color}"
        }
    end
  end

  # ---- LPC select_character 的 Ex 等价（作用于 Presence 的裁剪快照）----

  @doc false
  def eligible?(player) do
    # LPC select_character：environment 存在 ∧ outdoors ∧ !doing。
    # ex 中 outdoors/doing 不单独建模，近似为有房间。
    # 不查 story/feng（该标记由效果层 set，select_character 不查）。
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

  # !random(kar)：LPC random(kar) 返回 0..kar-1，0 为假；!random(kar) 取真当 random 为 0。
  # ex 中 :rand.uniform(n) 返回 1..n，1 对应 LPC 的 0。kar<=0 时视为 random(0)=0，!0 为真。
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
