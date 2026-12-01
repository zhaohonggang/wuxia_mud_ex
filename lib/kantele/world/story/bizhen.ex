defmodule Kantele.World.Story.Bizhen do
  @moduledoc """
  story:bizhen 吴道通的烧饼与玄铁令（LPC bizhen.c）

  与旧版「简化赠礼版」的区别：

  - **选人**（LPC `select_character`）：`combat_exp>=400000` ∧ `!story/bizhen`
    （`bizhen-qingzhang<1` 由 story/bizhen 标记覆盖，ex 中不单独建模）。
  - **效果**（LPC `give_gift`）：掉 `misc/xuantie-ling` → 标记 `story/bizhen`
    → 私发「你得到了玄铁令。」→ rumor「听说玄铁令落在了X的手里。」。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.World.Story.{Gift, Lines, PlayerEffect}

  @mark "story/bizhen"
  @item "misc/xuantie-ling"
  @min_combat_exp 400_000

  @impl true
  def init_state() do
    case Gift.random_player(&eligible?/1) do
      nil ->
        # LPC create()：无候选人 → remove_story，整场撤档
        %{skip: true}

      player ->
        %{
          name: player.name,
          id: player.id,
          room_id: player.room_id,
          combat_exp: combat_exp(player),
          marks: marks(player)
        }
    end
  end

  @impl true
  def prompt(), do: "{color foreground=\"green\"}【武林传闻】{/color}"

  @impl true
  def step(_index, %{skip: true} = inner), do: {:done, inner}

  def step(index, inner) do
    lines = [
      "摩天崖下的小镇上出了桩奇事，卖烧饼的吴道通手里忽然多了一块黑黝黝的铁片。",
      "吴道通害了怕，把那唤作玄铁令的铁片塞进烧饼肚子里，谁承想正撞上$N经过。",
      "只见那烧饼“噗”地一声从担子上滚落，正好落在$N脚边。",
      "$N俯身拾起，那烧饼硬邦邦的，掰开一看，竟藏着一枚乌沉沉的铁令。",
      "四周寻视，那吴道通早已跌跌撞撞躲进人群，不见了踪影。",
      {:action, fn -> grant(inner) end}
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC give_gift：
  #     ob->set("story/bizhen", 1);
  #     tell_object(ob, "你得到了玄铁令。\n");
  #     CHANNEL_D->do_channel(this_object(), "rumor",
  #         "听说玄铁令落在了" + ob->name(1) + "的手里。");
  defp grant(inner) do
    # 1. 掉落物品（旧版已有，保留）
    case Gift.drop_to_room(inner[:room_id], @item, "\n“啪”的一声，一枚玄铁令掉到你面前。\n\n") do
      :ok -> :ok
      _other -> :ok
    end

    # 2. 玩家副作用：标记 + 私发
    case PlayerEffect.dispatch(inner[:id], effects_for(inner)) do
      :sent -> :ok
      :offline -> :ok
    end

    # 3. rumor 播报
    Communication.announce("rumor", "听说玄铁令落在了#{inner[:name]}的手里。\n")

    # 返回广播文本（story driver 会作为额外一行全服播报）
    "据说那玄铁令可号令摩天居士谢烟客，江湖中人听闻，无不动容。"
  end

  @doc false
  def effects_for(inner) do
    [
      {:set_mark, @mark, 1},
      {:text, "{color foreground=\"green\"}你得到了玄铁令。{/color}\n"}
    ]
  end

  @doc false
  def eligible?(player) do
    stats = get_in_meta(player, :stats)
    meta = Map.get(player, :meta) || %{}
    marks = Map.get(meta, :marks) || %{}

    combat_exp(stats) >= @min_combat_exp and
      not marked?(marks, @mark)
  end

  # ---- LPC select_character 的 Ex 等价（作用于 Presence 的裁剪快照）----

  defp get_in_meta(player, key) do
    case Map.get(player, :meta) do
      nil -> nil
      meta -> Map.get(meta, key)
    end
  end

  defp combat_exp(nil), do: 0
  defp combat_exp(stats), do: to_int(Map.get(stats, :combat_exp))

  defp marked?(marks, key) do
    Map.get(marks, key) not in [nil, 0, false]
  end

  defp marks(player) do
    Map.get(Map.get(player, :meta) || %{}, :marks) || %{}
  end

  defp to_int(n) when is_integer(n), do: n
  defp to_int(n) when is_float(n), do: trunc(n)

  defp to_int(n) when is_binary(n) do
    case Integer.parse(n) do
      {int, _} -> int
      :error -> 0
    end
  end

  defp to_int(_), do: 0
end
