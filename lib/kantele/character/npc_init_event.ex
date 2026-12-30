defmodule Kantele.Character.NpcInitEvent do
  @moduledoc """
  NPC `init()` 触发的玩家侧回执。

  - `npc/init/weiwang`：庄允城 `init()`（Task #1245，LPC `d/beijing/npc/zhuangyu.c:45-62`）
    NPC 进程算出最终威望后发事件，玩家进程自己写 `meta.stats.weiwang` 并显示
    `command("tell <id> ...")` 的私有文案。
  - `npc/init/effects`：`#17 register` NPC `init()` 里需要玩家进程自己执行的
    副作用（`tell_object` 私有文案、塞天书、清 `born`、强制踢出房间）。
    NPC 进程不能直接改玩家背包/环境，故由 `Kantele.World.NpcInit` 发事件。
  """

  use Kalevala.Character.Event

  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Teleport
  alias Kantele.World.RegisterPrison
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

  @doc "LPC `this_player()->set(\"weiwang\", i)` + `command(\"tell ...\")`。"
  def weiwang(conn, %{data: %{weiwang: value}}) when is_integer(value) do
    character = conn.character
    meta = character.meta
    stats = put_weiwang(meta.stats, value)
    updated = %{character | meta: %{meta | stats: stats}}

    conn
    |> put_character(updated)
    |> render(CommandView, "text", %{text: "你现在的江湖威望是 #{value}\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  def weiwang(conn, _event), do: conn

  @doc "逐条执行 NPC `init()` 发来的玩家侧副作用。"
  def effects(conn, %{data: %{effects: effects}}) when is_list(effects) do
    Enum.reduce(effects, conn, fn effect, acc -> apply_effect(acc, effect) end)
  end

  def effects(conn, _event), do: conn

  defp apply_effect(conn, {:text, text}) when is_binary(text) do
    render(conn, CommandView, "text", %{text: text})
  end

  defp apply_effect(conn, {:vision, template}) when is_binary(template) do
    RoomHelpers.broadcast_vision(conn, current(conn).room_id, template)
  end

  defp apply_effect(conn, {:vision, template, opts}) when is_binary(template) and is_list(opts) do
    RoomHelpers.broadcast_vision(conn, current(conn).room_id, template, opts)
  end

  defp apply_effect(conn, {:give_item, item_id}) when is_binary(item_id) do
    RoomHelpers.give_item(conn, item_id)
  end

  defp apply_effect(conn, {:heal_full}) do
    character = current(conn)
    meta = character.meta || %{}
    vitals = meta.vitals || %{}
    vitals = %{vitals | qi: vitals.max_qi || 0, jing: vitals.max_jing || 0}
    put_character(conn, %{character | meta: %{meta | vitals: vitals}})
  end

  defp apply_effect(conn, {:add_temp, key, delta}) do
    character = current(conn)
    meta = character.meta || %{}
    temp = Map.get(meta, :temp, %{}) || %{}
    value = (Map.get(temp, key) || Map.get(temp, to_string(key)) || 0) + delta
    put_character(conn, %{character | meta: PlayerMeta.put_temp(meta, to_string(key), value)})
  end

  defp apply_effect(conn, {:set_env, key, value}) do
    character = current(conn)
    meta = character.meta || %{}
    env = Map.put(meta.env || %{}, key, value)
    put_character(conn, %{character | meta: %{meta | env: env}})
  end

  defp apply_effect(conn, {:delete_env, key}) do
    character = current(conn)
    meta = character.meta || %{}
    env = meta.env || %{}
    env = Map.delete(env, key) |> Map.delete(to_string(key))
    put_character(conn, %{character | meta: %{meta | env: env}})
  end

  defp apply_effect(conn, {:force_move, room_id}) when is_binary(room_id) do
    Teleport.teleport(conn, room_id)
  end

  # LPC `ob->unconcious()`（如 d/shaolin/npc/da-shou.c::beat_faint）。
  defp apply_effect(conn, :unconcious) do
    Kantele.World.RoomActions.Break.unconcious(conn)
  end

  defp apply_effect(conn, :save) do
    _ = Records.save(current(conn))
    conn
  end

  # LPC `d/register/prison.c::free_ob(me)` + `user.c::leave_prison`：
  # 三段文案 + 鬼魂/活人落点分流 + startroom 落盘 + 到达视讯。
  defp apply_effect(conn, {:free_prison, name}) do
    character = current(conn)
    old_room = character.room_id
    startroom = RegisterPrison.free_startroom(ghost?(character))
    {first, others, self_text} = RegisterPrison.free_ob(name)

    conn
    |> RoomHelpers.broadcast_vision(old_room, first)
    |> RoomHelpers.broadcast_vision(old_room, others, exclude_actor: true)
    |> render(CommandView, "text", %{text: self_text})
    |> apply_effect({:set_env, :startroom, startroom})
    |> apply_effect({:force_move, startroom})
    |> apply_effect({:vision, RegisterPrison.arrival_text(name), exclude_actor: true})
    |> apply_effect(:save)
  end

  defp apply_effect(conn, _unknown), do: conn

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  defp ghost?(%{meta: %{damage: dmg}}) when is_map(dmg) do
    Map.get(dmg, :ghost) == true or Map.get(dmg, "ghost") == true
  end

  defp ghost?(%{meta: %{env: env}}) when is_map(env) do
    Map.get(env, :ghost) == true or Map.get(env, "ghost") == true
  end

  defp ghost?(_), do: false

  defp put_weiwang(%Stats{} = stats, value), do: %{stats | weiwang: value}

  defp put_weiwang(stats, value) when is_map(stats) do
    Map.put(stats, :weiwang, value)
  end

  defp put_weiwang(_stats, value), do: %{struct(Stats, []) | weiwang: value}
end
