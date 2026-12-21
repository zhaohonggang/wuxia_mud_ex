defmodule Kantele.World.Story.Mengzi do
  @moduledoc """
  story:mengzi 老者以拳脚换《孟子》（LPC mengzi.c）

  与旧版「简化赠礼版」的区别：

  - **选人**（LPC `select_character`）：`literate<1` ∧ `!story/mengzi`
    （LPC 中的 `!doing` 在 ex 中不单独建模，视为不做限制）。
  - **效果**（LPC `give_gift`）：仅掉 `clone_lib:mengzi`（LPC `/clone/book/mengzi`），
    不落标记、无私发、无 rumor。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Character.Stats
  alias Kantele.World.Story.{Gift, Lines}

  @item "clone_lib:mengzi"
  @mark "story/mengzi"

  @doc false
  def item_id, do: @item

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
      "大旱，民饥。",
      "流民如潮。",
      "$N架起大锅，在路边舍粥。",
      "天色渐晚，眼见锅中粥将罄。",
      "只见路边摇摇晃晃走过来一人。",
      "$N勺起最后一碗粥，就道：“嗟...”",
      "猛然间发现那人头戴纶巾，虽然破旧，却是整整齐齐。",
      "$N心中暗道：可不要是一个书呆子，让我这最后一碗粥送不出去。",
      "想到这里，便将那个嗟字暗自吞下肚子，客气道：“这位先生，可能赏脸饮碗粥。”",
      "那人看了看$N，感激道：“一路上我为了这骨气忍饥挨饿，想不到终于遇到这位贤人。”",
      "$N暗道：果然是个书呆子，还好，还好。",
      "...",
      "那人喝完粥，掏出一本破破烂烂的书，递给$N。",
      "$N：...",
      "那人道：“承蒙赐粥，无以相赠，这本孟子送送给先生吧。”",
      "......",
      "眼见那人蹒跚而去，$N翻了翻手中的书，苦笑不止。",
      "“我大字不识一个，要这破书作甚？”想到这里，$N把书随手一丢，收起锅走路。",
      {:action, fn -> grant(inner) end}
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
