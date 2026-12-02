defmodule Kantele.World.NpcActions.ShowNeedle do
  @moduledoc """
  #978 何铁手 `do_show` 毒针补满（`kungfu/class/wudu/hetieshou.c:716-751`）。

  LPC 源（`init()` 里 `add_action("do_show", "show")`）：

      int do_show(string arg)
      {
              object ob;
              object me;

              if (! arg)
                      return notify_fail("你要亮出什么东西？\\n");

              me = this_player();

              if (! objectp(ob = present(arg, me)))
                      return notify_fail("你身上没有这种东西。\\n");

              if (me->query("family/family_name") != "五毒教")
                      return notify_fail(CYN "何铁手冷冷望了你一眼，没理你。\\n" NOR);

              if ((string)ob->query("id") != "hansha sheying")
                      return notify_fail(CYN "何铁手皱了皱眉头，说道：你给我看这个"
                                         "干嘛？\\n" NOR);

              if (ob->query("equipped"))
                      return notify_fail(CYN "何铁手说道：你不把含沙射影脱下来，叫"
                                         "我怎么帮你装针？\\n" NOR);

              if (ob->query("zhen") > 5)
                      return notify_fail(CYN "何铁手说道：含沙射影里的毒针用了一半"
                                         "还不到，你瞎急什么！\\n" NOR);

              message_vision(HIC "\\n何铁手微微一笑，从$N" HIC "手中接过含沙射影，轻"
                             "轻拨弄几下，又还给了$N" HIC "。\\n\\n" NOR, me);

              command("say 行了，含沙射影里的毒针已经补满了。");
              ob->set("zhen", 10);
              return 1;
      }

  ## 与 LPC 的差异

  - `notify_fail` 在 LPC 里返回 0，交回命令解析器继续找下一个 action；但 ex 的
    全局 `show` 命令是**莫邪估价**（`ShowCommand`），若这里返回 `:not_handled`
    玩家会看到「这种东西也能用来炼制，我没听说过」。故六道 `notify_fail` 一律
    就地渲染后返回 `conn` —— LPC 世界里没有全局 `show`，语义等价于「只显示这句话」。
  - `ob->query("id") != "hansha sheying"` 用 `item_id == "clone_lib:sheying"`
    判定：全库只有这一件物品的 id 是 `hansha sheying`。
  - `ob->query("equipped")` 用装备槽快照的 `name` 比对（与
    `GiveCommand.equipped?/2` 同源，装备快照里没有 instance id）。
  - `ob->set("zhen", 10)` 写实例 `meta["zhen"]`（`Kantele.World.Item.Needle`），
    不动共享的物品定义 —— 否则一个玩家补满会让所有玩家的含沙射影都满。
  - 成功分支的 `message_vision(..., me)` 只传了 `me` 一个对象，`$N` 是**玩家**，
    故 `{npc}`/`$N` 留给 `VisionView` 按接收者渲染（自己→「你」，他人→玩家名）。
  """

  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Communication.Message
  alias Kantele.World.Item
  alias Kantele.World.Item.Needle
  alias Kantele.World.NpcActions.Helpers

  @sheying "clone_lib:sheying"
  @full 10

  @impl true
  def run(conn, %{verb: "show", trailing: trailing, room_id: room_id, npc: npc}) do
    cond do
      not is_binary(room_id) -> :not_handled
      not hetieshou?(npc) -> :not_handled
      true -> handle(conn, room_id, npc, trailing)
    end
  end

  def run(_conn, _params), do: :not_handled

  # 只在何铁手身上生效：注册表是按 room_id 激活的，同房间将来若再加别的
  # `show` NPC，这里要能区分（与 `ShaolinKneel` 的双重校验同源）。
  defp hetieshou?(%{name: "何铁手"}), do: true
  defp hetieshou?(_), do: false

  defp handle(conn, room_id, npc, trailing) do
    player = current(conn)
    arg = to_string(trailing || "")
    instance = if arg == "", do: nil, else: find_item(player, arg)

    cond do
      arg == "" ->
        fail(conn, "你要亮出什么东西？\n")

      is_nil(instance) ->
        fail(conn, "你身上没有这种东西。\n")

      Helpers.family_name(player) != "五毒教" ->
        fail(conn, render("{CYN}何铁手冷冷望了你一眼，没理你。{nl}{NOR}"))

      instance.item_id != @sheying ->
        fail(conn, render("{CYN}何铁手皱了皱眉头，说道：你给我看这个干嘛？{nl}{NOR}"))

      equipped?(player, instance) ->
        fail(conn, render("{CYN}何铁手说道：你不把含沙射影脱下来，叫我怎么帮你装针？{nl}{NOR}"))

      needle_count(instance) > 5 ->
        fail(conn, render("{CYN}何铁手说道：含沙射影里的毒针用了一半还不到，你瞎急什么！{nl}{NOR}"))

      true ->
        refill(conn, room_id, npc, instance)
    end
  end

  # LPC：`message_vision(...)` → `command("say ...")` → `ob->set("zhen", 10)`。
  defp refill(conn, room_id, npc, instance) do
    conn =
      Helpers.broadcast(
        conn,
        room_id,
        render(
          "{HIC}{nl}何铁手微微一笑，从$N{HIC}手中接过含沙射影，轻轻拨弄几下，" <>
            "又还给了$N{HIC}。{nl}{nl}{NOR}"
        ) <> "\n"
      )

    conn = Helpers.say(conn, room_id, npc.name, "行了，含沙射影里的毒针已经补满了。")

    put_item(conn, Needle.put_count(instance, @full))
  end

  # ---- 取数 ----

  # LPC `present(arg, me)`：按 id/别名/名称匹配背包里第一件。
  # 同时接受 `item_id` 本身与尾段（`clone_lib:sheying` / `sheying`），
  # 与 `GiveItem.carries?/2` 的匹配口径一致。
  defp find_item(%{inventory: inventory}, name) when is_list(inventory) do
    Enum.find(inventory, fn instance ->
      id_match?(instance.item_id, name) or
        Item.matches?(Item.instance_item(instance), name)
    end)
  end

  defp find_item(_character, _name), do: nil

  defp id_match?(item_id, name) when is_binary(item_id) and is_binary(name) do
    item_id == name or item_id |> String.split(":") |> List.last() == name
  end

  defp id_match?(_item_id, _name), do: false

  defp needle_count(instance), do: Needle.count(Item.fetch(instance.item_id), instance)

  # 装备快照没有 instance id，按名称比对（与 `GiveCommand.equipped?/2` 同源）。
  defp equipped?(character, instance) do
    name = Item.fetch(instance.item_id).name

    case Map.get(character.meta || %{}, :combat) do
      %Kantele.Character.Combat{equipped: equipped} when is_map(equipped) ->
        Enum.any?(equipped, fn {_slot, snap} -> Map.get(snap, :name) == name end)

      _ ->
        false
    end
  end

  # ---- 输出 ----

  # `notify_fail` 的最终显示：只给行动者一句话（`write`）。
  defp fail(conn, text), do: Helpers.render(conn, text)

  # 把改过 `zhen` 的实例写回背包。
  defp put_item(conn, instance) do
    character = current(conn)

    inventory =
      Enum.map(character.inventory, fn existing ->
        if existing.id == instance.id, do: instance, else: existing
      end)

    put_character(conn, %{character | inventory: inventory})
  end

  # UCL 不接受双反斜杠，故文案里的真实换行用 `{nl}` 记；ANSI 用 `{CYN}` 等令牌。
  defp render(text) when is_binary(text) do
    text
    |> replace_ansi_colors()
    |> String.replace("\\n", "\n")
    |> String.replace("{nl}", "\n")
  end

  # 与 hostile_look / gumu_teach_sad 同源的 LPC ANSI 色码还原。
  defp replace_ansi_colors(text) when is_binary(text) do
    Enum.reduce(
      [
        {"{HIY}", "HIY"},
        {"{HIG}", "success"},
        {"{HIC}", "HIC"},
        {"{HIR}", "HIR"},
        {"{HIB}", "HIB"},
        {"{HIW}", "HIW"},
        {"{BOLD}", "BOLD"},
        {"{CYN}", "CYN"},
        {"{RED}", "RED"},
        {"{GRN}", "GRN"},
        {"{BLU}", "BLU"},
        {"{YEL}", "YEL"},
        {"{MAG}", "MAG"},
        {"{NOR}", "NOR"}
      ],
      text,
      fn {token, color_name}, acc ->
        case Message.color_class(color_name) do
          {pre, _post} -> String.replace(acc, token, pre)
          nil -> acc
        end
      end
    )
  end

  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character
end
