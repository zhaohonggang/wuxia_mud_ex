defmodule Kantele.Item.Effect.Naobaijin do
  @moduledoc """
  脑白金食用效果（LPC `clone/fam/max/naobaijin.c::do_effect()`）。

  LPC 原文顺序（严格保留）：

      me->add("combat_exp", 100000);
      me->add("potential", 10000);
      force    + can_improve → improve_skill(force, 1500000)
      mapped(force)    → can_improve → improve_skill(..., 1500000)
      parry    … 同上；dodge … 同上
      improve_neili(300); improve_jingli(300);
      me->add("magic_points", 500);
      destruct(this_object());

  项目统一约定：`improve_skill(skill, 1500000)` = `LearnGate.improve_skill/2`
  一次（+1 级，过经验门）。`improve_neili/jingli` 只抬上限，不改当前值
  （对应 LPC `user.c:609/620` 的 `add("max_neili"/"max_jingli", n)`）。

  ## 已知差异

  - LPC `query_jingli_limit()` 的 `improve/jingli` 百分比加成与映射内功的
    `query_jingli_improve()` 回调在 EX 中无对应字段/钩子，按 0 处理；
    其余公式（magic_points/30 + int*30、animaout +40%）按原样实现。
    EX 的 `RespirateEvent` 另用 con*10 估算，本模块**不复用**该估算，
    以免把两套不同口径混在一起。
  - LPC `log_file("static/using", ...)` 用 `Logger.info` 等价记录。
  """

  require Logger

  alias Kantele.Character.LearnGate
  alias Kantele.Character.NeiliLimit
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @gain_exp 100_000
  @gain_potential 10_000
  @gain_skill 1
  @gain_caps 300
  @gain_magic_points 500
  @usages ~w(force parry dodge)

  @vision "$N哈哈一笑，将一整盒脑白金连同盒子一块吞下肚去。\n"

  def vision(), do: @vision

  @doc """
  应用脑白金效果，返回 `{updated_character, vision_text}`。

  `item` 仅供调用方确认 `meta.effect.kind == "naobaijin"`；效果数值固定，
  与实例无关（与 LPC `do_effect()` 一致）。
  """
  def apply(character, _item) do
    stats = character.meta.stats || Stats.new()
    vitals = character.meta.vitals || Vitals.new()
    meta = character.meta || %{}

    stats =
      stats
      |> Map.update(:combat_exp, @gain_exp, &(&1 + @gain_exp))
      |> Stats.add_potential(@gain_potential)

    # LPC 顺序：usage 本体 → 映射特技；三组依次 force/parry/dodge
    stats = Enum.reduce(@usages, stats, &improve_usage/2)

    # 上限抬升必须在 magic_points +500 之前算（LPC improve_jingli 先于 add）
    vitals = improve_caps(vitals, stats, character)

    attributes =
      Map.update(character.attributes || %{}, "magic_points", @gain_magic_points, &(&1 + @gain_magic_points))

    character = %{
      character
      | attributes: attributes,
        meta: %{meta | stats: stats, vitals: vitals}
    }

    Logger.info(
      "#{character.name}(#{character.id}) eat 脑白金 at #{DateTime.utc_now() |> DateTime.to_string()}."
    )

    {character, @vision}
  end

  defp improve_usage(usage, stats) do
    mapped = Stats.mapped(stats, usage)
    stats = improve_one(stats, usage)

    if is_binary(mapped) and mapped != "" do
      improve_one(stats, mapped)
    else
      stats
    end
  end

  # LPC `if (me->can_improve_skill(s)) me->improve_skill(s, 1500000)`
  defp improve_one(stats, skill) do
    if LearnGate.can_improve_skill?(stats, skill) do
      {next, _ok?} = LearnGate.improve_skill(stats, skill)
      next
    else
      stats
    end
  end

  defp improve_caps(vitals, stats, character) do
    neili_limit = NeiliLimit.current(stats, character)
    neili_gain = min(@gain_caps, max(neili_limit - (vitals.max_neili || 0), 0))

    jingli_limit = jingli_limit(stats, character)
    jingli_gain = min(@gain_caps, max(jingli_limit - (vitals.max_jingli || 0), 0))

    vitals
    |> Map.put(:max_neili, (vitals.max_neili || 0) + neili_gain)
    |> Map.put(:max_jingli, (vitals.max_jingli || 0) + jingli_gain)
  end

  # LPC user.c:475-492 中 EX 可表达的部分
  defp jingli_limit(stats, character) do
    magic_points = Map.get(character.attributes || %{}, "magic_points", 0)
    limit = div(magic_points, 30) + (stats.int || 0) * 30

    if Map.get(character.meta.env || %{}, :animaout, false) == true do
      limit + div(limit * 4, 10)
    else
      limit
    end
  end
end
