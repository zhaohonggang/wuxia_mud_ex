defmodule Kantele.Character.DetachCommand do
  @moduledoc """
  脱离师门命令：`detach|tuoli [cancel]|<对象>` / `叛师 …`

  对应 LPC cmds/skill/detach.c（105 行；下列行号以该文件为准）：

  1. `is_busy()` → notify_fail「你现在正忙着呢。\n」（:11-12）；
  2. 无参 → 「指令格式：detach|tuoli [cancel]|<对象>\n」（:14-15）；
  3. `cancel` → 撤销请求：私发「你改变主意不想脱离师门了。\n」+
     tell_object 师父「<me>改变主意不想脱离师门了。\n」+ 清
     `pending/detach`/`pending/want`（:17-27）；
  4. 二次确认：无 `pending/want` → HIR 警告「废除所有特殊武功」+
     HIC「再输入一次这条命令」并置位后返回（:29-36）；
  5. 目标解析：present/is_character 未命中 / ob==me / !living(ob)
     三分支（均清 want；文案 :42/:49/:56）；
  6. 磕头 message_vision（CYN，:60-62，在嫡传判定之前——先磕头再
     被拒）；
  7. 非嫡传 → 同家族/异家族两种 CYN 拒绝（:64-84，均清 want）；
  8. 嫡传 → `pending/detach=1` + tell_object 师父「<me>想脱离师门。\n」
     + `ob->attempt_detach(me)`（:86-89）。

  ## 与 LPC 的两处有意差异（原文 bug 不复刻，标注在案）

  - **cancel 拼写 bug 不复刻**：LPC :19 读 `query_temp("pending/deatch")`
    （拼写错误），而设置处（:86）是 `pending/detach`——原版 cancel
    在已请求脱离后**永远**走「你现在并没有脱离你的师父的想法。」的
    死分支。EX 用正确键判「是否有在途请求」，行为为修复版语义。
  - **temp 值类型**：LPC `pending/detach` 置 1（令牌）；EX 置师父 pid
    （cancel 时需通知对象；幂等门只判 truthiness/类型）。
    `pending/want` 同为 1。

  ## EX 分工

  - 命令层（本模块）：守卫/确认/cancel/目标解析前半段（按名在同房
    角色快照找候选 → 置 temp → 发 `family/detach`）；
  - `Kantele.World.Room.DetachRequestEvent`：按名定位目标 NPC 进程并
    转发（含 `is_character` 的 meta 形态判定与 living 快判定——
    快照可能滞后，死亡以玩家侧 verdict 判定为准）；
  - `Kantele.Character.DetachEvent`（下方）：`family/detach-outcome`
    回执渲染（未命中/异族/无门派等）；`family/detach-result` 嫡传路径
    的 `attempt_detach` 落地（场景广播 + 精确惩罚/豁免 + 副作用）。
  - 师父侧场景（sigh/say/一指）在 `Kantele.Npc.Master` 纯模板输出
    （`detach_scene/2`），由玩家侧事件以携带的 master_name 以 `{npc}`
    形式广播（说话者非当前 conn 角色，故用 `{npc}`+name 预替换式，
    与 Helpers.broadcast_vision 既有 SPEAKER 模式一致）。

  ## 测试注入

  `conn.private[:detach_no_room]` 为真时改读
  `conn.private[:detach_room]` 夹具房间快照（`%{private: %{characters: [...]}}`
  形状），不经真实房间进程（与 §63 `:close_no_door_state` 私键惯例同源）。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn,
    only: [assign: 3, event: 3, get_session: 2, put_character: 2, render: 3, render: 4, prompt: 4]

  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.Family
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room

  # LPC ansi.h 的 HIR/HIC/NOR（与 Closed 的本地色标同源）
  @hir "\e[1;31m"
  @hic "\e[1;36m"
  @nor "\e[0m"

  def run(conn, %{"name" => name}) do
    name = name |> to_string() |> String.trim()

    cond do
      Combat.busy?(conn.character.meta.combat) ->
        reject(conn, "你现在正忙着呢。\n")

      name == "" ->
        reject(conn, "指令格式：detach|tuoli [cancel]|<对象>\n")

      name == "cancel" ->
        cancel(conn)

      true ->
        request(conn, name)
    end
  end

  def run(conn, %{}), do: reject(conn, "指令格式：detach|tuoli [cancel]|<对象>\n")

  # 无参路径：LPC busy 检查（:11）在无参格式检查（:14）之前，裸跑时
  # 仍须先过 busy 守卫（router 裸路径不经过 run/2 的 cond）
  def run_bare(conn, _params) do
    if Combat.busy?(conn.character.meta.combat) do
      reject(conn, "你现在正忙着呢。\n")
    else
      reject(conn, "指令格式：detach|tuoli [cancel]|<对象>\n")
    end
  end

  # ---- cancel（LPC :17-27；EX 用正确键 pending/detach，见 moduledoc）----

  defp cancel(conn) do
    meta = conn.character.meta

    case PlayerMeta.get_temp(meta, "pending/detach") do
      master_pid when is_pid(master_pid) ->
        send(master_pid, %Kalevala.Event{
          topic: "family/detach-cancel-notice",
          from_pid: self(),
          data: %{name: conn.character.name}
        })

        conn
        |> clear_pending()
        |> render(CommandView, "text", %{text: "你改变主意不想脱离师门了。\n"})
        |> prompt(CommandView, "prompt", %{})

      _ ->
        reject(conn, "你现在并没有脱离你的师父的想法。\n")
    end
  end

  # ---- 二次确认 + 目标解析（LPC :29-58）----

  defp request(conn, name) do
    meta = conn.character.meta

    if PlayerMeta.get_temp(meta, "pending/want") do
      resolve_target(conn, name)
    else
      meta = PlayerMeta.put_temp(meta, "pending/want", 1)
      character = %{conn.character | meta: meta}

      text =
        @hir <>
          "\n请注意，一但你脱离师门，将会被废除掉所有的特殊武功。\n" <>
          @nor <>
          @hic <> "如果你下了决心，就再输入一次这条命令。\n" <> @nor

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defp resolve_target(conn, name) do
    room = room_of(conn)

    case find_character(room, name) do
      nil ->
        conn
        |> clear_pending()
        |> render(CommandView, "text", %{text: "你想和谁断绝师徒关系？\n"})
        |> prompt(CommandView, "prompt", %{})

      target ->
        cond do
          target.pid == conn.character.pid ->
            conn
            |> clear_pending()
            |> render(CommandView, "text", %{text: "你想和自己断绝师徒关系？\n"})
            |> prompt(CommandView, "prompt", %{})

          not living?(target) ->
            conn
            |> clear_pending()
            |> render(CommandView, "text", %{
              text: "你必须先把" <> target.name <> "弄醒。\n"
            })
            |> prompt(CommandView, "prompt", %{})

          true ->
            forward(conn, name, target)
        end
    end
  end

  # 嫡传路径前置：置 pending/detach（EX 置师父 pid）并发起转发。
  # 磕头广播在收到嫡传回执后发（见 DetachEvent）；LPC 是先磕头，
  # 非嫡传拒绝时磕头已播——EX 以 outcome 同步渲染补齐（见 DetachEvent）。
  defp forward(conn, name, target) do
    meta = PlayerMeta.put_temp(conn.character.meta, "pending/detach", target.pid)
    character = %{conn.character | meta: meta}

    conn
    |> put_character(character)
    |> event("family/detach", %{name: name})
    |> assign(:prompt, false)
  end

  defp room_of(conn) do
    if Map.get(conn.private, :detach_no_room) do
      Map.get(conn.private, :detach_room, %{})
    else
      Room.snapshot(conn.character.room_id)
    end
  end

  defp find_character(room, name) do
    room
    |> characters_of()
    |> Enum.find(&matches?(&1, name))
  end

  defp characters_of(room) do
    from_private = get_in(room, [Access.key(:private), Access.key(:characters)])
    from_top = Map.get(room, :characters)

    cond do
      is_list(from_private) -> from_private
      is_list(from_top) -> from_top
      true -> []
    end
  end

  # present(arg, env) 的名匹配：id 精确/全名精确/首词前缀（与 ItemUse /
  # 房间转发 NameMatch 同口径；LPC present 按 id/name 双通道）。
  defp matches?(character, name) do
    key = name |> to_string() |> String.trim() |> String.downcase()
    id = character |> Map.get(:id) |> to_string() |> String.downcase()
    cname = character |> Map.get(:name) |> to_string() |> String.downcase()

    id == key or cname == key or String.starts_with?(cname, "#{key} ")
  end

  # living(ob)：qi>0 或 jing>0（与 Damage.living? 同口径）；快照无 vitals
  # （假房间/NPC 进程未起）时不拦，由 verdict 路径的死亡分支兜底。
  defp living?(%{meta: %{vitals: %{qi: qi, jing: jing}}})
       when is_integer(qi) and is_integer(jing),
       do: qi > 0 or jing > 0

  defp living?(_character), do: true

  defp clear_pending(conn) do
    meta =
      conn.character.meta
      |> PlayerMeta.delete_temp("pending/detach")
      |> PlayerMeta.delete_temp("pending/want")

    put_character(conn, %{conn.character | meta: meta})
  end

  defp reject(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- 同族判定 helper（供 DetachEvent 复用）：family_name 相等 ----
  @doc "两 family map 的门派名是否相等（nil 安全；双方皆无门派视为不同族）"
  def same_family_name?(family_a, family_b) do
    name_a = Family.name(family_a)
    name_b = Family.name(family_b)
    name_a != nil and name_a == name_b
  end
end

defmodule Kantele.Character.DetachEvent do
  @moduledoc """
  叛师玩家侧落地（对应 LPC detach.c 拒绝分支 + feature/master.c
  `attempt_detach`）：

  - `family/detach-outcome`（房间转发回执）：`%{kind}` 分流——
    `:not_found`「你想和谁断绝师徒关系？」、`:self`「你想和自己断绝
    师徒关系？」、`:dead`「你必须先把X弄醒。」（三者均清 pending 且
    不发磕头——LPC living 检查在磕头之前）、`:no_family`（目标无门派身份：
    磕头广播 + 异族拒绝文案）、`:other_family`/`:same_family`
    磕头广播 + 对应拒绝文案。outcome 均清 pending 两键（LPC 各拒绝
    分支 `delete_temp(pending/want)`；EX 同时清 pending/detach 令牌）。
  - `family/detach-result` `%{ok: false}`（NPC 无 teach 回执的历史
    形态）：与 `:no_family` 同口径渲染（磕头 + 异族拒绝；目标侧
    family_name 按 LPC `query==nil` 与玩家同族比较——玩家有门派时
    必然不同族，玩家无门派时亦不同族，恒走异族分支）。
  - `family/detach-result` `%{ok: true}` 嫡传路径：`Master.attempt_detach`
    判定非嫡传 → 磕头 + 同族/异族拒绝；嫡传 → `attempt_detach` 场景
    （sigh/say/一指废功文案与尾句，见 `Npc.Master.detach_scene/2`）+
    惩罚（精确版，罚时）/豁免 + 副作用（计数累加/env detach 与
    betrayer/清 family/gongxian/quest/title=「普通百姓」+ 眩晕）+
    清 pending + 落盘。
    幂等：无 `pending/detach` 令牌（已处理/未发起）时静默忽略
    （房间多回执或 cancel 后迟到回执不重复结算）。

  转世豁免：`env[:old_family_name]`（framework dbase 键形，与
  `opinion/ultra` 同口径）传 `Master.attempt_detach/3`；该字段的
  写入点（转世时记录旧门派）在转世体系，本模块只消费。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kantele.Character.CommandView
  alias Kantele.Character.ExpellEvent
  alias Kantele.Character.Family
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Feature.Damage
  alias Kantele.Npc.Master
  alias Kantele.World.RoomActions.Helpers

  @cyn "\e[36m"
  @nor "\e[0m"

  @doc """
  房间转发 outcome 回执：kind 分流渲染（磕头广播先于拒绝文案，
  与 LPC message_vision 在拒绝判定之前发的顺序一致）。
  """
  def detach_outcome(conn, %{data: data}) do
    conn = clear_pending(conn)

    case Map.get(data, :kind) do
      :not_found ->
        render_text(conn, "你想和谁断绝师徒关系？\n")

      :self ->
        render_text(conn, "你想和自己断绝师徒关系？\n")

      :dead ->
        # LPC living 检查在磕头 message_vision（:60）之前——死亡不磕头
        render_text(conn, "你必须先把" <> to_string(Map.get(data, :target_name, "")) <> "弄醒。\n")

      :same_family ->
        conn
        |> broadcast_kowtow(Map.get(data, :target_name, ""))
        |> broadcast_reject_same(Map.get(data, :target_name, ""))
        |> render_text("")

      :other_family ->
        conn
        |> broadcast_kowtow(Map.get(data, :target_name, ""))
        |> broadcast_reject_other(Map.get(data, :target_name, ""))
        |> render_text("")

      :no_family ->
        target_family = Map.get(data, :target_family)

        conn
        |> broadcast_kowtow(Map.get(data, :target_name, ""))
        |> broadcast_reject_for(
          conn.character.meta.family,
          target_family,
          Map.get(data, :target_name, "")
        )
        |> render_text("")

      _kind ->
        conn
    end
  end

  @doc """
  叛师回执：`%{ok: false}` 历史形态与 `:no_family` 同口径；
  `%{ok: true}` 嫡传判定与落地。
  """
  def detach_result(conn, %{data: %{ok: false} = data}) do
    target_name = Map.get(data, :master_name, "")

    conn
    |> clear_pending()
    |> broadcast_kowtow(target_name)
    |> broadcast_reject_other(target_name)
    |> render_text("")
  end

  def detach_result(conn, %{data: %{ok: true} = data}) do
    if PlayerMeta.get_temp(conn.character.meta, "pending/detach") do
      apply_detach(conn, data)
    else
      # 幂等门：无在途令牌（已结算/cancel 后迟到回执）静默忽略
      conn
    end
  end

  def detach_result(conn, _event), do: conn

  # ---------------------------------------------------------------------------
  # 嫡传落地（LPC attempt_detach 后半段）
  # ---------------------------------------------------------------------------

  defp apply_detach(conn, data) do
    character = conn.character
    player_family = character.meta.family

    master_family = %{
      name: Map.get(data, :family),
      master_id: Map.get(data, :master_id),
      master_name: Map.get(data, :master_name)
    }

    old_family = old_family_name(character)

    case Master.attempt_detach(master_family, player_family, old_family) do
      {:noop} ->
        reject_not_apprentice(conn, data, master_family)

      {:detach, %{penalty?: penalty?}} ->
        do_detach(conn, data, penalty?)
    end
  end

  defp reject_not_apprentice(conn, data, master_family) do
    target_name = Map.get(data, :master_name, "")

    conn = clear_pending(conn)

    conn
    |> broadcast_kowtow(target_name)
    |> broadcast_reject_for(conn.character.meta.family, master_family, target_name)
    |> render_text("")
  end

  defp do_detach(conn, data, penalty?) do
    character = conn.character
    family_name = Family.name(character.meta.family) || Map.get(data, :family)
    master_name = Map.get(data, :master_name, "")

    stats = if penalty?, do: apply_penalty(character.meta.stats), else: character.meta.stats
    env = record_detach(character.meta.env || %{}, family_name)

    meta =
      character.meta
      |> Map.put(:family, nil)
      |> Map.put(:title, "普通百姓")
      |> Map.put(:stats, stats)
      |> Map.put(:env, env)
      |> PlayerMeta.put_quests(nil)
      |> PlayerMeta.delete_temp("pending/detach")
      |> PlayerMeta.delete_temp("pending/want")
      |> PlayerMeta.delete_temp("quest")

    character = %{character | meta: meta}
    character = if penalty?, do: elem(Damage.unconcious(character), 1), else: character

    Records.save(character)

    conn
    |> put_character(character)
    |> broadcast_kowtow(master_name)
    |> broadcast_scene(master_name, penalty?)
    |> render_text("")
  end

  # env 记录（LPC: add("detach/"+family_name, 1)；detach/times 与
  # betrayer/* 为框架既有键形——probe 实测 detach/times 存在，
  # betrayer 三键由先行实现保留并累加 times、门派标记置 1：
  # betrayer/<门派> 在本框架为「曾叛师该门」标记语义，置 1）。
  defp record_detach(env, family_name) do
    detach = map_or(env, :detach)
    betrayer = map_or(env, :betrayer)

    detach =
      detach
      |> bump(:times)
      |> bump(family_name)

    betrayer =
      betrayer
      |> bump(:times)
      |> Map.put(family_name, 1)

    env
    |> Map.put(:detach, detach)
    |> Map.put(:betrayer, betrayer)
  end

  defp map_or(env, key) do
    case Map.get(env, key) || Map.get(env, Atom.to_string(key)) do
      m when is_map(m) -> m
      _ -> %{}
    end
  end

  # env 落盘形态键为字符串（dbase），代码内亦可能原子键——双键兼容：
  # 先试主键（原子 :times 或字符串门派名），再试其对应异形态；
  # 命中侧原地更新，另一侧若有残留旧值则删除，保证单入口可读（不造双键同存）。
  defp bump(map, key) do
    alt_key = if is_atom(key), do: Atom.to_string(key), else: nil

    {current, existing_key} =
      cond do
        is_integer(Map.get(map, key)) -> {Map.get(map, key), key}
        alt_key != nil and is_integer(Map.get(map, alt_key)) -> {Map.get(map, alt_key), alt_key}
        true -> {0, key}
      end

    map
    |> Map.put(existing_key, current + 1)
    |> maybe_delete_alt(key, existing_key, alt_key)
  end

  defp maybe_delete_alt(map, key, existing_key, alt_key) do
    other_key = if existing_key == key, do: alt_key, else: key

    if other_key != nil and other_key != existing_key do
      Map.delete(map, other_key)
    else
      map
    end
  end

  # LPC skill_expell_penalty 精确版（与 expell 共用实现）+ 清映射/准备；
  # gongxian 置 0（attempt_detach 的 set("gongxian", 0)，罚/不罚恒发）。
  defp apply_penalty(stats) do
    %{
      stats
      | skills: ExpellEvent.penalty_skills(stats.skills || %{}),
        mapped: %{},
        prepared: %{},
        gongxian: 0
    }
  end

  defp old_family_name(character) do
    case Map.get(character.meta, :env) do
      env when is_map(env) -> Map.get(env, :old_family_name) || Map.get(env, "old_family_name")
      _ -> nil
    end
  end

  # ---------------------------------------------------------------------------
  # 广播：磕头 / 拒绝 / 场景（$N=行动者、$n=对象；master 以 {npc}+name
  # 预替换——说话者非当前 conn 角色，VisionView 对旁观者渲染该名）
  # ---------------------------------------------------------------------------

  defp broadcast_kowtow(conn, target_name) do
    Helpers.broadcast_vision(
      conn,
      conn.character.room_id,
      @cyn <>
        "\n{npc}" <>
        @cyn <>
        "向" <>
        target_name <>
        @cyn <>
        "磕了一个头，说道：师父！我…我想脱离师门。\n" <> @nor
    )
  end

  defp broadcast_reject_same(conn, target_name) do
    Helpers.broadcast_vision(
      conn,
      conn.character.room_id,
      @cyn <>
        target_name <>
        @cyn <>
        "大吃一惊，对{npc}" <>
        @cyn <>
        "道：什…什么？你要脱离师门？这事可得找你师父去。\n" <> @nor
    )
  end

  defp broadcast_reject_other(conn, target_name) do
    Helpers.broadcast_vision(
      conn,
      conn.character.room_id,
      @cyn <>
        target_name <>
        @cyn <>
        "看了看跪在地上的{npc}" <>
        @cyn <>
        "，冷笑一声，道：我又不是你师父，找我做甚？\n" <> @nor
    )
  end

  # 无门派/非嫡传统一入口：按 target_family 与玩家 family_name 同否分流
  # （LPC :66 query 相等比较；玩家无门派时两 nil 不相等 → 异族分支）。
  defp broadcast_reject_for(conn, player_family, target_family, target_name) do
    if Kantele.Character.DetachCommand.same_family_name?(player_family, target_family) do
      broadcast_reject_same(conn, target_name)
    else
      broadcast_reject_other(conn, target_name)
    end
  end

  defp broadcast_scene(conn, master_name, penalty?) do
    Enum.reduce(Master.detach_scene(master_name, penalty?), conn, fn line, acc ->
      Helpers.broadcast_vision(acc, acc.character.room_id, line)
    end)
  end

  # ---------------------------------------------------------------------------
  # 内部工具
  # ---------------------------------------------------------------------------

  defp clear_pending(conn) do
    meta =
      conn.character.meta
      |> PlayerMeta.delete_temp("pending/detach")
      |> PlayerMeta.delete_temp("pending/want")

    put_character(conn, %{conn.character | meta: meta})
  end

  defp render_text(conn, ""), do: prompt(conn, CommandView, "prompt", %{})

  defp render_text(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end
end
