defmodule Kantele.Character.RespirateCommand do
  @moduledoc """
  吐纳炼精：`respirate <耗精量>` / `tuna <耗精量>` / `吐纳` / `炼精`

  对应 LPC cmds/skill/respirate.c（132 行）。守卫顺序与文案照抄原文：

      age < 18 → pigging → busy → fighting → 无参/解析失败 →
      cost <= 0 → jing 不足 → qi% < 70 → no_fight（doing=="scheme" 豁免）

  成功后：写 `pending/respirate`、`respirate_cost` temp（镜像 LPC temp，
  权威状态在 conn.session[:respirate]）、`set_short_desc("正坐在地下吐纳炼精。")`，
  私发「你闭上眼睛开始打坐。\n」，房间广播「$N盘膝坐下，开始吐纳炼精。\n」，
  并投首跳（后续由 `Kantele.Character.RespirateEvent` 自续）。

  与 LPC 的已知模型差异（如实标注，不假装等价）：

  - LPC `start_busy` 是 callback busy（每跳回调 respirating/1）；EX 无 callback
    busy 引擎，用会话态 + 角色进程自投递 tick 等价表达（与 ClosedStepEvent /
    SuicideStepEvent 同模式，见 RespirateEvent 文档）。
  - LPC `doing == "scheme"` 是 dbase 字段；EX 计划态在 `conn.private[:scheme]`
    （SchemeStepEvent 约定），豁免判定查该会话态。
  - 不设最小耗精量：LPC 只拒 cost<=0（「你不是神仙！」）。EX 旧实现私加的
    `@min_cost 10` 已删除。
  - 无 enable 前置门槛：LPC respirate.c 原文无 enable 校验（与 exercise.c
    不同，后者有）。EX 旧实现的「必须先 enable」私加守卫已删除；每跳增益仍
    按有效内功取（未映射时仅基本内功折半，见 RespirateEvent）。
  """

  use Kalevala.Character.Command

  alias Kalevala.Event
  alias Kantele.Character.Age
  alias Kantele.Character.CharacterView
  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActions.Helpers

  @tick_interval 1000
  @short_desc "正坐在地下吐纳炼精。"

  def run(conn, params) do
    character = conn.character

    # 守卫顺序照抄 LPC respirate.c:15-40（age → pigging → busy → fighting →
    # 解析 → cost<=0 → jing → qi% → no_fight）。
    cond do
      Age.age(character) < 18 ->
        fail(conn, "你现在还小，以后再练吧！\n")

      "pigging" in Kantele.World.room_flags(character.room_id) ->
        fail(conn, "你还是专心拱猪吧！\n")

      Combat.busy?(character.meta.combat) ->
        fail(conn, "你现在正忙着呢！\n")

      Combat.fighting?(character.meta.combat) ->
        fail(conn, "战斗中吐纳，好象只有神仙才能做到。\n")

      true ->
        start_respirate(conn, params["arg"], character)
    end
  end

  defp start_respirate(conn, arg, character) do
    vitals = character.meta.vitals

    # LPC: `if (!arg || !sscanf(arg, "%d", cost))` → 无参或解析失败同文案；
    # 随后 `cost <= 0` → 「你不是神仙！」。sscanf "%d" 读前导整数并允许尾随
    # 任意字符（"50abc" → 50），此处用宽松解析复刻（见 parse_cost/1）。
    case parse_cost(arg) do
      :invalid ->
        fail(conn, "你要花多少精修行？\n")

      {:ok, cost} when cost <= 0 ->
        fail(conn, "你不是神仙！\n")

      {:ok, cost} when cost > vitals.jing ->
        fail(conn, "你现在精不足，无法修行精力！\n")

      {:ok, cost} ->
        cond do
          qi_ratio(vitals) < 70 ->
            fail(conn, "你现在身体状况太差了，无法集中精神！\n")

          no_fight_room?(character.room_id) and not scheme_active?(conn) ->
            fail(conn, "你无法在这个地方安心吐纳。\n")

          true ->
            begin_respirate(conn, character, cost)
        end
    end
  end

  defp begin_respirate(conn, character, cost) do
    # LPC: set_temp("pending/respirate", 1) + set_temp("respirate_cost", N)
    # + set_short_desc(...)。temp 是会话态不落盘（PlayerMeta 约定），键名用
    # LPC 同名以便将来与 pending/* 查询约定对齐；权威进度仍在 session。
    # 注意：Kalevala.Character 不实现 Access，put_in([:meta, ...]) 会炸——
    # 必须用结构体更新逐层改（make_command 对 character 的 put_in 同样有此雷，
    # 见其 new_state 实际只作用于 meta map）。这里按 meta 层显式更新。
    meta =
      character.meta
      |> Map.put(:short_desc, @short_desc)
      |> Map.update(:temp, %{}, & &1)
      |> PlayerMeta.put_temp("pending/respirate", 1)
      |> PlayerMeta.put_temp("respirate_cost", cost)

    character = %{character | meta: meta}

    schedule_first_tick()

    conn
    |> put_character(character)
    |> put_session("respirate", %{remaining: cost})
    |> Helpers.broadcast_vision(character.room_id, "$N盘膝坐下，开始吐纳炼精。\n")
    |> render(CommandView, "text", %{text: "你闭上眼睛开始打坐。\n"})
    |> render(CharacterView, "vitals")
    |> prompt(CommandView, "prompt", %{})
  end

  defp schedule_first_tick() do
    Process.send_after(
      self(),
      %Event{from_pid: self(), topic: "respirate/tick", data: %{}},
      @tick_interval
    )
  end

  defp fail(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # LPC `sscanf(arg, "%d", cost)`：跳过前导空白后读带符号整数，尾随字符忽略；
  # 无参或无整数前缀 → 失败。同理，"0" 解析成功得 0（由上层 <=0 分支处理）。
  defp parse_cost(nil), do: :invalid

  defp parse_cost(arg) when is_binary(arg) do
    case Integer.parse(String.trim(arg)) do
      {value, _rest} -> {:ok, value}
      :error -> :invalid
    end
  end

  defp parse_cost(_), do: :invalid

  # LPC respirate.c:36：qi*100/max_qi < 70 拒绝（这里取整比）。
  defp qi_ratio(%{qi: qi, max_qi: max_qi}) when max_qi > 0,
    do: div(qi * 100, max_qi)

  defp qi_ratio(_), do: 0

  defp no_fight_room?(room_id) when is_binary(room_id) do
    "no_fight" in Kantele.World.room_flags(room_id)
  end

  defp no_fight_room?(_), do: false

  # LPC `me->query("doing") == "scheme"` 豁免：EX 计划态在会话
  # conn.private[:scheme]（SchemeStepEvent 约定），不落盘。
  defp scheme_active?(conn), do: Map.get(conn.private || %{}, :scheme) != nil
end
