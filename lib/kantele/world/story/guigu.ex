defmodule Kantele.World.Story.Guigu do
  @moduledoc """
  story:guigu 千年前枯骨旁的头骨与《鬼谷神算》（LPC guigu.c）

  与旧版「简化赠礼版」的区别：

  - **选人**（LPC `select_character`）：`literate>50` ∧ `!story/guigu`
    （LPC 中的 `!doing` 在 ex 中不单独建模，视为不做限制）。
  - **效果**（LPC `give_gift`）：掉 `clone_lib:guigu`（LPC `/clone/book/guigu`）
    → rumor「听说X捡到了奇书《鬼谷神算》。」
    （不落标记，无私发文本）。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.World.Story.{Gift, Lines}

  @item "clone_lib:guigu"
  @mark "story/guigu"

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
  def prompt(), do: "{color foreground=\"white\"}【悠悠传奇】{/color}"

  @impl true
  def step(_index, %{skip: true} = inner), do: {:done, inner}

  def step(index, inner) do
    lines = [
      "三军蜿蜒而行。",
      "“嗯？那写了什么？”",
      "小兵：报告军师，上面写着“落鸡坡”三个字。",
      "庞统：嗯... 不好！我的外号是小鸡，这里大大的不吉利，火速撤退！",
      "“轰！隆隆！”",
      "张任：嘿嘿！庞统，哪儿跑？以为我们四川这儿想来就来，想走就走？",
      "庞统：魏延将军呢？",
      "小兵：报告军师，魏延将军在前头，已经出谷了。",
      "庞统：黄忠将军呢？",
      "小兵：报告军师，黄老将军在后头，还没有入谷。",
      "庞统：他奶奶的，就我一个不紧不慢，恰好赶在中间！",
      "张任：放箭！",
      "箭如雨下",
      "庞统翻翻白眼，倒在地上，口中吐出两口鲜血，死了。",
      "......",
      "一年过去了...",
      "十年过去了...",
      "一百年过去了...",
      "一千年过去了...",
      "$N漫步在山间... 咦？这是什么？",
      "乱堆从中一堆枯骨，中间好像有本书？",
      "$N翻了出来，发现这本书似乎不是一般的材料书写的。",
      "“好像很值钱呀”，让我看看....",
      "“嗯？鬼谷神算？”",
      {:action, fn -> grant(inner) end}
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
