defmodule Kantele.NPC.Huo do
  @moduledoc """
  霍先生 NPC 问询处理器（对应 LPC `d/dali/npc/huo.c` `ask_for_gongzi()`）。

  `ask <霍先生> about <关键词>` 五个别名（`gongzi`/`payment`/`salary`/`工资`/`薪水`）
  均走 LPC 原序三道门：

  1. `title` 不含「大理镇南王府武将」→「等你升到武将再来领工资！」
  2. `dlpaytimes >= mud_age / (86400 * 365 / 12 / DATE_SCALE)` →
     「你本月工资已经领取过了！」（`DATE_SCALE = 12` → 一月 219000 秒，
     与 `Kantele.Character.Age.seconds_per_month/0` 同值）
  3. 放行 → 发 `clone_lib:gold`（LPC `/clone/money/gold`）、`dlpaytimes + 1`、
     「这是你本月的份额，收好吧。」

  `tell_object(me, ...)` 为私发，故只向提问者 `pid` 投递 `{:room_message, text}`。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kantele.Character.Age
  alias Kantele.Character.Records
  alias Kantele.World.Items
  alias Kalevala.World.Item

  @keywords ~w(gongzi payment salary 工资 薪水)
  @title_marker "大理镇南王府武将"
  @gold_item "clone_lib:gold"
  @dlpaytimes "dlpaytimes"

  @impl true
  def ask_specs do
    Map.new(@keywords, fn keyword ->
      {keyword,
       %{
         check: fn _asker, _npc -> :ok end,
         execute: fn asker, npc -> execute(asker, npc) end,
         effects: []
       }}
    end)
  end

  @impl true
  def check(_asker, _npc, _keyword), do: :ok

  @impl true
  def execute(asker, npc, _keyword), do: execute(asker, npc)

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  defp execute(asker, _npc) do
    title = asker.meta.title || ""

    cond do
      not String.contains?(title, @title_marker) ->
        tell_player(asker, "霍先生道：欺负我老糊涂？等你升到武将再来领工资！\n")
        {:ok, :silent, asker}

      true ->
        paytimes = div(Age.mud_age(asker), Age.seconds_per_month())
        dlpaytimes = int_env(asker, @dlpaytimes)

        if dlpaytimes < paytimes do
          character = grant_gold(asker, dlpaytimes + 1)
          tell_player(character, "霍先生道：这是你本月的份额，收好吧。\n")
          {:ok, :silent, character}
        else
          tell_player(asker, "霍先生道：欺负我老糊涂？你本月工资已经领取过了！\n")
          {:ok, :silent, asker}
        end
    end
  end

  defp grant_gold(character, next_paytimes) do
    character = add_gold_instance(character)
    env = Map.put(character.meta.env || %{}, @dlpaytimes, next_paytimes)
    character = %{character | meta: %{character.meta | env: env}}
    Records.save(character)
    character
  end

  defp add_gold_instance(character) do
    case Items.get(@gold_item) do
      {:ok, _item} ->
        instance = %Item.Instance{
          id: Item.Instance.generate_id(),
          item_id: @gold_item,
          created_at: DateTime.utc_now()
        }

        %{character | inventory: [instance | character.inventory || []]}

      _ ->
        character
    end
  end

  defp tell_player(character, text) do
    if is_pid(character.pid), do: send(character.pid, {:room_message, text})
  end

  defp int_env(character, key) do
    env = character.meta.env || %{}

    case Map.get(env, key) || Map.get(env, String.to_atom(key)) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end
end
