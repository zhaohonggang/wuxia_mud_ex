defmodule Kantele.World.Story.Sanfenjian do
  @moduledoc """
  story:sanfenjian 红花会三分剑术（LPC `adm/daemons/story/sanfenjian.c`）

  原文逐字移植：29 行叙事 + `give_gift` 效果。与旧版「简化赠礼版」的区别：

  - **选人**（LPC `select_character`）：`combat_exp >= 500000` ∧ `sword > 100` ∧
    `sanfen-jianshu < 1` ∧ 门派为「红花会」∧ 未持 `story/sanfenjian`；
    无候选人时按 LPC `create()` 的 `STORY_D->remove_story("sanfenjian")` 直接撤档
    （`step/2` 首步返回 `{:done, _}`，一行都不播）。
  - **效果**（LPC `give_gift`）：`sanfen-jianshu < 50` 时置 50 → `set("story/sanfenjian", 1)`
    → 私发「你从霍青桐那里学习到了三分剑术。」→ rumor 播报。
  - **不再掉 `gift/str2`**：LPC 此剧情不产生任何物品（旧版误加）。

  `!wizardp` 无对应物：ex 无巫师概念，故该条件省略（不影响普通玩家行为）。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.World.Story.{Gift, Lines, PlayerEffect}

  @mark "story/sanfenjian"
  @skill "sanfen-jianshu"
  @family "红花会"
  @min_combat_exp 500_000
  @min_sword 100
  @gift_level 50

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
          family: family_name(player),
          skill_level: skill_level(player)
        }
    end
  end

  @impl true
  def prompt(), do: "{color foreground=\"green\"}【武林传闻】{/color}"

  @impl true
  def step(_index, %{skip: true} = inner), do: {:done, inner}

  def step(index, inner) do
    # LPC sanfenjian.c 的 story[] 数组，逐字照录（含原文「承蒙想救」的笔误）。
    lines = [
      "只听“镪铛”一声，阎世章五行双轮一招「指天划地」，挡开了霍青桐的长剑。",
      "阎世章退出一步，叫道：“且慢，我有话说。”",
      "众回人逼上前去，兵刃耀眼，眼见就要将他乱刀分尸。",
      "阎世章右手一扯，将背上的红布包袱拿在手中，双轮高举，叫道：“且慢！”",
      "众回人俱都大惊，退了几步。",
      "阎世章暗道：这次身入重围，难以逃脱，看来只有凭一身艺业以图侥幸。",
      "阎世章奸笑一声，说道：“如果你们要倚多取胜，我先将这包裹砍烂了。”",
      "霍青桐道：“好，就我和你单挑，接你五行轮的高招。”",
      "霍青桐说罢剑走偏锋，斜刺左肩。阎世章的双轮遮锁封拦，招数严密。两人转瞬拆了七八招。",
      "只听一声惊叫，阎世章右腕中剑，右轮飞上半空，众人不约而同，齐声喝彩。",
      "阎世章纵身飞出丈余，说道：“我认输了，经书给你！”反手去解背上红布包袱。",
      "霍青桐欢容满脸，抢上几步，还剑入鞘，双手去接这部他们族人奉为圣物的《可兰经》。",
      "阎世章脸色一沉，喝道：“拿去！”右手一扬，突然三把飞锥向她当胸疾飞而来。",
      "这一下变起仓卒，霍青桐难以避让，仰面一个「铁板桥」，全身笔直向后弯倒，躲了开去。",
      "阎世章一不做，二不休，三把飞锥刚脱手，紧接着又是三把连珠掷出。",
      "霍青桐双眼向天，不见大难已然临身。旁视众人尽皆惊怒，齐齐抢出。",
      "霍青桐刚挺腰立起，只听得叮、叮、叮三声，三柄飞锥被暗器打落地下，跌在脚边。",
      "霍青桐暗道：若非有人相救，三把飞锥已尽数打中自己要害。",
      "阎世章和身扑上，势若疯虎，五行轮对准霍青桐当头砸下。",
      "只见阎世章的五行轮渐渐压向霍青桐头上，轮周利刃已碰及她帽上翠羽。",
      "众人正要上前援手，忽然间青光一闪，霍青桐左手短剑扑的一声，插入阎世章胸腹之间。",
      "阎世章大叫一声，向后便倒。众人又是轰天价喝一声彩。",
      "霍青桐拔出短剑，看阎世章早已断气，松了口气，忽见$N向她微微一笑。",
      "霍青桐心想：刚才打落这奸贼暗器，救了我性命的原来是他。",
      "霍青桐道：“承恩人相救小女性命，感激万分，请问恩人尊姓大名？”",
      "$N轻轻一笑，说道：“在下$F的$N，女英雄有礼了。”",
      "$N又道：“久闻天山双鹰两位前辈三分剑术冠绝当时，今日得见姑娘神技，真乃名下无虚。”",
      "霍青桐道：“今天承蒙想救，无以为赠，这套三分剑术阁下如果有意，也可参详一番。”",
      "霍青桐又道：“若你我有缘，他日可上天山找我，将此套剑法的绝招传授予你。”",
      {:action, fn -> grant(inner) end}
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC give_gift：
  #
  #     if (ob->query_skill("sanfen-jianshu", 1) < 50)
  #         ob->set_skill("sanfen-jianshu", 50);
  #     ob->set("story/sanfenjian", 1);
  #     tell_object(ob, HIC "你从霍青桐那里学习到了三分剑术。\n" NOR);
  #     CHANNEL_D->do_channel(this_object(), "rumor",
  #         "听说" + ob->name(1) + "从霍青桐那里学习到了三分剑术。");
  #     STORY_D->remove_story("sanfenjian");
  defp grant(inner) do
    case PlayerEffect.dispatch(inner[:id], effects_for(inner)) do
      :sent ->
        Communication.announce(
          "rumor",
          "听说#{inner[:name]}从霍青桐那里学习到了三分剑术。\n"
        )

      :offline ->
        :ok
    end

    # LPC give_gift 返回 1，不追加播报行
    nil
  end

  @doc false
  # 导出以便定向测试断言「下发的效果列表」（LPC give_gift 的四步副作用）。
  def effects_for(inner) do
    skill_effects(inner) ++
      [
        {:set_mark, @mark, 1},
        {:text, "{color foreground=\"cyan\"}你从霍青桐那里学习到了三分剑术。{/color}\n"}
      ]
  end

  # `set_skill` 只在「当前 < 50」时下发，否则会把高等级玩家降回 50。
  defp skill_effects(inner) do
    if to_int(inner[:skill_level]) < @gift_level do
      [{:set_skill, @skill, @gift_level}]
    else
      []
    end
  end

  # ---- LPC select_character 的 Ex 等价（作用于 Presence 的裁剪快照）----

  @doc false
  # 导出以便定向测试逐条件验证 LPC select_character 的五个门。
  def eligible?(player) do
    stats = get_in_meta(player, :stats)
    meta = Map.get(player, :meta) || %{}

    combat_exp(stats) >= @min_combat_exp and
      Stats.skill(stats, "sword") > @min_sword and
      Stats.skill(stats, @skill) < 1 and
      family_name(player) == @family and
      not marked?(meta, @mark)
  end

  defp get_in_meta(player, key) do
    case Map.get(player, :meta) do
      nil -> nil
      meta -> Map.get(meta, key)
    end
  end

  defp combat_exp(nil), do: 0
  defp combat_exp(stats), do: to_int(Map.get(stats, :combat_exp))

  defp family_name(player) do
    case get_in_meta(player, :family) do
      %{family_name: name} when is_binary(name) -> name
      map when is_map(map) -> Map.get(map, "family_name")
      _ -> nil
    end
  end

  defp marked?(meta, key) do
    Map.get(Map.get(meta, :marks) || %{}, key) not in [nil, 0, false]
  end

  defp skill_level(player) do
    Stats.skill(get_in_meta(player, :stats), @skill)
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
