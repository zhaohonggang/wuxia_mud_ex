defmodule Kantele.Character.DeathCommand do
  @moduledoc """
  生死玄关命令：`death`（对应 LPC `cmds/skill/death.c`）

  元婴出世（`animaout`）后，在安全休息处闭关打通生死玄关。打通后
  `meta.env[:death]` 置真，死亡掉技能概率从 100% 降为按实战经验分档
  （见 `Kantele.Character.DeathPenalty.skill_loss_chance/1`）。

  ## LPC 语义（`cmds/skill/death.c`）

  门槛（按顺序）：
  1. 未练成元婴出世 → 「你还没有练成元婴出世，谈什么生死玄关？」
  2. 已打通生死玄关 → 「你已经打通生死玄关了，没有必要再来一遍！」
  3. 房间非 `no_fight` → 「在这里打通生死玄关？不太安全吧？」
  4. 房间非 `sleep_room` → 「你得找一个能够休息的地方闭关修行。」
  5. 忙碌 → 「你现在正忙着呢。」
  6. 潜能不足 1000 → 「你的潜能不够，没法闭关修行以打通生死玄关。」
  7. 气 < 90% → 「你现在的气太少了，无法静心闭关。」
  8. 精 < 90% → 「你现在的精太少了，无法静心闭关。」
  9. max_jingli < 2000 → 「你觉得精力颇有不足，看来目前还难以打通生死玄关。」
  10. 精力 < 90% → 「你现在的精力太少了，无法静心闭关。」

  过程（LPC `call_out` 循环，每轮）：`learned_points +1`；9/10 继续（静默）；
  1/10 掷 `random(40000) < int` 命中即打通（`set("death", 1)` + 传闻），
  否则随机一句闭关台词。

  Ex 是一次性命令：每次调用等价于 LPC 的一轮循环（与 `animaout` 同约定），
  判定抽成 `try_death/2`（可注入随机函数）便于定向测试。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Combat
  alias Kantele.Character.DeathPenalty
  alias Kantele.Character.Records
  alias Kantele.Communication

  @meditate_msgs [
    "你闭目凝神，试图进入无我境界。\n",
    "你试图将元神与肢体分离，然后参悟生死之道。\n",
    "你试图将元神逼出七窍，然后周游四处复又收回。\n",
    "你缓缓呼吸吐纳，将空气中水露皆收为己用。\n"
  ]

  def run(conn, params) do
    character = conn.character
    vitals = character.meta.vitals
    stats = character.meta.stats

    # `params[:room_flags]` 仅供单测注入；真实分发不带该键，走房间真实 flags
    room_flags = Map.get(params, :room_flags) || Kantele.World.room_flags(character.room_id)

    available_potential =
      (Map.get(stats, :potential) || 0) - (Map.get(stats, :learned_points) || 0)

    cond do
      not animaout?(character) ->
        fail(conn, "你还没有练成元婴出世，谈什么生死玄关？\n")

      DeathPenalty.death_gate?(character) ->
        fail(conn, "你已经打通生死玄关了，没有必要再来一遍！\n")

      "no_fight" not in room_flags ->
        fail(conn, "在这里打通生死玄关？不太安全吧？\n")

      "sleep_room" not in room_flags ->
        fail(conn, "你得找一个能够休息的地方闭关修行。\n")

      Combat.busy?(character.meta.combat) ->
        fail(conn, "你现在正忙着呢。\n")

      available_potential < 1000 ->
        fail(conn, "你的潜能不够，没法闭关修行以打通生死玄关。\n")

      vitals.qi * 100 / max(vitals.max_qi, 1) < 90 ->
        fail(conn, "你现在的气太少了，无法静心闭关。\n")

      vitals.jing * 100 / max(vitals.max_jing, 1) < 90 ->
        fail(conn, "你现在的精太少了，无法静心闭关。\n")

      vitals.max_jingli < 2000 ->
        fail(conn, "你觉得精力颇有不足，看来目前还难以打通生死玄关。\n")

      vitals.jingli * 100 / max(vitals.max_jingli, 1) < 90 ->
        fail(conn, "你现在的精力太少了，无法静心闭关。\n")

      true ->
        do_death(conn, character, vitals)
    end
  end

  def run_bare(conn, %{}) do
    run(conn, %{})
  end

  @doc """
  LPC `death.c` 的一轮判定（可注入随机函数）：

  - `:continue` —— `random(10) != 0`（9/10）：继续闭关，无状态变化
  - `:meditate` —— 掷中 1/10 但 `random(40000) >= int`：随机闭关台词
  - `:success`  —— 打通生死玄关，写出 `env[:death]`

  `rand` 注入形如 `fn _ -> 1 end` 可强制走 `:success` 分支。

  注：`rand` 返回 1..n，LPC `random(n)` 返回 0..n-1，故第二个判定用
  `rand.(40_000) - 1 < int` 对齐 `random(40000) < int` 的概率。
  """
  def try_death(character, rand \\ &:rand.uniform/1) do
    stats = Map.get(Map.get(character, :meta) || %{}, :stats) || %{}
    int = Map.get(stats, :int) || 0

    cond do
      rand.(10) != 1 -> :continue
      rand.(40_000) - 1 < int -> :success
      true -> :meditate
    end
  end

  defp animaout?(character) do
    env = Map.get(character.meta, :env) || %{}
    Map.get(env, :animaout, false) == true or Map.get(env, "animaout", false) == true
  end

  defp do_death(conn, character, vitals) do
    character = %{character | meta: bump_learned_points(character.meta)}

    case try_death(character) do
      :success -> succeed(conn, character, vitals)
      :meditate -> meditate(conn, character)
      :continue -> meditate(conn, character)
    end
  end

  @doc """
  打通生死玄关（`me->set("death", 1)`）的落地，抽成公开函数供定向测试覆盖。
  """
  def grant_death_gate(character) do
    DeathPenalty.put_death_gate(character, true)
  end

  defp succeed(conn, character, _vitals) do
    character = grant_death_gate(character)
    Records.save(character)

    Communication.announce(
      "rumor",
      "听说#{character.name}经过闭关苦修，终于参悟出生死之道，打通了生死玄关。\n"
    )

    conn
    |> put_character(character)
    |> render(
      CommandView,
      "text",
      %{
        text:
          "只见你头上现出万朵金莲，光华四射，一时间麝香扑鼻、氤氲遍地！\n" <>
            "你觉得精力源源而生，忽然心如止水，如身出天际，无源无尽、登时大彻大悟。\n"
      }
    )
    |> prompt(CommandView, "prompt", %{})
  end

  defp meditate(conn, character) do
    conn
    |> put_character(character)
    |> render(
      CommandView,
      "text",
      %{
        text: "你盘膝坐下，开始冥神运功，闭关修行。\n" <> Enum.random(@meditate_msgs)
      }
    )
    |> prompt(CommandView, "prompt", %{})
  end

  defp bump_learned_points(%{stats: stats} = meta) when is_map(stats) do
    Map.put(
      meta,
      :stats,
      Map.put(stats, :learned_points, (Map.get(stats, :learned_points) || 0) + 1)
    )
  end

  defp bump_learned_points(meta), do: meta

  defp fail(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
