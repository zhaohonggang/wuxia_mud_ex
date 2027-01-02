defmodule Kantele.World.RoomActions.City.Underlt do
  @moduledoc """
  擂台下层（观众席）房动作：`pass`（P5-4n，移植自 `d/city/underlt.c`）。

  对应 LPC `do_pass()`：台下玩家将某人传上擂台。前置条件：
  - 目标玩家必须在本房间（`present(arg, this_object())`）
  - 目标不能是自己
  - 目标不能是巫师
  - 目标必须是活人（`living`）
  - 目标必须是真实玩家（`userp`）
  - 目标必须清醒（`living`）
  - 擂台房间必须存在且未被拒绝（`ob->refuse(me)` 为假）

  擂台开放/关闭状态由 `Kantele.World.Arena` 管理；`refuse` 门控由
  `Leitai.refuse/2` 实现，`Underlt.do_pass` 负责执行传递。

  ## 与 LPC 的差异

  - LPC 用 `find_object(dest)` / `present(arg, this_object())` 全服查对象；
    本移植用房间角色列表 + `characters:<id>` 频道定位。
  - LPC `ob->refuse(me)` 调用目标房间的 refuse()；本移植用
    `Leitai.refuse(room_id, wizard?)`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.City.Leitai

  @impl true
  def run(conn, %{verb: "pass", trailing: arg, room_id: room_id}) do
    case Map.get(conn, :character) do
      %{id: id, name: name} when is_binary(id) and is_binary(room_id) ->
        player = %{id: id, name: name}
        do_pass(conn, room_id, player, String.trim(arg))

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  # ---- do_pass ----

  defp do_pass(conn, room_id, player, arg) do
    if arg == "" do
      {:handled, Helpers.render_to_player(conn, "你要把谁传上擂台？\n")}
    else
      # 查找目标：本房间内是否有名为 arg 的角色
      case find_target(room_id, arg) do
        {:ok, target} ->
          pass_check(conn, room_id, player, target)

        :error ->
          {:handled, Helpers.render_to_player(conn, "这里没有这个人。\n")}
      end
    end
  end

  defp pass_check(conn, room_id, player, target) do
    cond do
      target.id == player.id ->
        {:handled, Helpers.render_to_player(conn, "你不能传你自己上去。\n")}

      wizard?(target) ->
        {:handled, Helpers.render_to_player(conn, "巫师不需要被传上擂台。\n")}

      not living?(target) ->
        {:handled, Helpers.render_to_player(conn, "那不是活人。\n")}

      not player?(target) ->
        {:handled, Helpers.render_to_player(conn, "只能传玩家上擂台。\n")}

      not conscious?(target) ->
        {:handled, Helpers.render_to_player(conn, "那人现在昏迷不醒，传不上去。\n")}

      true ->
        # 检查擂台是否拒绝入场
        case Leitai.refuse(room_id, wizard?(player)) do
          {:block, msg} ->
            {:handled, Helpers.render_to_player(conn, msg)}

          {:allow, _} ->
            perform_pass(conn, room_id, player, target)
        end
    end
  end

  defp perform_pass(conn, room_id, player, target) do
    # 传送目标到擂台（city:leitai）
    target_conn =
      conn
      |> Helpers.render_to_player("你将#{target.name}传上擂台。\n")

    # 向目标玩家发送传送事件
    send_to_character(target.id, %Kalevala.Event{
      from_pid: self(),
      topic: "leitai/pass",
      data: %{from: room_id, to: "city:leitai", by: player.name}
    })

    # 广播房间消息
    Helpers.broadcast_vision(conn, room_id, "#{player.name}一声大喝：#{target.name}，上擂台！\n")

    {:handled, target_conn}
  end

  # ---- 辅助 ----

  defp wizard?(%{attributes: attrs} = character) do
    truthy?(Map.get(attrs || %{}, :wizard))
  end

  defp wizard?(_), do: false

  defp living?(%{meta: %{env: env}}) do
    truthy?(Map.get(env || %{}, :living, true))
  end

  defp living?(_), do: true

  defp player?(%{meta: %{env: env}}) do
    truthy?(Map.get(env || %{}, :player, true))
  end

  defp player?(_), do: true

  defp conscious?(%{meta: %{env: env}}) do
    not truthy?(Map.get(env || %{}, :unconscious, false))
  end

  defp conscious?(_), do: true

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(_), do: true

  # 在本房间角色中按名字/别名查找目标。
  defp find_target(room_id, name) when is_binary(room_id) and is_binary(name) do
    case Room.npc_characters_by_id(room_id) do
      [] ->
        :error

      chars ->
        case Enum.find_value(chars, fn c ->
               if c.name == name or String.contains?(to_string(c.id), name), do: c, else: nil
             end) do
          nil -> :error
          c -> {:ok, c}
        end
    end
  end

  defp find_target(_room_id, _name), do: :error

  # 向角色进程投递事件。
  defp send_to_character(player_id, message) when is_binary(player_id) do
    for {_channel, pid, _opts} <- Kantele.Communication.subscribers("characters:#{player_id}") do
      if is_pid(pid), do: send(pid, message)
    end

    :ok
  end

  defp send_to_character(_player_id, _message), do: :ok
end
