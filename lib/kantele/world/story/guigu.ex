defmodule Kantele.World.Story.Guigu do
  @moduledoc """
  story:guigu 千年前枯骨旁的头骨与《鬼谷神算》（LPC guigu.c）

  与旧版「简化赠礼版」的区别：

  - **选人**（LPC `select_character`）：`literate>50` ∧ `!story/guigu`
    （LPC 中的 `!doing` 在 ex 中不单独建模，视为不做限制）。
  - **效果**（LPC `give_gift`）：掉 `book/guigu` → rumor「听说X捡到了奇书《鬼谷神算》。」
    （不落标记，无私发文本）。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.World.Story.{Gift, Lines}

  @item "book/guigu"
  @mark "story/guigu"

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
  def prompt(), do: "{color foreground=\"white\"}【悠悠传奇】{/color}"

  @impl true
  def step(_index, %{skip: true} = inner), do: {:done, inner}

  def step(index, inner) do
    lines = [
      "是谁留下这本宋朝的《鬼谷子》呢？也就是后来的《鬼谷神算》，传说千年前埋在这枯骨之旁。",
      "故事还要从《鬼谷神算》说起……却道是一片迷离的往事。",
      "《鬼谷神算》云集了历代高僧大德毕生的心血，这本书原名顶佛，後世好事者改名鬼谷，讹传开来。",
      "寂寞天星之道，幽幽千古，几多禁令皆在这本书间化作泡影。",
      "据说得到此书的$N，只要潜心诵读，便可窥见天机，占卜算命样样精通。",
      "据说此书经百年沧海桑田、群雄冶炼，方成为如今这本通体清光流转的奇书。",
      {:action, fn -> grant(inner) end},
      "所谓世外高人，大约就是这般，把奇书随手赠人，飘然而去。"
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC give_gift：
  #     ob = new("/clone/book/guigu"); ob->move(environment(me));
  #     tell_room(environment(me), "\n“啪”的一声，一本古书掉到你面前。\n\n");
  #     CHANNEL_D->do_channel(this_object(), "rumor",
  #         "听说" + ob->name(1) + "捡到了奇书《鬼谷神算》。");
  defp grant(inner) do
    case Gift.drop_to_room(inner[:room_id], @item, "\n“啪”的一声，一本古书掉到你面前。\n\n") do
      :ok -> :ok
      _other -> :ok
    end

    Communication.announce("rumor", "听说#{inner[:name]}捡到了奇书《鬼谷神算》。\n")

    nil
  end

  @doc false
  def eligible?(player) do
    stats = get_in_meta(player, :stats)
    meta = Map.get(player, :meta) || %{}
    marks = Map.get(meta, :marks) || %{}

    Stats.skill(stats, "literate") > 50 and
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
