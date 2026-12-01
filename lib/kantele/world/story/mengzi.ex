defmodule Kantele.World.Story.Mengzi do
  @moduledoc """
  story:mengzi 老者以拳脚换《孟子》（LPC mengzi.c）

  与旧版「简化赠礼版」的区别：

  - **选人**（LPC `select_character`）：`literate<1` ∧ `!story/mengzi`
    （LPC 中的 `!doing` 在 ex 中不单独建模，视为不做限制）。
  - **效果**（LPC `give_gift`）：仅掉 `book/mengzi`，不落标记、无私发、无 rumor。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Character.Stats
  alias Kantele.World.Story.{Gift, Lines}

  @item "book/mengzi"
  @mark "story/mengzi"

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
          marks: marks(player)
        }
    end
  end

  @impl true
  def prompt(), do: "{color foreground=\"green\"}【故事传闻】{/color}"

  @impl true
  def step(_index, %{skip: true} = inner), do: {:done, inner}

  def step(index, inner) do
    lines = [
      "一名穿灰袍的老者缓缓走到$N面前，上上下下打量一番，忽然开口：这位侠士，老汉有本奇书相赠。",
      "$N一怔：老丈有何指教？",
      "老者捋着胡须：老汉生平最恨不识字之人，你若能把这本书读上一遍，老汉便将毕生所悟尽数传你。",
      "$N接过书，尚未翻开，书页间倏然涌出一道金光，直冲斗府。",
      {:action, fn -> grant(inner) end},
      "$N恍然四顾，那老者已不知何时不见了踪迹。"
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC give_gift：
  #     ob = new("/clone/book/mengzi"); ob->move(environment(me));
  #     tell_room(environment(me), "\n“啪”的一声，一本书掉到你面前。\n\n");
  #     （无标记、无私发、无 rumor）
  defp grant(inner) do
    case Gift.drop_to_room(inner[:room_id], @item, "\n“啪”的一声，一本书掉到你面前。\n\n") do
      :ok -> :ok
      _other -> :ok
    end

    nil
  end

  @doc false
  def eligible?(player) do
    stats = get_in_meta(player, :stats)
    meta = Map.get(player, :meta) || %{}
    marks = Map.get(meta, :marks) || %{}

    Stats.skill(stats, "literate") < 1 and
      not marked?(marks, @mark)
  end

  # ---- LPC select_character 的 Ex 等价（作用于 Presence 的裁剪快照）----

  defp get_in_meta(player, key) do
    case Map.get(player, :meta) do
      nil -> nil
      meta -> Map.get(meta, key)
    end
  end

  defp marked?(marks, key) do
    Map.get(marks, key) not in [nil, 0, false]
  end

  defp marks(player) do
    Map.get(Map.get(player, :meta) || %{}, :marks) || %{}
  end
end
