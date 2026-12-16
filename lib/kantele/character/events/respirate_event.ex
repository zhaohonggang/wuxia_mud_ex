defmodule Kantele.Character.RespirateEvent do
  @moduledoc """
  吐纳心跳（对应 LPC respirate.c `respirating/1` + `halt_respirate/1` 的 busy 循环）

  LPC 模型：`start_busy(respirating_cb, halt_respirate_cb)` 每拍回调本文件
  `respirating/1`；`halt` 指令或战斗打断时调 `halt_respirate/1`。
  EX 无 callback busy 引擎，用角色进程自投递 tick + 会话态
  `conn.session["respirate"]` 等价表达（与 ClosedStepEvent / SuicideStepEvent
  同模式）。每拍语义照抄 LPC：

      jingli_gain = query_skill("force") / 10
      jingli_gain = 1 + jingli_gain / 2 + random(jingli_gain)
      （钳到剩余 cost 与当前 jing；jing 不足时 gain=jing 且 cost 清零）
      jing -= gain; jingli += gain
      cost > 0 → 继续；否则收尾（瓶颈判定见下）

  收尾（LPC respirating/1 尾段）：
  - 清 pending/short_desc，房间广播「$N吐纳完毕，睁开双眼，站了起来。\n」；
  - `jingli < 2×max_jingli` → 普通结束（仅私发完成文案... 见 finish 说明）；
  - 否则 `max_jingli > query_current_jingli_limit()` → 瓶颈文案，
    jingli 压回 max_jingli；
  - 否则 `max_jingli += 1`、`jingli = max_jingli`（新值）、「你的精力增加了！！\n」。

  中断（LPC halt_respirate/1）：私发「你将真气分压回丹田，站了起来。\n」，
  房间广播「名字深吸一口气，站了起来。\n」（排除行动者），
  `jingli > 2×max_jingli` 时钳回 2×max，清 short_desc/pending。
  本模块 `halt/2` 供 HaltCommand 前置拦截复用；tick 内战斗/死亡中断同走此路。

  ## 与 LPC 的已知模型差异（如实标注，不假装等价）

  - `query_skill("force")`（feature/skill.c）：`apply/force + 基本/2 + 映射特技`，
    恰为 EX `Stats.effective/3` 的口径（含 applies 加成），故增益公式已对齐，
    无需额外修正。
  - 瓶颈天花板：`JingliLimit.current/2`（magic_points/30 + int×30 [+ animaout
    40%]）；其中 `improve/jingli` % 与 SKILL_D `query_jingli_improve` 在 EX 无对应
    字段/钩子，按 0 处理（见 JingliLimit 文档）。旧实现 con×10 估算已删除。
  - LPC `add("max_jingli", 1)` 只抬上限不动 base（jingli 无 base_* 字段，EX
    Vitals 同样无 base_jingli），故收尾新上限分支不写 base（与 exercise 的
    base_neili 同步不同——后者 LPC 同样只加 max_neili，EX 历史实现多写 base，
    不在此次范围内，互不影响）。
  - 收尾文案：LPC `write()` 只发给行动者（完成/瓶颈/增加三选一），房间内他人只见
    vision 广播；EX finish 同样私发 text + 广播 vision（普通结束时他人亦可见
    「吐纳完毕」vision，与 LPC 一致——message_vision 在瓶颈判定之前发出）。
  """

  use Kalevala.Character.Event

  # 不整表 import Conn：其 halt/1 会与本地 halt/2（LPC halt_respirate）冲突；
  # 本模块需要的 Conn 函数逐个 import（与 ExerciseEvent 的 interrupt 命名避冲突同理）。
  import Kalevala.Character.Conn,
    only: [get_session: 2, put_session: 3, put_character: 2, render: 3, render: 4, prompt: 4]

  alias Kalevala.Event
  alias Kantele.Character.CharacterView
  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.JingliLimit
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  @tick_interval 1000

  @doc "是否处于吐纳中（`halt` 拦截与重入守卫用；权威状态在 session）"
  def active?(conn), do: get_session(conn, "respirate") != nil

  @doc """
  吐纳中断（对应 LPC `halt_respirate/1`）：清会话态与 temp 镜像、清 short_desc，
  jingli 钳回 2×max，私发 + 房间广播（排除行动者）。供 HaltCommand 与
  tick 内战斗/死亡中断复用。不落盘（LPC halt 不写存档；上限成长只在正常
  收尾的增加分支落盘）。
  """
  def halt(conn) do
    character = conn.character
    vitals = character.meta.vitals

    vitals =
      if vitals.jingli > vitals.max_jingli * 2 do
        %{vitals | jingli: vitals.max_jingli * 2}
      else
        vitals
      end

    # 注意：Kalevala.Character 不实现 Access，put_in([:meta, ...]) 会炸，
    # 用结构体逐层更新（与 RespirateCommand 同款约定）。
    character =
      %{character | meta: Map.put(character.meta, :vitals, vitals)}
      |> clear_respirate_state()

    room_id = character.room_id

    conn
    |> put_session("respirate", nil)
    |> put_character(character)
    |> render(CommandView, "text", %{text: "你将真气分压回丹田，站了起来。\n"})
    |> broadcast_halt_room(room_id, character.name)
    |> prompt(CommandView, "prompt", %{})
  end

  # LPC tell_room(env, name + "深吸一口气，站了起来。\n", me)：排除行动者。
  # 行动者名字走字面量（非模板替换）——名字本身可能含 "$N" 子串，不走模板。
  defp broadcast_halt_room(conn, room_id, _name)
       when not is_binary(room_id) or room_id == "",
       do: conn

  defp broadcast_halt_room(conn, room_id, name) do
    # 先把名字里的 "{npc}" / "$N" 中和，避免被 VisionView 当作占位符替换。
    safe_name =
      name
      |> to_string()
      |> String.replace("{npc}", "｛npc｝")
      |> String.replace("$N", "＄N")

    Helpers.broadcast_vision(
      conn,
      room_id,
      safe_name <> "深吸一口气，站了起来。\n",
      exclude_actor: true
    )
  end

  def tick(conn, _event) do
    character = conn.character

    case get_session(conn, "respirate") do
      %{remaining: remaining} when is_integer(remaining) ->
        combat = character.meta.combat

        if Combat.fighting?(combat) or combat.dead do
          halt(conn)
        else
          step(conn, character, remaining)
        end

      _ ->
        conn
    end
  end

  # ---- 单跳转化 ----

  defp step(conn, character, remaining) do
    vitals = character.meta.vitals

    gain = jingli_gain(character)
    gain = if gain > remaining, do: remaining, else: gain

    # 精不够本跳转化时：只转剩余的精，并立即结束（对应 LPC cost 清零）
    {gain, remaining} =
      if gain > vitals.jing do
        {vitals.jing, 0}
      else
        {gain, remaining - gain}
      end

    # LPC respirate.c:72 每跳都 set_temp("respirate_cost", ...)；EX 镜像同写，
    # 保持与权威 session 状态一致（供 pending 查询约定读取）。
    vitals = %{vitals | jing: vitals.jing - gain, jingli: vitals.jingli + gain}
    character = put_vitals(character, vitals)

    character = %{
      character
      | meta: PlayerMeta.put_temp(character.meta, "respirate_cost", remaining)
    }

    if remaining > 0 and vitals.jing > 0 do
      conn
      |> put_session("respirate", %{remaining: remaining})
      |> put_character(character)
      |> schedule_next()
    else
      conn
      |> put_session("respirate", nil)
      |> put_character(character)
      |> finish(character)
    end
  end

  defp finish(conn, character) do
    vitals = character.meta.vitals
    limit = JingliLimit.current(character.meta.stats, character)

    {vitals, text} =
      cond do
        vitals.jingli < vitals.max_jingli * 2 ->
          {vitals, "你吐纳完毕，睁开双眼，站了起来。\n"}

        vitals.max_jingli > limit ->
          {%{vitals | jingli: vitals.max_jingli}, "你的精力修为似乎已经达到了瓶颈。\n"}

        true ->
          new_max = vitals.max_jingli + 1
          {%{vitals | max_jingli: new_max, jingli: new_max}, "你的精力增加了！！\n"}
      end

    # 注意：Kalevala.Character 不实现 Access，put_in([:meta, ...]) 会炸，
    # 用结构体逐层更新（与 RespirateCommand 同款约定）。
    character =
      %{character | meta: Map.put(character.meta, :vitals, vitals)}
      |> clear_respirate_state()

    # 上限成长需落盘（LPC add max_jingli 后存档）；Records.save 永不 raise/exit。
    Records.save(character)

    conn
    |> put_character(character)
    |> broadcast_finish_room(character.room_id)
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
    |> render(CharacterView, "vitals")
  end

  # LPC respirating/1 尾段的 message_vision（在瓶颈判定之前发出，
  # 三种结局房间内他人都看得到；行动者只收到私发的 write 文案）。
  defp broadcast_finish_room(conn, room_id)
       when not is_binary(room_id) or room_id == "",
       do: conn

  defp broadcast_finish_room(conn, room_id) do
    Helpers.broadcast_vision(conn, room_id, "$N吐纳完毕，睁开双眼，站了起来。\n", exclude_actor: true)
  end

  # 清姿态与镜像（对应 LPC finish/halt 的 set_short_desc(0) +
  # set_temp("pending/respirate", 0)；cost 镜像一并清除，LPC finish 把
  # respirate_cost 变量清 0 但不写 temp——此处删键保持会话态干净，
  # pending 恒以 delete 形式表示「不在吐纳」）。
  defp clear_respirate_state(character) do
    meta =
      character.meta
      |> Map.put(:short_desc, nil)
      |> PlayerMeta.delete_temp("pending/respirate")
      |> PlayerMeta.delete_temp("respirate_cost")

    %{character | meta: meta}
  end

  defp put_vitals(character, vitals),
    do: %{character | meta: Map.put(character.meta, :vitals, vitals)}

  # 每跳精力转化量（LPC respirate.c respirating/1）
  # jingli_gain = 1 + (query_skill("force")/10)/2 + random(query_skill("force")/10)
  # query_skill("force") = apply/force + 基本/2 + 映射特技 = Stats.effective/3。
  defp jingli_gain(character) do
    stats = character.meta.stats
    unit = div(Stats.effective(stats, "force", Combat.skill_applies(character)), 10)

    max(1, 1 + div(unit, 2) + lpc_random(unit))
  end

  # LPC random(n) 返回 0..n-1；n<=0 时为 0
  defp lpc_random(n) when n > 0, do: :rand.uniform(n) - 1
  defp lpc_random(_), do: 0

  defp schedule_next(conn) do
    Process.send_after(
      self(),
      %Event{from_pid: self(), topic: "respirate/tick", data: %{}},
      @tick_interval
    )

    conn
  end
end
