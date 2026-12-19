defmodule Kantele.Character.ConditionEvent do
  @moduledoc """
  条件宿主心跳（F1 接线，对应 LPC condition/condition.c heart_beat）

  与 combat 解耦的**独立 `condition/tick`**（1s 自投递，自宿主投递）：
  只要 `conditions` 非空就每跳驱动 `Conditions.update_condition/2` + `Poison.do_effect`，
  非战斗也能跑；`conditions` 清空即停投递（省资源）。

  自毒接线：`daub_command` 一发 `poison/apply`（target "self"）→ 这里落到宿主，
  应用混合毒并开动心跳。

  ## 出站通道（daemon → 玩家）

  daemon 是纯函数、拿不到 conn。需要发声或触发状态变更时，往 `state` 上写：

  - `state.condition_messages` — `[{:tell, text} | {:vision, text} | {:vision_excl, text}]`
    列表，每跳由本模块 flush（`{:tell, _}` 只发本人；`{:vision, _}` 走
    `publish_message/5` 房间广播，`{npc}` 由 VisionView 渲染；`{:vision_excl, _}`
    同上但**排除本人**，对应 LPC `message("vision", msg, env, me)`）。
  - `state.condition_unconcious` — `true` 时调
    `Kantele.World.RoomActions.Break.unconcious/1`（对应 LPC `me->unconcious()`）。

  首个使用者是 `Kantele.Drunk`（醉度三档发作 + 过量昏厥）。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kalevala.Event
  alias Kantele.Character.CharacterView
  alias Kantele.Character.CommandView
  alias Kantele.Character.ConditionRegistry
  alias Kantele.Character.Conditions
  alias Kantele.Character.Stats
  alias Kantele.Poison

  @tick_interval 1000

  @condition_keys ["conditions", "cond_applyer"]

  # ---- self 自毒：daub 到手上 ----

  def apply(conn, event) do
    data = event.data

    if data.target == "self" && is_map(data.poison) do
      # 已有同种毒则混毒（LPC POISON_D->mixed_poison）；毒存 session.conditions
      prev = get_session(conn, "conditions")
      existing = prev && prev["poison"]
      mixed = Poison.mixed_poison(existing, data.poison)

      merged = Conditions.apply_condition(%{conditions: prev}, "poison", mixed)
      conds = merged.conditions

      conn =
        conn
        |> put_session_cond("conditions", conds)
        |> schedule_next()

      conn
      |> render(CommandView, "text", %{text: "你感觉一股腥臭钻入手心，随即整条手臂都一阵发麻！\n"})
      |> prompt(CommandView, "prompt", %{})
    else
      conn
    end
  end

  # ---- 通用落条件：由他人（NPC 私有动作）经事件给宿主上 condition ----
  #
  # NPC 私有动作 handler 跑在**玩家**进程里，无法直接改 NPC 的 session；于是经
  # `send(npc.pid, %Event{topic: "condition/apply", data: %{name: cnd, info: info}})`
  # 把条件落到 NPC 自身（对应 LPC `ob->apply_condition(cnd, info)`）。
  def apply_named(conn, event) do
    name = Map.get(event.data, :name)
    info = Map.get(event.data, :info) || %{}

    if is_binary(name) and name != "" do
      # 「染病」初告（如季节发病事件的 announce）只渲染一次，不进条件 info
      # （避免每跳发作文案重复）。无 announce 时交由 grant 正常落条件。
      {announce, info} = Map.pop(info, "announce")
      conn = grant(conn, name, info)

      if is_binary(announce) and announce != "" do
        render(conn, CommandView, "text", %{text: announce})
      else
        conn
      end
    else
      conn
    end
  end

  @doc """
  给宿主落一个 condition 并开动心跳；供本模块事件与**同进程** handler 直接调用
  （`conn` 必须是被落条件的角色自身的 conn）。
  """
  def grant(conn, name, info) when is_binary(name) and name != "" do
    merged =
      Conditions.apply_condition(%{conditions: get_session(conn, "conditions")}, name, info)

    conn
    |> put_session_cond("conditions", merged.conditions)
    |> schedule_next()
  end

  @doc """
  清除宿主全部条件（对应 LPC `victim->clear_condition()`，死亡结算用）。

  仅清 `conditions` / `cond_applyer` 两键；不动其它 session 数据。清空后不主动
  续投心跳（无条件可跑），由后续 `grant/3` 重新开动。
  """
  def clear_all(conn) do
    conn
    |> put_session_cond("conditions", nil)
    |> put_session_cond("cond_applyer", nil)
  end

  @doc """
  按**条件名**清除宿主条件（对应 LPC `ob->clear_condition("killer")`）。

  `condition/clear` 事件入口：NPC 进程无法直接改玩家的 session，故由目标
  进程自己清 `conditions` 与 `cond_applyer` 两张表。
  """
  def clear_named_event(conn, %{data: %{name: name}}) when is_binary(name) and name != "" do
    clear_named(conn, name)
  end

  def clear_named_event(conn, _event), do: conn

  @doc "同进程清一个具名条件（清完不主动续投心跳，由下次 grant 开动）。"
  def clear_named(conn, name) when is_binary(name) and name != "" do
    conds = get_session(conn, "conditions")
    applyer = get_session(conn, "cond_applyer")

    cleared = Conditions.clear_condition(%{conditions: conds, cond_applyer: applyer}, name)

    conn
    |> put_session_cond("conditions", Map.get(cleared, :conditions))
    |> put_session_cond("cond_applyer", Map.get(cleared, :cond_applyer))
  end

  @doc """
  整表恢复 condition（对应 LPC `apply_condition(ks[i], cnd[ks[i]])` 逐条回填）。

  与 `clear_all/1` 配对使用：PK_D 进场时备份整表并清空，退场/淘汰时原样恢复；
  非空表恢复后重新开动 1s 心跳，避免条件永远不再结算。
  """
  def restore_all(conn, conditions, applyer) do
    conn
    |> put_session_cond("conditions", if(is_map(conditions), do: conditions, else: nil))
    |> put_session_cond("cond_applyer", if(is_map(applyer), do: applyer, else: nil))
    |> maybe_schedule_next()
  end

  # ---- 主循环心跳 ----

  def tick(conn, _event) do
    conds = get_session(conn, "conditions")

    if tickable?(conds) do
      conn
      |> tick_vitals()
      |> maybe_emit_down()
      |> render(CharacterView, "vitals", %{})
    else
      conn
    end
  end

  defp tickable?(conds), do: is_map(conds) and map_size(conds) > 0

  defp tick_vitals(conn) do
    character = conn.character
    vitals = character.meta.vitals
    conds = get_session(conn, "conditions")
    cond_applyer = get_session(conn, "cond_applyer")

    state =
      %{
        conditions: conds,
        cond_applyer: cond_applyer,
        attributes: %{
          jing: vitals.jing,
          qi: vitals.qi,
          jingli: vitals.jingli,
          neili: vitals.neili,
          food: Map.get(vitals, :food, 0),
          water: Map.get(vitals, :water, 0),
          # `drunk` 的 limit = (con + max_neili/50) * 2；回精回气要夹 max
          # （LPC `receive_healing` 语义）。其余 daemon 用不到这些键，属纯增量。
          con: query_con(character),
          max_qi: vitals.max_qi,
          max_jing: vitals.max_jing,
          max_neili: vitals.max_neili,
          # `flower_poison` 的 `receive_wound` 削减上限、`query_skill("force") >= 300`
          # 多减一跳。两个键都是纯增量，旧 daemon 不读即无影响。
          force: query_force(character),
          special_skills: Map.get(character.attributes, "special_skills") || %{}
        },
        # `flower_poison` 的 `query_temp("nopoison")` 临时免疫
        temp: Map.get(character.meta, :temp) || %{}
      }
      |> update_lifecycle()
      |> apply_effects()

    # 条件可能改了上限（`receive_wound`）：max_* 一并回写，否则削减丢失。
    vitals = %{
      vitals
      | jing: state.attributes.jing,
        qi: state.attributes.qi,
        max_jing: Map.get(state.attributes, :max_jing, vitals.max_jing),
        max_qi: Map.get(state.attributes, :max_qi, vitals.max_qi)
    }

    conn
    |> put_character(%{character | meta: %{character.meta | vitals: vitals}})
    |> put_session_cond("conditions", state.conditions)
    |> put_session_cond("cond_applyer", state.cond_applyer)
    |> flush_output(state)
    |> maybe_schedule_next()
  end

  # daemon 拿不到 conn，故「本人提示 / 房间广播 / 昏厥」经 state 上的三个键
  # 交给宿主落地：
  #
  #   state.condition_messages    [{:tell, text} | {:vision, text}]
  #   state.condition_unconcious  true
  #
  # `{npc}` 占位由 VisionView 按接收者渲染（自己→「你」，他人→行动者名），
  # 与 drink/wield 等命令的 vision 广播同一套。
  defp flush_output(conn, state) do
    conn
    |> flush_messages(Map.get(state, :condition_messages) || [])
    |> maybe_unconcious(Map.get(state, :condition_unconcious, false))
  end

  defp flush_messages(conn, []), do: conn

  defp flush_messages(conn, messages) do
    Enum.reduce(messages, conn, fn
      {:tell, text}, conn ->
        render(conn, CommandView, "text", %{text: text})

      {:vision, text}, conn ->
        publish_message(
          conn,
          "rooms:#{conn.character.room_id}",
          text,
          [type: "vision"],
          &publish_error/2
        )

      # LPC `message("vision", msg, env, me)`：广播但排除本人
      {:vision_excl, text}, conn ->
        publish_message(
          conn,
          "rooms:#{conn.character.room_id}",
          text,
          [type: "vision", meta: %{exclude_actor: true}],
          &publish_error/2
        )
    end)
  end

  defp maybe_unconcious(conn, true), do: Kantele.World.RoomActions.Break.unconcious(conn)
  defp maybe_unconcious(conn, _), do: conn

  defp publish_error(conn, _error), do: conn

  defp query_con(%{meta: %{stats: %Stats{} = stats}}), do: Stats.query_con(stats)
  defp query_con(_), do: 0

  # `query_skill("force")`：`flower_poison` 用它判断是否多减一跳。
  # 读**原始**技能等级（LPC `query_skill(..., 1)` 语义，不折半）。
  defp query_force(%{meta: %{stats: %Stats{} = stats}}), do: Stats.skill(stats, "force")
  defp query_force(_), do: 0

  defp update_lifecycle(state) do
    daemon = &ConditionRegistry.daemon/1
    elem(Conditions.update_condition(state, daemon), 0)
  end

  defp apply_effects(state) do
    daemon = &ConditionRegistry.daemon/1

    Enum.reduce(Map.keys(state.conditions || %{}), state, fn cnd, state ->
      case Conditions.affect_by(state, daemon, cnd, nil) do
        {:ok, {:ok, new_state}} when is_map(new_state) -> new_state
        {:ok, new_state} when is_map(new_state) -> new_state
        _ -> state
      end
    end)
  end

  # NPC 气/精被条件拖到 0：发 condition/down，交 ConditionDownEvent 执行专属处决。
  defp maybe_emit_down(%{character: %{meta: %Kantele.Character.NonPlayerMeta{} = meta}} = conn) do
    vitals = meta.vitals

    if down?(vitals) do
      cause = if (vitals.jing || 0) <= 0, do: :jing, else: :qi
      send(self(), %Event{from_pid: self(), topic: "condition/down", data: %{cause: cause}})
    end

    conn
  end

  defp maybe_emit_down(conn), do: conn

  defp down?(vitals), do: (vitals.qi || 0) <= 0 or (vitals.jing || 0) <= 0

  # ---- 心跳调度：conditions 非空才续投，空则停 ----

  defp schedule_next(conn) do
    Process.send_after(
      self(),
      %Event{from_pid: self(), topic: "condition/tick", data: %{}},
      @tick_interval
    )

    conn
  end

  defp maybe_schedule_next(conn) do
    conds = get_session(conn, "conditions")

    if is_map(conds) && map_size(conds) > 0 do
      schedule_next(conn)
    else
      conn
    end
  end

  defp put_session_cond(conn, key, value) when key in @condition_keys do
    put_session(conn, key, value || nil)
  end

  @doc """
  套用毒药到宿主（无渲染，用于 combat 结算）：混毒后写入 session.conditions 并开启心跳。
  """
  def apply_poison(conn, poison) do
    state = get_session(conn, "conditions") || %{}
    existing = state["poison"]
    mixed = Poison.mixed_poison(existing, poison)
    merged = Conditions.apply_condition(%{conditions: state}, "poison", mixed)
    conds = merged.conditions

    conn
    |> put_session_cond("conditions", conds)
    |> schedule_next()
  end

  @doc """
  按**条件名**落毒/落伤（对应 LPC `ob->affect_by(cnd, para)` 的 POISON 分支）。

  与 `apply_poison/2` 的区别：那个固定落 `"poison"` 槽位（供 `daub` / 绝招折算
  使用），这个按 `cnd` 落各自槽位，供 `hit_ob` 的中毒家族
  （`cuixin_zhang` / `sha_poison` / `ice_poison` / `xuanming_poison` …）使用。

  `para` 需含 `"level"`（整数）、`"duration"`（整数）、`"id"`（字符串）——
  对应 LPC `POISON::do_effect` 的三项类型检查，缺任一项即视为无效参数
  （LPC 同：`return 0`，不落条件）。缺 `"remain"` 时按 LPC `mixed_poison`
  折算 `level * duration`；缺 `"name"` 时用 `ConditionRegistry.chinese_name/1`
  补（LPC：`p["name"] = this_object()->chinese_name()`）。

  已有同种条件时走 `Poison.mixed_poison/2` 叠加。
  """
  def apply_poison_condition(conn, cnd, para) when is_binary(cnd) and is_map(para) do
    if valid_poison_para?(para) do
      para =
        para
        |> Map.put_new("name", ConditionRegistry.chinese_name(cnd))
        |> Map.put_new("remain", para["level"] * para["duration"])

      state = get_session(conn, "conditions") || %{}
      mixed = Poison.mixed_poison(Map.get(state, cnd), para)
      merged = Conditions.apply_condition(%{conditions: state}, cnd, mixed)

      conn
      |> put_session_cond("conditions", merged.conditions)
      |> schedule_next()
    else
      conn
    end
  end

  def apply_poison_condition(conn, _cnd, _para), do: conn

  defp valid_poison_para?(para) do
    is_integer(para["level"]) and is_integer(para["duration"]) and is_binary(para["id"])
  end
end
