defmodule Kantele.World.Story.Huanyin do
  @moduledoc """
  story:huanyin 幻阴指法——武林旧事（LPC huanyin.c）

  与旧版「简化赠礼版」的区别：

  - 旧版误掉 `book/guigu`，LPC 本**不赠物品**，已删除。
  - **选人**（LPC `select_character`）：`huanyin-zhi<1` ∧ 有门派 ∧ `!=明教`
    ∧ `combat_exp>=400000` ∧ `!story/huanyin`。
  - **效果**（LPC `give_gift`）：`huanyin-zhi<10` 时置 10 → 标记 `story/huanyin`
    → 私发「你从成昆那里学习到了幻阴指法。」→ rumor。
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.World.Story.{Gift, Lines, PlayerEffect}

  @skill "huanyin-zhi"
  @mark "story/huanyin"
  @gift_level 10
  @min_combat_exp 400_000
  @deny_family "明教"

  @impl true
  def init_state() do
    case Gift.random_player(&eligible?/1) do
      nil ->
        %{skip: true}

      player ->
        %{
          name: player.name,
          id: player.id,
          room_id: player.room_id,
          combat_exp: combat_exp(player),
          family: family_name(player),
          skill_level: skill_level(player),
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
      "谢逊：成昆！休走，今天我就和你做一了段！",
      "成昆：他奶奶的，今天遇到这瞎子，算我倒霉到家了。",
      "杨逍：成昆，你作恶多端，害死阳教主，今天还想跑么？",
      "韦一笑：当年光明顶的事情还没有了阿，你就这么走了？",
      "张无忌哼了一声，暗道：义父和这人是血海深仇，不能不报，我倒不必插手。",
      "成昆呵呵大笑：老夫岂能怕了你们，只不过你们倚多取胜，老夫就不能奉陪了。",
      "韦一笑笑道：成昆，你就呆着这里，若能打赢狮王，就让你走路，我们决不插手。",
      "成昆冷笑一声，道：老夫活了几十年，居然还在我面前玩这种小儿科？",
      "韦一笑阴阴道：那就别怪我...",
      "只见韦一笑身形倏的变快，直令人匪夷所思，双脚踢得尘土飞扬，犹如一道利箭赶了上来...",
      "成昆暗道：吾命休矣！韦一笑倒也罢了，只是他缠上身来，我却怎么落得脱身？",
      "忽然路边一人飘然而至，“嗯？这是为何？”",
      "韦一笑一掌探出，拍向那人，喝道：“让开！”",
      "$N讶道：“怎的如此狠毒？想必也不是什么善类。”随即一掌轻轻挥出。",
      "两掌相交，只震得韦一笑眼花缭乱，气血翻涌，人平平的飞了出去，一跤摔倒在地。",
      "张无忌见状大惊，连忙欺身近来，护住韦一笑。",
      "成昆哈哈大笑，道：张教主、杨左使、韦蝠王还有我的好徒儿，今天我可要失陪了。",
      "张无忌喝道：阁下何人？为何要插手此事？",
      "$N淡淡道：久闻明教无恶不作，今日一见，果不其然，我便是$N，如若不服，他日找上$F就是。",
      "张无忌：@@@@@@@",
      "......",
      "成昆：今天承蒙相救，老夫感激不尽，无以为赠，这路幻阴指法乃在下精研，阁下如果有意，也可参详一番。",
      {:action, fn -> grant(inner) end}
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC give_gift：
  #     if (ob->query_skill("huanyin-zhi", 1) < 10)
  #         ob->set_skill("huanyin-zhi", 10);
  #     ob->set("story/huanyin", 1);
  #     tell_object(ob, HIC "你从成昆那里学习到了幻阴指法。\n" NOR);
  #     CHANNEL_D->do_channel(this_object(), "rumor",
  #         "听说" + ob->name(1) + "从成昆那里学习到了幻阴指法。");
  defp grant(inner) do
    case PlayerEffect.dispatch(inner[:id], effects_for(inner)) do
      :sent ->
        Communication.announce(
          "rumor",
          "听说#{inner[:name]}从成昆那里学习到了幻阴指法。\n"
        )

      :offline ->
        :ok
    end

    nil
  end

  @doc false
  def effects_for(inner) do
    skill_effects(inner) ++
      [
        {:set_mark, @mark, 1},
        {:text, "{color foreground=\"cyan\"}你从成昆那里学习到了幻阴指法。{/color}\n"}
      ]
  end

  # `set_skill` 只在「当前 < 10」时下发，否则会把高等级玩家降回 10。
  defp skill_effects(inner) do
    if to_int(inner[:skill_level]) < @gift_level do
      [{:set_skill, @skill, @gift_level}]
    else
      []
    end
  end

  @doc false
  def eligible?(player) do
    stats = get_in_meta(player, :stats)
    meta = Map.get(player, :meta) || %{}
    marks = Map.get(meta, :marks) || %{}

    Stats.skill(stats, @skill) < 1 and
      family_name(player) != nil and
      family_name(player) != @deny_family and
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

  defp family_name(player) do
    case get_in_meta(player, :family) do
      %{family_name: name} when is_binary(name) -> name
      map when is_map(map) -> Map.get(map, "family_name")
      _ -> nil
    end
  end

  defp marked?(marks, key) do
    Map.get(marks, key) not in [nil, 0, false]
  end

  defp marks(player) do
    Map.get(Map.get(player, :meta) || %{}, :marks) || %{}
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
