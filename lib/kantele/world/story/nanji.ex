defmodule Kantele.World.Story.Nanji do
  @moduledoc "story:nanji 赤脚大仙藏铸骨丹于西瓜（LPC nanji.c）"
  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.World.Story.Gift
  alias Kantele.World.Story.Lines

  # LPC nanji.c:33 STORY_D->give_gift("/clone/fam/gift/con2", ...)
  @item "clone_lib:con2"

  @doc false
  def item_id, do: @item

  defp messages(),
    do: [
      "赤脚大仙：南极仙翁！您生日好。",
      "南极仙翁：呵呵，你好，你好。",
      "赤脚大仙：喏，这是我给你的礼物。",
      "南极仙翁：哈哈！还是你老兄聪明，就知道我喜欢喝酒。",
      "赤脚大仙：过奖过奖，对了，这是斗战胜佛让我转交的礼物。",
      "南极仙翁连忙接过。",
      "南极仙翁看了半天，道：什么破玩艺，灰不溜秋的，看来他做了佛也改不了猴性。",
      "南极仙翁随手把丹药扔了出去。",
      {:action,
       fn ->
         case Gift.drop_to_random_room(@item, "\n“啪”的一声一颗仙丹掉到你面前。\n\n") do
           :none -> nil
           {:ok, _player} -> "据说铸骨丹就藏在刚长出来的西瓜肚子里，你听见“咚”的一声。"
           {:error, _reason, _player} -> nil
         end
       end},
      "南极仙翁：什么？那我快去找找！",
      "赤脚大仙：唉！"
    ]

  @impl true
  def init_state(), do: %{}

  @impl true
  def prompt(), do: "{color foreground=\"green\"}【故事传闻】{/color}"

  @impl true
  def step(index, inner), do: Lines.step_lines(messages(), index, inner)
end
