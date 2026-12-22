defmodule Kantele.Item.Effect.Gift do
  @moduledoc """
  天赋仙丹食用效果（LPC `clone/fam/gift/gift.c::do_effect(me)` 及三件特殊仙丹）。

  覆盖物品（`meta.effect.kind` 分派，均为 LPC `only_do_effect = 1`）：

  - `"gift"`：12 颗天赋仙丹（`str1..3`/`int1..3`/`con1..3`/`dex1..3`）——
    成功率 `gift_point`（50/70/85），成功时对应天赋属性永久 +1，并记录
    `gift/<type>/{all,fail,succeed}` 与 `gift/gift_all` 计数；
  - `"perwan"`：萦香丸（`per >= 40` 呕吐，否则 `per + 1`）；
  - `"kardan"`：福缘丹（`kar >= 30` 呕吐，否则 `kar + 1`）；
  - `"youthdan"`：驻颜丹（已有 `special_skill/youth` 呕吐，否则授予之）。

  ## LPC 对齐（`gift.c` 逐行）

      point = query("gift_point");
      if (is_sub(query("gift_type"), me->query("env/no_gift"))) → 拒绝
      if (me->query("special_skills/emperor")) point += 25;
      if (me->query("special_skill/queen"))    point += 20;
      if (me->query("special_skills/lonely"))  point += 15;
      if (me->query("special_skill/lucky"))    point += 10;
      message_vision("$N一仰脖，吞下了一<unit><name>。\n", me);
      me->add("gift/<type>/all", 1); me->add("gift/gift_all", 1);
      if (all > 10) tell_object("你觉得这药好象没什么效果。\n");
      else if (random(100) >= point) { tell_object("不过你觉得这药好像没起到什么作用。\n"); fail += 1; }
      else { tell_object(gift_msg); tell_object("你的<gift_name>永久增加一点。\n"); succeed += 1; me->add(type, 1); }
      add_amount(-1); if (query_amount() < 1) destruct(this_object());

  ## EX 落点

  - 计数落在 `character.meta.marks`（落盘 `character_metadata.marks`，等价 LPC dbase
    `query("gift/<type>/all")` 的跨登持久），键名 `gift/<type>/all|fail|succeed`、
    `gift/gift_all`；
  - 属性 +1 写 `character.meta.stats.<type>`（`str`/`int`/`con`/`dex`；per/kar 同理）；
  - `special_skill/youth` 写 `character.attributes["special_skills"]["youth"] = true`
    并镜像进 `meta.env[:special_skills]`（与 `BornPlayer.grant/2` 同形，登录回灌）；
  - `message_vision` 的 `$N` 替换与房间广播由调用方（`EatCommand`）负责；
    本模块返回 `%{vision: 房间文案, self_text: 本人私发文案}`。
  - 随机源可经 `opts[:random]` 注入 0..99 的整数（测试固定成败用）；
    端到端测试亦可设置 `Application.put_env(:ex_venture, :gift_random, n)` 作为进程外注入点，
    优先级低于 `opts[:random]`，生产环境未设置时行为不变。

  ## 已知差异（记录在案）

  LPC `COMBINED_ITEM` 的 `query_autoload`（登录按 amount 恢复叠放数量）在 EX 不建模，
  仙丹按单件实例处理：吃一颗消耗一个实例（与其它物品实例口径一致）。
  """

  alias Kantele.Character.SpecialSkills

  @gift_kinds ~w(gift perwan kardan youthdan)
  @max_per_type 10
  @perwan_limit 40
  @kardan_limit 30

  @doc "是否为天赋仙丹类（`meta.effect.kind` 命中）"
  def effect_kind(meta) when is_map(meta) do
    case Map.get(meta, :effect) || Map.get(meta, "effect") do
      %{} = effect ->
        Map.get(effect, :kind) || Map.get(effect, "kind")

      _ ->
        nil
    end
  end

  def effect_kind(_), do: nil

  @doc "是否由本模块处理（`EatCommand.edible?/1` 的 `only_do_effect` 放宽依据）"
  def gift_effect?(meta), do: effect_kind(meta) in @gift_kinds

  @doc """
  应用天赋仙丹效果。

  返回 `{:ok, character, %{vision: vision_text, self_text: self_text}}` 或
  `{:reject, text}`（LPC `notify_fail`）。
  """
  def apply(character, item, opts \\ []) do
    meta = item.meta || %{}

    case effect_kind(meta) do
      "gift" -> apply_gift(character, item, meta, opts)
      "perwan" -> apply_stat_pill(character, item, :per, @perwan_limit, "你发觉你的容貌变得漂亮多了。\n")
      "kardan" -> apply_stat_pill(character, item, :kar, @kardan_limit, "你觉得你的运气开始好起来了。\n")
      "youthdan" -> apply_youth(character, item)
      _ -> {:reject, "#{item.name} 怎么吃？\n"}
    end
  end

  # ---- gift.c::do_effect ------------------------------------------------------

  defp apply_gift(character, item, meta, opts) do
    {type, gift_name, base_point, msg, unit} = gift_params(meta)

    if no_gift?(character, type) do
      {:reject, "你设置了不服用#{gift_name}(#{type})类仙丹，如需服用请取消限制。\n"}
    else
      point = base_point + skill_bonus(character)
      vision = "$N一仰脖，吞下一#{unit}#{item.name}。\n"
      {all, marks} = bump_all_marks(character.meta.marks || %{}, type)

      {character, self_text} =
        settle_gift(character, type, gift_name, msg, point, all, marks, opts)

      {:ok, character, %{vision: vision, self_text: self_text}}
    end
  end

  defp gift_params(meta) do
    effect = Map.get(meta, :effect) || %{}
    type = to_string(Map.get(effect, :type) || "str")

    {
      type,
      Map.get(effect, :name) || type,
      to_int(Map.get(effect, :point)),
      Map.get(effect, :msg) || "",
      Map.get(meta, :base_unit) || Map.get(meta, :unit) || "颗"
    }
  end

  # `me->add("gift/<type>/all", 1)` + `me->add("gift/gift_all", 1)`
  defp bump_all_marks(marks, type) do
    all = (Map.get(marks, "gift/#{type}/all", 0) || 0) + 1

    marks =
      marks
      |> Map.put("gift/#{type}/all", all)
      |> Map.put("gift/gift_all", (Map.get(marks, "gift/gift_all", 0) || 0) + 1)

    {all, marks}
  end

  defp settle_gift(character, type, gift_name, msg, point, all, marks, opts) do
    cond do
      all > @max_per_type ->
        character = %{character | meta: %{character.meta | marks: marks}}
        {character, "你觉得这药好象没什么效果。\n"}

      lpc_random(100, opts) >= point ->
        marks =
          Map.put(marks, "gift/#{type}/fail", (Map.get(marks, "gift/#{type}/fail", 0) || 0) + 1)

        character = %{character | meta: %{character.meta | marks: marks}}
        {character, "不过你觉得这药好像没起到什么作用。\n"}

      true ->
        marks =
          Map.put(
            marks,
            "gift/#{type}/succeed",
            (Map.get(marks, "gift/#{type}/succeed", 0) || 0) + 1
          )

        stats = character.meta.stats || %{}
        current = Map.get(stats, String.to_atom(type), 0) || 0
        stats = Map.put(stats, String.to_atom(type), current + 1)

        character = %{character | meta: %{character.meta | marks: marks, stats: stats}}

        {character, msg <> "你的#{gift_name}永久增加一点。\n"}
    end
  end

  # `is_sub(query("gift_type"), me->query("env/no_gift"))`
  defp no_gift?(character, type) do
    env = Map.get(character.meta || %{}, :env) || %{}
    no_gift = Map.get(env, "no_gift") || Map.get(env, :no_gift) || ""

    is_binary(no_gift) and no_gift != "" and String.contains?(no_gift, type)
  end

  # LPC 四档特技加成（emperor +25 / queen +20 / lonely +15 / lucky +10）
  defp skill_bonus(character) do
    attrs = character.attributes || %{}

    bonus(attrs, "emperor", 25) + bonus(attrs, "queen", 20) +
      bonus(attrs, "lonely", 15) + bonus(attrs, "lucky", 10)
  end

  defp bonus(attrs, id, points), do: if(SpecialSkills.owned?(attrs, id), do: points, else: 0)

  # ---- 特殊仙丹（perwan / kardan）--------------------------------------------

  defp apply_stat_pill(character, item, stat, limit, success_text) do
    meta = item.meta || %{}
    unit = Map.get(meta, :unit) || Map.get(meta, :base_unit) || "粒"
    vision = "$N一仰脖，吞下一#{unit}#{item.name}。\n"

    stats = character.meta.stats || %{}
    current = Map.get(stats, stat, 0) || 0

    if current >= limit do
      {:ok, character, %{vision: vision <> "$N忽然“哇哇”，吐了一地。\n", self_text: "你觉得嘴里非常的苦。\n"}}
    else
      character = %{
        character
        | meta: %{character.meta | stats: Map.put(stats, stat, current + 1)}
      }

      {:ok, character, %{vision: vision, self_text: success_text}}
    end
  end

  # ---- 驻颜丹（youthdan）------------------------------------------------------

  defp apply_youth(character, item) do
    meta = item.meta || %{}
    unit = Map.get(meta, :unit) || Map.get(meta, :base_unit) || "粒"
    vision = "$N一仰脖，吞下一#{unit}#{item.name}。\n"
    attrs = character.attributes || %{}

    if SpecialSkills.owned?(attrs, "youth") do
      {:ok, character, %{vision: vision <> "$N忽然“哇哇”，吐了一地。\n", self_text: "你觉得嘴里非常的苦。\n"}}
    else
      character = grant_youth(character, attrs)
      {:ok, character, %{vision: vision, self_text: "你感觉自己的身体有了莫名其妙的变化。\n"}}
    end
  end

  # `me->set("special_skill/youth", 1)`：attributes 主形状 + env[:special_skills] 落盘镜像
  defp grant_youth(character, attrs) do
    specials = Map.get(attrs, "special_skills", %{}) || %{}
    attrs = Map.put(attrs, "special_skills", Map.put(specials, "youth", true))

    env = Map.get(character.meta || %{}, :env, %{}) || %{}
    existing = Map.get(env, :special_skills, []) || []

    env =
      if "youth" in existing do
        env
      else
        Map.put(env, :special_skills, existing ++ ["youth"])
      end

    %{character | attributes: attrs, meta: %{character.meta | env: env}}
  end

  # ---- helpers ---------------------------------------------------------------

  # LPC `random(n)` → 0..n-1；测试可经 opts[:random] 或 :gift_random 应用配置注入。
  defp lpc_random(n, opts) do
    case {Keyword.get(opts, :random), Application.get_env(:ex_venture, :gift_random)} do
      {value, _} when is_integer(value) -> value
      {_, value} when is_integer(value) -> value
      _ -> :rand.uniform(n) - 1
    end
  end

  defp to_int(value) when is_integer(value), do: value
  defp to_int(_), do: 0
end
