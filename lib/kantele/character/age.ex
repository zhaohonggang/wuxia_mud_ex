defmodule Kantele.Character.Age do
  @moduledoc """
  玩家年龄换算（对应 LPC `clone/user/user.c` 的 `update_age()` / `age_month()`）。

  LPC 原文：

      age   = query("age_modify") + query("mud_age") / (86400 * 365 / DATE_SCALE) + 14;
      month = query("mud_age") / (86400 * 365 / 12 / DATE_SCALE) + 1;
      if (month > 12) month = 1;

  `DATE_SCALE` = 12（现实 1 秒 = 游戏 12 秒），`mud_age` 以**现实秒**累计
  （`update_age()` 每次心跳 `add("mud_age", delta)`，单次 delta 上限 100）：

  - 一年 = `86400 * 365 / 12` = 2_628_000 秒（约 30.4 天现实时间）
  - 一月 = `86400 * 365 / 12 / 12` = 219_000 秒（约 2.53 天）

  ## 心跳累积（`advance/2`）

  `clone/user/user.c:207-244` 的 `update_age()` 由 heart_beat 调用：

      if (!last_age_set) { last_age_set = time(); add("mud_age", 0); }
      delta = time() - last_age_set;  if (delta > 100) delta = 100;
      if (!environment() || !environment()->is_chat_room() || !query("env/halt_age"))
          add("mud_age", delta);
      last_age_set = time();
      age = age_modify + mud_age / (86400*365/12) + 14;

  EX 由 `Kantele.Character.AgeEvent` 每 2 秒（LPC heart_beat 周期）投递一次
  `character/age_tick`，调本模块的 `advance/2` 落 `env[:mud_age] / :age /
  :age_last_set / :age_tick_count`。所有字段随 `Records.save/1` 落盘。
  """

  # 86400 * 365 / 12
  @seconds_per_year 2_628_000
  # 86400 * 365 / 12 / 12
  @seconds_per_month 219_000
  @base_age 14

  @doc "当前年龄（LPC `query(\"age\")`）"
  def age(character) do
    age_modify(character) + div(mud_age(character), @seconds_per_year) + @base_age
  end

  @doc """
  当前年龄所处月份 1..12（LPC `age_month()`；13 归 1）。

  ## LPC 原样保留的一个怪现象

  `month = mud_age / 一月秒数 + 1`，只在 `mud_age` 头 12 个月里取到 2..12；
  一旦 `mud_age` 超过 12 个月，商恒 ≥ 12 → `month` 恒为 1。而 `age > 15`
  需要 `mud_age ≥ 2 年`，因此**「年龄 > 15」时 `month` 必然等于 1** ——
  文庙生日祝福的 `age > 15 && month == 1` 判定实际等价于只看年龄。
  这是 LPC 源码的既有行为（`clone/user/user.c:248-256`），本项目按原样移植，
  不做「修正」。
  """
  def age_month(character) do
    month = div(mud_age(character), @seconds_per_month) + 1
    if month > 12, do: 1, else: month
  end

  @doc "累计年龄秒数（LPC `query(\"mud_age\")`）"
  def mud_age(character), do: int_env(character, :mud_age)

  @doc "年龄修正（LPC `query(\"age_modify\")`）"
  def age_modify(character), do: int_env(character, :age_modify)

  @doc "一年/一月对应的年龄秒数（供心跳累积与测试使用）"
  def seconds_per_year(), do: @seconds_per_year
  def seconds_per_month(), do: @seconds_per_month

  @doc "单次心跳最大累积秒数（LPC `if (delta > 100) delta = 100`）"
  def max_delta(), do: 100

  @doc """
  跑一拍年龄成长（LPC `update_age()`），返回 `{:ok, new_character}` 或
  `:unchanged`（时钟未前进）。`now` 可注入真实秒，便于定向测试。

  - 首次调用：`env[:age_last_set]` 未设 → 只初始化时间戳，不加年龄（LPC
    `if (!last_age_set)` 分支）。
  - `halt_age` 且身处 `chat_room` → 只更新时间戳，不累积（LPC 条件原样）。
  """
  def advance(character, now \\ :os.system_time(:second)) when is_integer(now) do
    env = Map.get(character.meta, :env) || %{}
    last = int_env(character, :age_last_set)

    cond do
      last <= 0 ->
        {:ok, put_env(character, :age_last_set, now)}

      now <= last ->
        :unchanged

      true ->
        delta = min(now - last, max_delta())
        env = Map.put(env, :age_last_set, now)

        env =
          if halt_age?(character, env) do
            env
          else
            mud_age = int_env(character, :mud_age) + delta

            env
            |> Map.put(:mud_age, mud_age)
            |> Map.put(:age, age_modify(character) + div(mud_age, @seconds_per_year) + @base_age)
            |> Map.put(:age_tick_count, int_env(character, :age_tick_count) + 1)
          end

        {:ok, %{character | meta: %{character.meta | env: env}}}
    end
  end

  @doc "心跳计数（`AgeEvent` 用它决定何时落盘）"
  def tick_count(character), do: int_env(character, :age_tick_count)

  # LPC: `if (!environment() || !is_chat_room() || !halt_age) add("mud_age", delta)`
  # → 仅当「身处 chat_room 且设了 halt_age」才跳过。
  defp halt_age?(character, env) do
    truthy?(Map.get(env, :halt_age) || Map.get(env, "halt_age")) and
      "chat_room" in Kantele.World.room_flags(character.room_id)
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true

  defp put_env(character, key, value) do
    env = Map.put(Map.get(character.meta, :env) || %{}, key, value)
    %{character | meta: %{character.meta | env: env}}
  end

  defp int_env(character, key) do
    env = Map.get(character.meta, :env) || %{}

    case Map.get(env, key) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end
end
