defmodule Kantele.World.Story.Liandan do
  @moduledoc "story:liandan 孙悟空炼丹灶前飙丹（LPC liandan.c）"
  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.World.Story.Gift
  alias Kantele.World.Story.Lines

  # LPC liandan.c:33 STORY_D->give_gift("/clone/fam/gift/dex2", ...)
  @item "clone_lib:dex2"

  @doc false
  def item_id, do: @item

  defp messages(),
    do: [
      "两个童子拼命的煽火，只见炼丹炉中的火愈来愈旺。",
      "太上老君口中念念有词：疾！",
      "两个童子连忙开炉，一颗亮晶晶的仙丹腾空而起。",
      "太上老君金刚琢一抖，将仙丹圈下。",
      "太上老君举着仙丹看了半天，叹道：不知道这仙丹能不能发挥作用。",
      "太上老君：清风！来，你要不要试试这颗仙丹？",
      "清风忙不迭的摇头：师傅！我就算了吧。",
      "太上老君：明月？",
      "明月慌忙道：我，我，我已经吃错药了！",
      "太上老君长叹一声，道：还是丢下去给凡人试试吧。",
      {:action,
       fn ->
         case Gift.drop_to_random_room(@item, "\n“啪”的一声一颗仙丹掉到你面前。\n\n") do
           :none -> nil
           {:ok, _player} -> "炼丹时飞蹦而出的一颗仙丹滴溜溜滚落到某处。"
           {:error, _reason, _player} -> nil
         end
       end}
    ]

  @impl true
  def init_state(), do: %{}

  @impl true
  def prompt(), do: "{color foreground=\"green\"}【故事传闻】{/color}"

  @impl true
  def step(index, inner), do: Lines.step_lines(messages(), index, inner)
end
