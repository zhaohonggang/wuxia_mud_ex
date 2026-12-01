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
  alias Kantele.World.Story.{Lines, PlayerEffect}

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
      "江湖上有一门失传已久的功夫唤作幻阴指法，据说指风过处，寒气入骨，中者如坠冰窟。",
      "数十年前，这门功夫的传人一夜之间销声匿迹，只留下半本残卷，辗转流落江湖。",
      "这一日黄昏，$N正与众人茶楼闲谈，忽一灰袍人抛下一卷旧书，道：有缘者得之。",
      "$N展开书卷，指尖竟丝丝发凉，那书上赫然写着四个字：幻阴指法。",
      "你抬起头时，那灰袍人已消失在人海之中。",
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
