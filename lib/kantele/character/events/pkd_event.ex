defmodule Kantele.Character.PkdEvent do
  @moduledoc """
  屠人场 daemon → 角色进程落地事件。

  LPC `PK_D` 能直接拿到玩家对象并改写 dbase / 调 override；EX 的 daemon
  只能发事件，由角色进程执行瞬移、状态备份/恢复、淘汰与奖励。对应 LPC
  `adm/daemons/pkd.c` 的 `init_player/1`、`restore_status/1`、`kickout_players/0`、
  `check_out/1`、`check_quit/1`、`give_bouns/1`。

  路由必须注册在 `Kantele.Character.Events` 的首个 `scope(Kantele.Character)`
  （N6 路由坑）。
  """

  import Kalevala.Character.Conn, only: [get_session: 2, put_character: 2, render: 4]

  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Teleport
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @backup_killer "pkd/backup/killer"
  @backup_want "pkd/backup/want"
  @backup_conditions "pkd/backup/conditions"
  @backup_applyer "pkd/backup/cond_applyer"
  @in_competition "pkd/in_competition"
  @restore_temp_keys [
    @backup_killer,
    @backup_want,
    @backup_conditions,
    @backup_applyer,
    @in_competition,
    "block_msg/all"
  ]

  @doc "topic: pkd/enter —— LPC `init_player(me)`（自由进场/正式开赛共用）。"
  def enter(conn, %{data: data}) when is_map(data) do
    room_id = Map.get(data, :room_id, "pk:turen1")
    room_name = Map.get(data, :room_name) || room_id
    char = current(conn)
    meta = char.meta || %PlayerMeta{}
    attack = PlayerMeta.attack_state(meta)
    conditions = get_session(conn, "conditions")
    applyer = get_session(conn, "cond_applyer")

    meta =
      meta
      |> PlayerMeta.put_temp(@backup_killer, Map.get(attack, :killer) || [])
      |> PlayerMeta.put_temp(@backup_want, Map.get(attack, :want_kills) || [])
      |> PlayerMeta.put_temp(@backup_conditions, conditions)
      |> PlayerMeta.put_temp(@backup_applyer, applyer)
      |> PlayerMeta.put_temp(@in_competition, true)

    meta =
      if Map.get(data, :mark_pk?, false) do
        marks = Map.get(meta, :marks) || %{}
        %{meta | marks: Map.put(marks, "state/pk", Map.get(marks, "state/pk", 0) + 1)}
      else
        meta
      end

    conn =
      conn
      |> render(CommandView, "text", %{text: "你眼前忽然一花……\n"})
      |> put_character(%{char | meta: meta})
      |> ConditionEvent.clear_all()
      |> Teleport.teleport(room_id)

    render(conn, CommandView, "text", %{
      text: "你定神一看，这才发现自己已经到了#{room_name}。\n"
    })
  end

  def enter(conn, _event), do: conn

  @doc "topic: pkd/teleport —— 报名成功后移入准备室。"
  def teleport(conn, %{data: %{room_id: room_id}}) when is_binary(room_id) do
    Teleport.teleport(conn, room_id)
  end

  def teleport(conn, _event), do: conn

  @doc "topic: pkd/notice —— `tell_object` 等价（daemon 直接对玩家说话）。"
  def notice(conn, %{data: %{text: text}}) when is_binary(text) do
    render(conn, CommandView, "text", %{text: text})
  end

  def notice(conn, _event), do: conn

  @doc "topic: pkd/kickout —— LPC 清场：恢复状态并踢回入口。"
  def kickout(conn, %{data: data}) when is_map(data) do
    name = Map.get(data, :name) || current(conn).name
    room_id = Map.get(data, :room_id, "pk:entry")

    conn =
      conn
      |> render(CommandView, "text", %{
        text: "\n乌老大走了过来，嚷嚷道：“清场了！清场了，都快走吧！”\n"
      })
      |> put_competition_vitals()
      |> restore_status()
      |> Teleport.teleport(room_id)
      |> broadcast_entry("只见#{name}悻悻的走了出来。\n")

    revive_if_needed(conn)
  end

  def kickout(conn, _event), do: conn

  @doc "topic: pkd/restore —— 离开 PK 房间（非淘汰）时仅恢复状态，不移动。"
  def restore(conn, %{data: _data}) do
    restore_status(conn)
  end

  def restore(conn, _event), do: conn

  @doc "topic: pkd/check_out —— LPC `check_out(me)`（淘汰）。"
  def check_out(conn, %{data: data}) when is_map(data) do
    name = Map.get(data, :name) || current(conn).name
    room_id = Map.get(data, :room_id, "pk:entry")

    conn =
      conn
      |> render(CommandView, "text", %{text: "\n你觉得眼前一阵模糊……这下完了！\n"})
      |> restore_status()
      |> put_competition_vitals()
      |> Teleport.teleport(room_id)
      |> broadcast_entry("一个黑影倏的窜了出来，随即就是“啪”的一声，就见#{name}摔倒了地上，一副半死不活的样子。\n")

    conn =
      render(conn, CommandView, "text", %{
        text: "半昏半迷中，你觉得被人拎了起来，又重重的摔倒了地上。\n"
      })

    revive_if_needed(conn)
  end

  def check_out(conn, _event), do: conn

  @doc "topic: pkd/check_quit —— LPC `check_quit(me)`（临阵脱逃）。"
  def check_quit(conn, %{data: data}) when is_map(data) do
    name = Map.get(data, :name) || current(conn).name
    room_id = Map.get(data, :room_id, "pk:entry")

    conn =
      conn
      |> render(CommandView, "text", %{text: "你逃出了屠人场。\n"})
      |> restore_status()
      |> Teleport.teleport(room_id)
      |> broadcast_entry("只见#{name}慌里慌张的跑了出来。\n")

    revive_if_needed(conn)
  end

  def check_quit(conn, _event), do: conn

  @doc "topic: pkd/reward —— LPC `give_bouns(me)`（冠军/夫妻奖励）。"
  def reward(conn, %{data: data}) when is_map(data) do
    room_id = Map.get(data, :room_id, "pk:entry")

    conn =
      conn
      |> restore_status()
      |> render(CommandView, "text", %{text: "这次真是爽呆了……\n"})
      |> Teleport.teleport(room_id)

    char = current(conn)
    name = char.name
    meta = char.meta || %PlayerMeta{}
    stats = meta.stats || %Stats{}
    exp = div(stats.combat_exp || 0, 500) + 3_000
    room = Stats.potential_limit(stats, char) - (stats.potential || 0)

    pot =
      if room > 0 do
        (:rand.uniform(room) - 1) * 10 + 1_000
      else
        0
      end

    stats =
      stats
      |> Stats.add_potential(pot)
      |> Map.update(:combat_exp, exp, &(&1 + exp))

    marks = Map.get(meta, :marks) || %{}

    meta = %{
      meta
      | stats: stats,
        marks: Map.put(marks, "state/pk_win", Map.get(marks, "state/pk_win", 0) + 1)
    }

    reward_text =
      "通过这次大赛，你获得了 #{exp} 点经验" <>
        if pot > 0, do: "和 #{pot} 点潜能。\n", else: "。\n"

    conn =
      conn
      |> put_character(%{char | meta: meta})
      |> broadcast_entry("#{name}慢慢的走了过来，一脸奸笑。\n")
      |> render(CommandView, "text", %{text: reward_text})

    Records.save(current(conn))
    conn
  end

  def reward(conn, _event), do: conn

  # ---- LPC restore_status(me) ----

  defp restore_status(conn) do
    char = current(conn)
    meta = char.meta || %PlayerMeta{}

    backup_killer = PlayerMeta.get_temp(meta, @backup_killer) || []
    backup_want = PlayerMeta.get_temp(meta, @backup_want) || []
    conditions = PlayerMeta.get_temp(meta, @backup_conditions)
    applyer = PlayerMeta.get_temp(meta, @backup_applyer)

    # LPC restore_status: remove_all_enemy(1) + remove_all_killer() 后恢复备份。
    # 直接走 PlayerMeta（FeatureAttack 是历史死代码，参数形态是 meta 而非 character）。
    attack = PlayerMeta.attack_state(meta)

    meta =
      meta
      |> PlayerMeta.put_attack(%{
        attack
        | enemy: [],
          killer: backup_killer,
          want_kills: backup_want
      })

    meta =
      Enum.reduce(@restore_temp_keys, meta, fn key, acc -> PlayerMeta.delete_temp(acc, key) end)

    conn
    |> put_character(%{char | meta: meta})
    |> ConditionEvent.clear_all()
    |> ConditionEvent.restore_all(conditions, applyer)
  end

  defp put_competition_vitals(conn) do
    char = current(conn)
    vitals = char.meta.vitals || Vitals.new()

    vitals = %Vitals{
      vitals
      | qi: min(1, Map.get(vitals, :max_qi) || 1),
        jing: min(1, Map.get(vitals, :max_jing) || 1)
    }

    put_character(conn, %{char | meta: %{char.meta | vitals: vitals}})
  end

  defp broadcast_entry(conn, text) do
    Helpers.broadcast_vision(conn, "pk:entry", text, exclude_actor: true)
  end

  defp revive_if_needed(conn) do
    char = current(conn)
    meta = char.meta || %PlayerMeta{}

    if down_and_out?(meta) do
      put_character(conn, %{char | meta: revived_meta(meta)})
    else
      conn
    end
  end

  defp down_and_out?(meta) do
    damage = Map.get(meta, :damage) || %{}
    combat = Map.get(meta, :combat) || %Combat{}

    Map.get(damage, :ghost, false) or Map.get(meta, :ghost, false) or
      Map.get(combat, :dead, false)
  end

  defp revived_meta(meta) do
    damage = Map.get(meta, :damage) || %{}
    env = Map.get(meta, :env) || %{}
    vitals = meta.vitals || Vitals.new()

    vitals = %Vitals{
      vitals
      | qi: Map.get(vitals, :max_qi) || 150,
        jing: Map.get(vitals, :max_jing) || 120,
        neili: Map.get(vitals, :max_neili) || 200
    }

    %{
      meta
      | damage: %{damage | ghost: false},
        vitals: vitals,
        combat: Combat.new(),
        env: Map.put(env, "ghost", false)
    }
  end

  defp current(%{private: %{update_character: char}}) when not is_nil(char), do: char
  defp current(%{character: char}), do: char
end
