defmodule Kantele.NPC.LiandanYaochun do
  @moduledoc """
  姚春 NPC 问询处理器（对应 LPC `d/beijing/npc/liandan_yaochun.c`
  的 `ask_me()` 与 `ask_yinzhen()`）。

  `ask <姚春> about <关键词>` 覆盖 6 个转换器占位：

  - `医术` / `基本医术` / `炼丹术` / `针灸术` → `ask_me()`（LPC 原序四门）：
    1. `can_learn_medical/yaochun == 1` →「我不是答应教你了吗，你这人怎么那么啰嗦？」
    2. `shen < -10000` →「你这种魔头，不去杀人都算是武林大幸了。」
    3. `over_quest/liandan_quest < 100` →「这样吧，你先帮我炼丹百次，心诚之时我自然会传授给你。」
    4. `shen < 0` →「你侠义正事做得不够，多多行善之后我自然会传授给你。」
    5. 放行 → 置 `meta.marks["can_learn_medical/yaochun"] = 1`，
       「既然你欲诚心钻研学医之道，我就成全成全你吧。」

  - `针灸` / `银针` → `ask_yinzhen()`（LPC 原序三门）：
    1. `shen < 0` →「你走吧，我的神针可不会给你这样的人。」
    2. `zhenjiu-shu` 技能 < 60 →「你针灸术还不娴熟，随便用针会弄出人命来的。」
    3. 身上已有 `beijing:yinzhen` →「你身上不是还有一根吗？」
    4. 放行 → 房间广播「姚春从针盒里轻轻拈出一根银针，递给了$N。」+
       发 `beijing:yinzhen` + 私发「这针可是用来救命的，好好的利用它为人治病吧。」

  LPC `ask_me` 返回值即 `tell_object` 语义（私发提问者）；`ask_yinzhen` 的
  `message_vision` 为房间广播，返回值为私发。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.Items
  alias Kantele.World.Room
  alias Kalevala.World.Item

  @hiw "\e[1;37m"
  @nor "\e[0m"

  @mark "can_learn_medical/yaochun"
  @liandan_count "over_quest/liandan_quest"
  @yinzhen_item "beijing:yinzhen"

  @impl true
  def ask_specs do
    %{
      "医术" => spec(:me),
      "基本医术" => spec(:me),
      "炼丹术" => spec(:me),
      "针灸术" => spec(:me),
      "针灸" => spec(:yinzhen),
      "银针" => spec(:yinzhen)
    }
  end

  defp spec(kind) do
    %{
      check: fn _asker, _npc -> :ok end,
      execute: fn asker, npc -> run(asker, npc, kind) end,
      effects: []
    }
  end

  @impl true
  def check(_asker, _npc, _keyword), do: :ok

  @impl true
  def execute(asker, npc, keyword) do
    case ask_specs()[keyword] do
      %{execute: fun} -> fun.(asker, npc)
      nil -> {:error, "姚春闭目不语。"}
    end
  end

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  # ---- ask_me ----

  defp run(asker, _npc, :me) do
    marks = asker.meta.marks || %{}
    shen = shen(asker)
    liandan = int_env(asker, @liandan_count)

    cond do
      Map.get(marks, @mark) == 1 ->
        reply(asker, "我不是答应教你了吗，你这人怎么那么啰嗦？\n")

      shen < -10_000 ->
        reply(asker, "你这种魔头，不去杀人都算是武林大幸了。\n")

      liandan < 100 ->
        reply(asker, "这样吧，你先帮我炼丹百次，心诚之时我自然会传授给你。\n")

      shen < 0 ->
        reply(asker, "你侠义正事做得不够，多多行善之后我自然会传授给你。\n")

      true ->
        character = %{
          asker
          | meta: %{asker.meta | marks: Map.put(marks, @mark, 1)}
        }

        Records.save(character)
        reply(character, "既然你欲诚心钻研学医之道，我就成全成全你吧。\n")
        {:ok, :silent, character}
    end
  end

  # ---- ask_yinzhen ----

  defp run(asker, npc, :yinzhen) do
    cond do
      shen(asker) < 0 ->
        reply(asker, "你走吧，我的神针可不会给你这样的人。\n")

      Stats.skill(asker.meta.stats || %Stats{}, "zhenjiu-shu") < 60 ->
        reply(asker, "你针灸术还不娴熟，随便用针会弄出人命来的。\n")

      has_yinzhen?(asker) ->
        reply(asker, "你身上不是还有一根吗？\n")

      true ->
        tell_room(npc, @hiw <> "\n姚春从针盒里轻轻拈出一根银针，递给了" <> asker.name <> @hiw <> "。\n" <> @nor)

        character = add_yinzhen(asker)
        Records.save(character)
        reply(character, "这针可是用来救命的，好好的利用它为人治病吧。\n")
        {:ok, :silent, character}
    end
  end

  defp reply(character, text) do
    if is_pid(character.pid), do: send(character.pid, {:room_message, text})
    {:ok, :silent, character}
  end

  defp tell_room(npc, text) do
    if room_id = Map.get(npc, :room_id) do
      Room.tell_room(%{id: room_id}, text)
    end
  end

  defp shen(character) do
    stats = character.meta.stats
    if is_map(stats), do: Map.get(stats, :shen) || 0, else: 0
  end

  defp int_env(character, key) do
    env = character.meta.env || %{}

    case Map.get(env, key) || Map.get(env, String.to_atom(key)) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  defp has_yinzhen?(character) do
    Enum.any?(character.inventory || [], fn
      %Item.Instance{item_id: @yinzhen_item} -> true
      %{item_id: @yinzhen_item} -> true
      _ -> false
    end)
  end

  defp add_yinzhen(character) do
    case Items.get(@yinzhen_item) do
      {:ok, _item} ->
        instance = %Item.Instance{
          id: Item.Instance.generate_id(),
          item_id: @yinzhen_item,
          created_at: DateTime.utc_now()
        }

        %{character | inventory: [instance | character.inventory || []]}

      _ ->
        character
    end
  end
end
