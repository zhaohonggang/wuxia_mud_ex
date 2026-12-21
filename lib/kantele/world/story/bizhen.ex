defmodule Kantele.World.Story.Bizhen do
  @moduledoc """
  story:bizhen 吴道通的烧饼与玄铁令（LPC bizhen.c）

  与旧版「简化赠礼版」的区别：

  - **选人**（LPC `select_character`）：`combat_exp>=400000` ∧ `!story/bizhen`
    （`bizhen-qingzhang<1` 由 story/bizhen 标记覆盖，ex 中不单独建模）。
  - **效果**（LPC `give_gift`）：掉 `tulong:xuantie_ling`（LPC `/d/tulong/tulong/obj/xuantie-ling`）
    → 标记 `story/bizhen`
    → 私发「你得到了玄铁令。」→ rumor「听说玄铁令落在了X的手里。」。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.World.Story.{Gift, Lines, PlayerEffect}

  @mark "story/bizhen"
  @item "tulong:xuantie_ling"
  @min_combat_exp 400_000

  @doc false
  def item_id, do: @item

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
      "只听那那黑衣高个儿怒喝：“吴道通，你是决计不交出来的啦？”",
      "吴道通哼了一声，双手分执铁钳两股，竟将铁钳拆了开来，变成了一对判官笔。",
      "吴道通大喝一声，冲如人群。双笔使开，招招取人穴道，以一敌三，仍然占到了上风。",
      "西北角屋面上站着一名矮瘦老者，双手叉在腰间，冷冷的瞧着三人相斗。",
      "片刻之后………",
      "只听喀喇喇的一声响，那高个双掌扎扎实实的击在吴道通胸口，也不知断了多少根肋骨。",
      "矮瘦老者见状陡的飞身上前，抓起吴道通的身子，见他已停了呼吸。",
      "矮瘦老者眉头微皱，喝道：“剥了他衣服，细细搜查。”",
      "四名下属应道：“是！”立即剥去吴道通的衣衫。只见他背上长衣之下负着一个包裹。",
      "两名黑衣汉子迅速打开包裹，但见包中有包，矮瘦老者挟手攫过，捏了一捏，面色陡变。",
      "矮瘦老者怒道：“他奶奶的！骗人的玩意，不用看了！快到屋里搜去。”",
      "十余名黑衣汉子又进了烧饼店，只听呛啷呛啷，店里的碗碟、桌椅、全部给摔了出来。",
      "几个时辰之后，众人将烧饼店墙壁、灶头也都拆了。",
      "这时众人已将烧饼铺中搜了个天翻地覆，连地下的砖也已一块块挖起来查过。",
      "矮瘦老者见再也查不到什么，喝道：“收队！” ",
      "唿哨声连作，跟着马蹄声响起，几十个汉子片刻间走了个干干净净。",
      "…………",
      "暮霭苍茫中，$N漫步而至，看到四周一片狼籍，心中微感诧异。",
      "$N突然发现吴道通的尸体横卧街中，右手单手作爪状，似乎在死前想要抓取什么。",
      "顺着吴道通右手的方向瞧去，$N只见他右手三尺之外有一块烧饼。",
      "$N拣起那块烧饼，轻轻一拉，发现其中藏着黑黝黝的一块铁片。",
      "$N顿时想起一事，随手拔起地下一柄长剑，顺手往铁片上斫去，叮的一声，长剑断为两截。",
      "$N心中狂喜，心道：“想来这便是江湖中传闻的玄铁令，想不到今日竟让我得到。”",
      "相传持此玄铁令者，只要亲手将令交在摩天居士谢烟客手中，便可让他帮你做任何事情。",
      "$N心道：“此地不宜久留，我这就找谢烟客去。”说罢，悄然飘失在夜幕中。",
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
