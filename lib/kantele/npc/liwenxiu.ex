defmodule Kantele.NPC.Liwenxiu do
  @moduledoc """
  李文秀 NPC 问询处理器（对应 LPC `d/gaochang/npc/liwenxiu.c`）。

  `ask <李文秀> about <关键词>` 覆盖 `inquiry` 表中 5 个闭包占位
  （`supu` / `parent` ×2 / `gaochang` ×2）以及 1 条静态文本（白马李三）：

  - `苏普` → `ask_supu()`：广播黯然语 + `set_temp("marks/李1", 1)`
  - `父母` / `父母之仇` → `ask_parent()`：
    `marks/李1` 已置 → 广播哽咽语 + `set_temp("marks/李2", 1)`；
    否则 → 「父母之仇，不共戴天。」
  - `高昌地图` / `高昌迷宫` → `ask_gaochang()` 四分支（LPC 原序）：
    1. `marks/李3` → 「我不是已经把地图给过你了吗？」
    2. `marks/李2` 且 `combat_exp < 10000` → 「你的江湖经验太浅…」
    3. `marks/李2` → 发 `gaochang:map` + 经验/潜能/阅历奖励（仅首次
       `skybook/baima/map` 未置时）+ `set_temp("marks/李3", 1)`
    4. 否则 → 广播怒喝 + `kill_ob(me)`（`NpcAttack.kill_ob/2`）
  - `白马李三` → 静态文本（LPC `message_vision(CYN "$N说道：" + msg + "\\n" NOR, ob)`）

  UCL 中 `gaochang:liwenxiu` 与 `clone_lib:gaochang_liwenxiu` 两份定义共用本处理器。
  """

  @behaviour Kantele.NPC.AskHandler

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Util.ChineseNumber
  alias Kantele.World.Items
  alias Kantele.World.NpcActions.NpcAttack
  alias Kantele.World.Room
  alias Kalevala.World.Item

  # LPC mudcore/include/ansi.h
  @cyn "\e[36m"
  @nor "\e[0m"
  @yel "\e[33m"
  @hiw "\e[1;37m"
  @hic "\e[1;36m"
  @hir "\e[1;31m"

  @map_item "gaochang:map"
  @mark1 "marks/李1"
  @mark2 "marks/李2"
  @mark3 "marks/李3"
  @skybook_map "skybook/baima/map"

  @impl true
  def ask_specs do
    %{
      "苏普" => spec(:supu),
      "父母" => spec(:parent),
      "父母之仇" => spec(:parent),
      "高昌地图" => spec(:gaochang),
      "高昌迷宫" => spec(:gaochang),
      "白马李三" => spec(:baima)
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
      nil -> {:error, "李文秀闭目不语。"}
    end
  end

  @impl true
  def effects(_asker, _npc, _keyword), do: []

  # ---- ask_supu ----

  defp run(asker, npc, :supu) do
    tell_room(npc, @cyn <> "李文秀黯然道：我自幼父母双亡，苏普是我儿时的伙伴。\n" <> @nor)

    character = %{asker | meta: PlayerMeta.put_temp(asker.meta, @mark1, 1)}
    {:ok, :silent, character}
  end

  # ---- ask_parent ----

  defp run(asker, npc, :parent) do
    if temp_truthy?(asker, @mark1) do
      tell_room(
        npc,
        @cyn <>
          "李文秀哽咽道：我父母是被觊觎我家高昌地图的奸人所害。\n" <>
          "李文秀接着道：我一定要手刃仇人，为我父母报仇！\n" <> @nor
      )

      character = %{asker | meta: PlayerMeta.put_temp(asker.meta, @mark2, 1)}
      {:ok, :silent, character}
    else
      tell_room(npc, @cyn <> "李文秀说道：父母之仇，不共戴天。\n" <> @nor)
      {:ok, :silent, asker}
    end
  end

  # ---- ask_gaochang ----

  defp run(asker, npc, :gaochang) do
    cond do
      temp_truthy?(asker, @mark3) ->
        tell_room(
          npc,
          @cyn <> "李文秀哼了一声。\n李文秀说道：我不是已经把地图给过你了吗？\n" <> @nor
        )

        {:ok, :silent, asker}

      temp_truthy?(asker, @mark2) and combat_exp(asker) < 10_000 ->
        tell_room(
          npc,
          @cyn <>
            "李文秀摇了摇头。\n李文秀说道：你的江湖经验太浅，何必去惹事上身？\n" <> @nor
        )

        {:ok, :silent, asker}

      temp_truthy?(asker, @mark2) ->
        grant_map(asker, npc)

      true ->
        tell_room(
          npc,
          @hir <>
            "李文秀勃然大怒，喝道：你也窥视我父母的高昌地图，我跟你拼了！\n" <> @nor
        )

        NpcAttack.kill_ob(npc, asker)
        {:ok, :silent, asker}
    end
  end

  # ---- 静态 inquiry：白马李三 ----

  defp run(asker, _npc, :baima) do
    tell_player(
      asker,
      @cyn <> "李文秀说道：他是我父亲，可是在我懂事之前，父母便都已去世了。\n" <> @nor
    )

    {:ok, :silent, asker}
  end

  defp grant_map(asker, npc) do
    tell_room(npc, @cyn <> "李文秀叹道：高昌迷宫里其实什么都没有，这地图你要就拿去好了。\n" <> @nor)

    exp = 300 + :rand.uniform(200) - 1
    pot = 150 + :rand.uniform(200) - 1
    sc = 15 + :rand.uniform(20) - 1

    character = grant_map_item(asker)

    tell_room(
      npc,
      "李文秀拿出" <> @yel <> "高昌迷宫地图" <> @nor <> "(map)给" <> asker.name <> "。\n"
    )

    # LPC `if (! (int)me->query("skybook/baima/map"))` → 只首次给经验/潜能/阅历
    character =
      if Map.get(character.meta.env || %{}, @skybook_map) do
        character
      else
        stats = character.meta.stats || %Kantele.Character.Stats{}

        stats = %{
          stats
          | combat_exp: (stats.combat_exp || 0) + exp,
            potential: (stats.potential || 0) + pot,
            score: (stats.score || 0) + sc
        }

        env = Map.put(character.meta.env || %{}, @skybook_map, 1)

        tell_player(
          character,
          @hiw <>
            "\n你成功的得到了高昌迷宫地图！\n" <>
            @nor <>
            @hic <>
            "通过这次的历练，你获得了" <>
            ChineseNumber.to_chinese(exp) <>
            "点经验、" <>
            ChineseNumber.to_chinese(pot) <>
            "点潜能以及" <>
            ChineseNumber.to_chinese(sc) <>
            "点江湖阅历。\n\n" <> @nor
        )

        %{character | meta: %{character.meta | stats: stats, env: env}}
      end

    # 落盘 inventory / stats / env；marks/李3 是 temp（会话级，不落盘）
    Records.save(character)

    character = %{character | meta: PlayerMeta.put_temp(character.meta, @mark3, 1)}
    {:ok, :silent, character}
  end

  defp grant_map_item(character) do
    case Items.get(@map_item) do
      {:ok, _item} ->
        instance = %Item.Instance{
          id: Item.Instance.generate_id(),
          item_id: @map_item,
          created_at: DateTime.utc_now()
        }

        %{character | inventory: [instance | character.inventory || []]}

      _ ->
        character
    end
  end

  defp tell_room(npc, text) do
    if room_id = Map.get(npc, :room_id) do
      Room.tell_room(%{id: room_id}, text)
    end
  end

  defp tell_player(character, text) do
    if is_pid(character.pid), do: send(character.pid, {:room_message, text})
  end

  defp temp_truthy?(character, key) do
    temp = character.meta.temp || %{}
    value = Map.get(temp, key) || Map.get(temp, String.to_atom(key))
    not is_nil(value) and value != 0 and value != false
  end

  defp combat_exp(character) do
    stats = character.meta.stats
    if is_map(stats), do: Map.get(stats, :combat_exp) || 0, else: 0
  end
end
