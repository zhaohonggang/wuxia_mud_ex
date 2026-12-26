defmodule Kantele.Character.CatcherCaptureEvent do
  @moduledoc """
  捕快缉拿落狱事件（Task #4 T5，对应 LPC `zhang.c::catch_ob` 调用
  `ob->get_into_prison(0, "/d/changan/prison", 30)`）。

  NPC 进程只有目标角色快照，不能直接改玩家的 `room_id`、`vitals`、`env` 与
  session conditions；因此由捕快发 `catcher/capture`，在目标自己的 Foreman
  进程里完成 LPC `user.c::get_into_prison` 的落地：

  1. `Kantele.Admin.Prison.capture/4` 记 30 分钟刑期（不经管理员理由白名单）
  2. 清 `combat/need_catch` 与 `killer` 条件（LPC 后两步）
  3. 设 `startroom`，瞬移到 `/d/changan/prison`（EX `changan:prison`）
  4. 摔落文案 + `qi/jing` 归 1、`jingli/neili` 归 0
  5. `Break.unconcious/1`（EX 对应 LPC `me->unconcious()`：昏厥并安排复活）

  同模块的 `run_no_fight/2` 对应 `zhang.c::start_catch` 的 no_fight 分支：
  目标侧收到 `catcher/no_fight` 后渲染两句 `tell_object` 并自移到广场。
  """

  import Kalevala.Character.Conn, only: [put_character: 2, render: 4]

  alias Kantele.Admin.Prison
  alias Kantele.Character.CommandView
  alias Kantele.Character.ConditionEvent
  alias Kantele.Character.Teleport
  alias Kantele.World.RegisterPrison
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @prison_room "changan:prison"
  @plaza_room "city:guangchang"
  @minutes 30

  @doc "topic: catcher/capture -> run/2（在目标角色进程内执行）"
  def run(conn, %{data: data}) when is_map(data) do
    character = current_character(conn)
    name = to_string(character.name || "")
    room_id = Map.get(data, :room_id, @prison_room)
    minutes = normalize_minutes(Map.get(data, :minutes, @minutes))
    by = Map.get(data, :by, "张召重")

    # LPC get_into_prison：已在狱中属越狱抓回（catch_back），否则初次收押（catch_ob）。
    # 必须在 Prison.capture 覆写刑期前判定。
    caught_back? = Prison.in_prison?(name)
    old_room = character.room_id

    # LPC get_into_prison 无 sender 时不发额外 rumor（捕快已在 catch_ob 里发过）。
    _ = Prison.capture(name, by, minutes, room_id)

    {template, others_text} =
      if caught_back?, do: RegisterPrison.catch_back(name), else: RegisterPrison.catch_ob(name)

    broadcast_prison_text(
      old_room,
      String.replace(template, "$N", name),
      others_text,
      character.pid
    )

    character = apply_prison_state(character, room_id)
    conn = put_character(conn, character)
    conn = ConditionEvent.clear_named(conn, "killer")

    conn =
      if is_binary(room_id) do
        Teleport.teleport(conn, room_id)
      else
        conn
      end

    conn =
      Helpers.broadcast_vision(
        conn,
        current_character(conn).room_id,
        "只听「啪」的一声，$N重重的摔倒了地上。\n",
        []
      )

    Break.unconcious(conn)
  end

  def run(conn, _event), do: conn

  @doc "topic: catcher/no_fight -> run_no_fight/2（目标侧渲染 + 自移广场）"
  def run_no_fight(conn, %{data: data}) when is_map(data) do
    npc_name = Map.get(data, :npc_name) || "张召重"
    room_id = Map.get(data, :room_id, @plaza_room)

    conn =
      render(
        conn,
        CommandView,
        "text",
        %{text: "你看到#{npc_name}，不由大吃一惊，慌忙转身逃走。\n"}
      )

    conn =
      if is_binary(room_id) do
        Teleport.teleport(conn, room_id)
      else
        conn
      end

    render(
      conn,
      CommandView,
      "text",
      %{
        text: "...这...这是哪里？好熟悉啊？你心底一横，转过身来，喝道：“不是鱼死，就是网破，来吧！”。\n"
      }
    )
  end

  def run_no_fight(conn, _event), do: conn

  defp current_character(%{private: %{update_character: char}}) when not is_nil(char), do: char
  defp current_character(%{character: char}), do: char

  defp normalize_minutes(minutes) when is_integer(minutes) and minutes > 0, do: minutes
  defp normalize_minutes(_), do: @minutes

  # LPC catch_ob/catch_back 两段 message_vision（第一段含行动者自己，第二段排除）。
  defp broadcast_prison_text(room_id, template, others_text, player_pid)
       when is_binary(room_id) do
    Room.tell_room(%{id: room_id}, template, [player_pid])
    Room.tell_room(%{id: room_id}, others_text, [player_pid])
  end

  defp broadcast_prison_text(_room_id, _template, _others_text, _player_pid), do: :ok

  # LPC: set("startroom", prison); set("jing"/"eff_jing"/"qi"/"eff_qi", 1);
  #      set("jingli"/"neili", 0); delete("combat/need_catch")。
  # EX: max_* 即 LPC eff_*；need_catch 与 startroom 走 meta.env。
  defp apply_prison_state(character, room_id) do
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}

    env =
      env
      |> Map.put("startroom", room_id)
      |> Map.delete("combat/need_catch")
      |> Map.delete(:need_catch)

    vitals = meta.vitals

    vitals =
      if is_map(vitals) do
        %{
          vitals
          | qi: 1,
            max_qi: 1,
            jing: 1,
            max_jing: 1,
            jingli: 0,
            neili: 0
        }
      else
        vitals
      end

    %{character | meta: %{meta | env: env, vitals: vitals}}
  end
end
