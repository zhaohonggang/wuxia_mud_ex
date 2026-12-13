defmodule Kantele.World.RoomActions.Beijing.Wenmiao.Pray do
  @moduledoc """
  `d/beijing/wenmiao.c` 的 `do_pray`（LPC 动词 `pray`）：文庙祈福 / 生日祝福。

  LPC 原文逻辑：

      age = me->query("age"); month = me->age_month(); exp = me->query("combat_exp");
      if (is_busy) return notify_fail("你现在正忙着呢，没法静下心来祈祷。");
      message_vision(HIG "\\n$N跪在神像前，恭恭敬敬的磕了三个响头，然后默默的祈祷着。");
      if (age > 15 && month == 1) {
          if (query("birthgift/"+age)) { 重复展示贺卡 + 「你获得过N次生日祝福」; busy 3; }
          pot = 按 combat_exp 分档 age*3000/2000/1500/1000，封顶 123450;
          add("potential", pot); add("skybook/guard/death", 1);
          set("birthgift/"+age, 1); 贺卡 + busy 3;
      }
      tell_object("你感觉自己的祈祷没有任何效果。"); start_busy(1 + random(5));

  ## 数据落点

  - `birthgift/<age>`：`meta.env` 平铺字符串键（与 `can_perform/...` 同构）。
  - 死亡保护：`DeathPenalty.put_protection/2`（`skybook/guard/death`）。

  ## 已知差异

  年龄由 `Kantele.Character.AgeEvent` 每 2 秒心跳累积 `mud_age`，与 LPC
  `update_age()` 对齐；新角色在 `SetupController` 里锚定 `age_last_set`，
  转生后 `mud_age` 归零。生日祝福分支依赖 `age > 15`，即需约 2 个 LPC 年
  （现实约 61 天）才会自然达到，定向测试通过注入 `mud_age` 覆盖。

  贺卡的 ANSI 颜色（HIR/HIW/...）按项目约定不保留（EX 消息层无 ANSI 着色）；
  贺卡文本由脚本从 C 源码逐字还原（含 `\\` 转义与行内空格），不做手工重排。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Age
  alias Kantele.Character.Combat
  alias Kantele.Character.DeathPenalty
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.ChineseNumber
  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2]

  @gift_cap 123_450

  # LPC `combat_exp` 分档：{门槛, age 的倍率}（未命中走默认 1000）
  @potential_tiers [
    {50_000_000, 3000},
    {10_000_000, 2000},
    {1_000_000, 1500}
  ]
  @potential_default_multiplier 1000

  @birthday_card Enum.join(
                   [
                     "     ┍----------------------------------------┑",
                     "     ┃  ┌----------------------------------┐  ┃",
                     "     ┃  │             生日快乐             │  ┃",
                     "     ┃  │                                  │  ┃",
                     "     ┃  │             *  *r*  *            │  ┃",
                     "     ┃  │          * *a* ^Y^ *i* *         │  ┃",
                     "     ┃  │         *m*^Y^*^\\^*^Y^*s*        │  ┃",
                     "     ┃  │         ^Y^*\\*e*/*l*/*^Y^        │  ┃",
                     "     ┃  │         *\\*t*|Y^\\^Y|*l*/*        │  ┃",
                     "     ┃  │        *s*|Y^\\\\^/^//^Y|*a*       │  ┃",
                     "     ┃  │        ^Y^\\\\_^\\\\\\//^_//^Y^       │  ┃",
                     "     ┃  │        ^\\_^\\_\\_\\//_/_/^_/^       │  ┃",
                     "     ┃  │         ^^\\_^\\_\\\\/_/^_/^^        │  ┃",
                     "     ┃  │           ^^\\_ \\// _/^^          │  ┃",
                     "     ┃  │               \\_\\_/              │  ┃",
                     "     ┃  │                /|\\               │  ┃",
                     "     ┃  │               /\\\\/\\              │  ┃",
                     "     ┃  │                                  │  ┃",
                     "     ┃  │                  炎黄群侠传恭贺  │  ┃",
                     "     ┃  └----------------------------------┘  ┃",
                     "     ┗----------------------------------------┛"
                   ],
                   "\n"
                 ) <> "\n"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = conn.character

    if Combat.busy?(character.meta.combat) do
      Helpers.render_to_player(conn, "你现在正忙着呢，没法静下心来祈祷。\n")
    else
      conn =
        Helpers.broadcast_vision(
          conn,
          room_id,
          "\n$N跪在神像前，恭恭敬敬的磕了三个响头，然后默默的祈祷着。\n"
        )

      if Age.age(character) > 15 and Age.age_month(character) == 1 do
        birthday(conn, character, Age.age(character))
      else
        character = with_busy(character, :rand.uniform(5))

        conn
        |> Helpers.render_to_player("你感觉自己的祈祷没有任何效果。\n")
        |> put_character(character)
      end
    end
  end

  # ---- 生日分支 ----

  defp birthday(conn, character, age) do
    if birthgift?(character, age) do
      character = with_busy(character, 3)

      conn
      |> Helpers.render_to_player(@birthday_card)
      |> Helpers.render_to_player(
        "               你获得过#{ChineseNumber.chinese(birthgift_count(character))}次生日祝福\n\n"
      )
      |> put_character(character)
    else
      pot = min(potential_gift(character, age), @gift_cap)

      character =
        character
        |> add_potential(pot)
        |> grant_protection()
        |> mark_birthgift(age)
        |> with_busy(3)

      Records.save(character)

      conn
      |> Helpers.render_to_player("生日快乐，你获得了#{ChineseNumber.chinese(pot)}点潜能祝福。\n")
      |> Helpers.render_to_player(@birthday_card <> "\n")
      |> put_character(character)
    end
  end

  # LPC：exp >= 5千万 → age*3000；>= 1千万 → age*2000；>= 100万 → age*1500；否则 age*1000
  defp potential_gift(character, age) do
    combat_exp = Map.get(character.meta.stats, :combat_exp) || 0

    multiplier =
      Enum.find_value(@potential_tiers, @potential_default_multiplier, fn {threshold, mult} ->
        if combat_exp >= threshold, do: mult
      end)

    age * multiplier
  end

  defp add_potential(character, pot) do
    stats = Stats.add_potential(character.meta.stats, pot)
    %{character | meta: %{character.meta | stats: stats}}
  end

  defp grant_protection(character) do
    DeathPenalty.put_protection(character, DeathPenalty.protection_count(character) + 1)
  end

  # ---- birthgift/<age> 标记 ----

  defp birthgift?(character, age), do: truthy?(env_get(character, birthgift_key(age)))

  defp mark_birthgift(character, age), do: env_put(character, birthgift_key(age), 1)

  defp birthgift_key(age), do: "birthgift/#{age}"

  defp birthgift_count(character) do
    env = Map.get(character.meta, :env) || %{}

    Enum.count(env, fn
      {key, _value} when is_binary(key) -> String.starts_with?(key, "birthgift/")
      _ -> false
    end)
  end

  # ---- 辅助 ----

  defp with_busy(character, rounds) do
    combat = Combat.start_busy(character.meta.combat, rounds)
    %{character | meta: %{character.meta | combat: combat}}
  end

  defp env_get(character, key), do: Map.get(Map.get(character.meta, :env) || %{}, key)

  defp env_put(character, key, value) do
    env = Map.put(Map.get(character.meta, :env) || %{}, key, value)
    %{character | meta: %{character.meta | env: env}}
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true
end
