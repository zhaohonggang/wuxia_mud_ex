defmodule Kantele.NPC.Haigonggong do
  @moduledoc """
  A-5-i 海公公 `ask_for_zigong()`（`d/beijing/npc/haigonggong.c:64-86`）。

  LPC 门序逐条保留：

  1. `gender == "无性"` → 同是阉人；
  2. `gender == "女性"` → 小美人；
  3. `age > 30` → 活了大半辈子；
  4. `query_str() > 30` → 过于粗壮；
  5. 落 `pending/zigong = 1` 并回 `decide` 提示。

  `decide` 二连由 `Kantele.World.NpcActions.Decide` 在 `beijing:dongchang`
  房间消费，对应 LPC `do_decide()`。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kantele.Character.Age
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats

  @cyn "\e[36m"
  @hir "\e[1;31m"
  @nor "\e[0m"

  @impl true
  def ask_specs do
    %{
      {"海公公", "zigong"} => :zigong,
      {"海公公", "自宫"} => :zigong
    }
  end

  @impl true
  def check(_asker, _npc, _keyword), do: :ok

  @impl true
  def execute(asker, npc, keyword) do
    case Map.get(ask_specs(), {npc.name, keyword}) do
      :zigong -> ask_zigong(asker)
      nil -> {:error, "#{npc.name}闭目不语。"}
    end
  end

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  defp ask_zigong(asker) do
    gender = Map.get(asker.meta.env || %{}, "gender")
    age = Age.age(asker)
    str = Stats.str(asker.meta.stats || %Stats{})

    cond do
      gender == "无性" ->
        {:error, "你我同是阉人，何必开如此无聊的玩笑？\n"}

      gender == "女性" ->
        {:error, "我虽已废，但一样可以给你这个小美人带来快乐，要不要试试？\n"}

      is_integer(age) and age > 30 ->
        {:error, "你要进宫怎么不早点来？活了大半辈子才自宫这我倒是第一次听说。\n"}

      is_integer(str) and str > 30 ->
        {:error, "这位好汉过于粗壮，自宫有碍观瞻，不妥，不妥。\n"}

      true ->
        character = %{
          asker
          | meta: PlayerMeta.put_temp(asker.meta, "pending/zigong", 1)
        }

        {:ok,
         "自宫？这位公子相貌堂堂，何必... 我真希望能有你的那个。\n" <>
           "海公公接着道：自宫之后，不可后悔，你若决心已定" <>
           @hir <>
           "(decide)" <>
           @nor <>
           @cyn <>
           "就告诉我。\n" <> @nor, character}
    end
  end
end
