defmodule Kantele.World.RoomActions.City.Wumiao2.Pray do
  @moduledoc """
  `d/city/wumiao2.c` 的 `do_pray`（LPC 动词 `pray`）：武庙二楼节假日祈福。

  LPC 原文逻辑：

      date = localtime(time());            // 现实钟，非游戏钟
      year/month/day/wday = date[LT_YEAR/LT_MON+1/LT_MDAY/LT_WDAY];
      festival = "festival/" + year + "/" + month;
      if (is_busy) return notify_fail("你现在正忙着呢，没法静下心来祈祷。");
      message_vision(HIG "$N跪在神像前，恭恭敬敬的磕了三个响头，然后默默的祈祷着。");
      if (query(festival) == day)
          return notify_fail("但是你今天已经被祝福过了（请明天再来吧）。");
      i = 1;
      if (query("mobile")) i *= 2; else tell_object("你还没绑定手机号码...双倍奖励。");
      if (!wday || wday == 6)      { i *= 2; tell "今天是周末，奖励加倍^_^"; }
      // 公历节日（solar_day）逐条比对 → i *= 2 + tell
      // 农历节日（lunar_day）逐条比对 → i *= 2 + tell + (exp>=100000 送脑白金)
      add("state/jifen", i); add("state/pray", 1);
      pot = exp / 100;  if (pot < 5000) pot = 5000;  pot *= i;  if (pot > 50000) pot = 50000;
      pot = improve_potential(pot);
      if (query("skybook/guard/death") < i) set("skybook/guard/death", i);
      set(festival, day);
      message_vision(HIW "$N获得了N点潜能奖励和M点积分。");
      start_busy(3);

  ## 时钟口径

  LPC 用 `localtime(time())`——**现实**日历。EX 的 `GameTime.Calendar.localtime/1`
  是**游戏**钟（1996 起点、12 倍速），不可用于节日判定；故此处走
  `Calendar.real_localtime/1`（真实墙钟 UTC+8，weekday 按 C `tm_wday` 语义：
  0=周日、6=周六）。

  ## 已知差异

  1. **农历节日**：已由 `Kantele.World.GameTime.LunarCalendar`（LPC `CalConv()`
     表逐字移植）接通；`lunar_festival/1` 用真实墙钟日期换算农历后比对
     `@lunar_day` 九条（见 `lunar_days/0`）。
  2. **节日礼物「脑白金」**：农历节日且 `combat_exp >= 100000` 时把
     `naobaijin` 实例放入背包（LPC `new(GIFT)->move(me)`）；食用效果见
     `Kantele.Item.Effect.Naobaijin`。
  3. **手机绑定**：EX 无 `mobile` 命令（架构性永久不做），故 `query("mobile")`
     恒假 → 恒走 LPC 的 else 分支（提示绑定可双倍）。这与 LPC 对「未绑定玩家」
     的行为完全一致，不算简化。

  ANSI 颜色按项目约定不保留。
  """
  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.Character.DeathPenalty
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.ChineseNumber
  alias Kantele.World.GameTime.Calendar
  alias Kantele.World.GameTime.LunarCalendar
  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2]

  # LPC `solar_day`（公历节日；颜色名已去色）
  @solar_day [
    {1, 1, "元旦"},
    {4, 5, "清明节"},
    {5, 1, "国际劳动节"},
    {10, 1, "中国国庆节"}
  ]

  # LPC `lunar_day`（农历节日）——数据原样保留；农历换算未建模，暂不可达。
  @lunar_day [
    {1, 1, "春节"},
    {1, 15, "元宵节"},
    {5, 5, "端午节"},
    {7, 7, "七夕乞巧节"},
    {8, 15, "中秋节"},
    {9, 9, "重阳节"},
    {12, 8, "腊八节"},
    {12, 23, "小年"},
    {12, 30, "除夕"}
  ]

  @potential_floor 5_000
  @potential_cap 50_000

  @impl true
  def run(conn, %{room_id: room_id} = params) do
    character = conn.character

    if Combat.busy?(character.meta.combat) do
      Helpers.render_to_player(conn, "你现在正忙着呢，没法静下心来祈祷。\n")
    else
      conn =
        Helpers.broadcast_vision(
          conn,
          room_id,
          "$N跪在神像前，恭恭敬敬的磕了三个响头，然后默默的祈祷着。\n"
        )

      # `params[:now]` 仅供单测注入（真实分发不带该键，恒取系统时钟）
      today = Calendar.real_localtime(Map.get(params, :now, :os.system_time(:second)))
      key = festival_key(today.year, today.month)

      if env_get(character, key) == today.day do
        Helpers.render_to_player(conn, "但是你今天已经被祝福过了（请明天再来吧）。\n")
      else
        bless(conn, character, today, key)
      end
    end
  end

  # ---- 祝福结算 ----

  defp bless(conn, character, today, key) do
    {multiplier, conn, gift?} = apply_multipliers(conn, today)

    if gift? do
      conn = Helpers.render_to_player(conn, "你得到节日礼物脑白金^_^\n")

      instance = %Kalevala.World.Item.Instance{
        id: Kalevala.World.Item.Instance.generate_id(),
        item_id: "naobaijin",
        created_at: DateTime.utc_now()
      }

      character = %{character | inventory: [instance | character.inventory]}
      bless_settlement(conn, character, today, key, multiplier)
    else
      bless_settlement(conn, character, today, key, multiplier)
    end
  end

  defp bless_settlement(conn, character, today, key, multiplier) do
    # LPC add("state/jifen", i) / add("state/pray", 1)
    meta = PlayerMeta.put_jifen(character.meta, PlayerMeta.jifen(character.meta) + multiplier)
    character = %{character | meta: meta}
    character = env_put(character, "state/pray", int_env(character, "state/pray") + 1)

    # pot = exp / 100（下限 5000，乘倍率后封顶 50000），improve_potential 封顶发放
    base = div(Map.get(character.meta.stats, :combat_exp) || 0, 100)
    requested = min(max(base, @potential_floor) * multiplier, @potential_cap)
    {character, granted} = improve_potential(character, requested)

    # if (guard/death < i) set(guard/death, i)
    character =
      if DeathPenalty.protection_count(character) < multiplier do
        DeathPenalty.put_protection(character, multiplier)
      else
        character
      end

    character =
      character
      |> env_put(key, today.day)
      |> with_busy(3)

    Records.save(character)

    conn
    |> Helpers.broadcast_vision(
      character.room_id,
      "$N获得了#{ChineseNumber.chinese(granted)}点潜能奖励和#{ChineseNumber.chinese(multiplier)}点积分。\n"
    )
    |> put_character(character)
  end

  # 依次叠加：手机（EX 恒未绑定）→ 周末 → 公历节日 → 农历节日
  defp apply_multipliers(conn, today) do
    conn =
      Helpers.render_to_player(
        conn,
        "你还没绑定手机号码，输入`mobile`根据提示绑定手机可获得双倍奖励。\n"
      )

    {i, conn} =
      if today.weekday in [0, 6] do
        {2, Helpers.render_to_player(conn, "今天是周末，奖励加倍^_^\n")}
      else
        {1, conn}
      end

    {i, conn} =
      case solar_festival(today) do
        nil -> {i, conn}
        name -> {i * 2, Helpers.render_to_player(conn, "今天是#{name}，奖励加倍^_^\n")}
      end

    {i, conn} = lunar_multiplier(conn, today, i)
    exp = Map.get(conn.character.meta.stats, :combat_exp) || 0
    {i, conn, lunar_festival(today) != nil and exp >= 100_000}
  end

  defp solar_festival(%{month: month, day: day}) do
    Enum.find_value(@solar_day, fn {m, d, name} ->
      if m == month and d == day, do: name
    end)
  end

  # 农历节日加倍（LPC `lunar_day` 比对）。礼物「脑白金」由 apply_multipliers 的
  # 第三返回值标记，在 bless/4 中与角色背包一起落地（put_character 只调一次）。
  defp lunar_multiplier(conn, today, i) do
    case lunar_festival(today) do
      nil ->
        {i, conn}

      name ->
        {i * 2, Helpers.render_to_player(conn, "今天是#{name}，奖励加倍^_^\n")}
    end
  end

  @doc """
  农历节日名（LPC `/cmds/usr/time->to_lunar()` + `lunar_day` 比对）。

  `today` 为 `Calendar.real_localtime/1` 的结果（真实墙钟 UTC+8）。
  年份超出 `LunarCalendar` 表范围（1937–2031）时返回 `nil`——LPC 该情形下
  复用全局 `LunarYear` 旧值（未定义行为），EX 选择不误加倍。
  """
  def lunar_festival(%{year: year, month: month, day: day}) do
    case LunarCalendar.to_lunar(year, month, day) do
      {:ok, lunar} ->
        Enum.find_value(@lunar_day, fn {m, d, name} ->
          if m == lunar.month and d == lunar.day, do: name
        end)

      {:error, _} ->
        nil
    end
  end

  def lunar_festival(_), do: nil

  @doc "农历节日表（LPC `lunar_day` 原样，供未来农历换算复用）"
  def lunar_days(), do: @lunar_day

  @doc "公历节日表（LPC `solar_day` 原样，去色）"
  def solar_days(), do: @solar_day

  # ---- 辅助 ----

  defp improve_potential(character, requested) do
    stats = character.meta.stats
    before = Stats.potential(stats)
    stats = Stats.improve_potential(stats, requested, character)
    granted = Stats.potential(stats) - before

    {%{character | meta: %{character.meta | stats: stats}}, granted}
  end

  defp with_busy(character, rounds) do
    combat = Combat.start_busy(character.meta.combat, rounds)
    %{character | meta: %{character.meta | combat: combat}}
  end

  defp festival_key(year, month), do: "festival/#{year}/#{month}"

  defp env_get(character, key), do: Map.get(Map.get(character.meta, :env) || %{}, key)

  defp env_put(character, key, value) do
    env = Map.put(Map.get(character.meta, :env) || %{}, key, value)
    %{character | meta: %{character.meta | env: env}}
  end

  defp int_env(character, key) do
    case env_get(character, key) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end
end
