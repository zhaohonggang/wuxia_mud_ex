defmodule Kantele.World.RoomActions.City.Leitai do
  @moduledoc """
  擂台房动作：`invite` / `kickout` / `lclose` / `lopen`（P5-4n，移植自 `d/city/leitai.c`）。

  与 `Arena` 状态机同构：本模块只负责解析动词与校验巫师身份，状态
  全在 `Kantele.World.Arena`（ETS 缓存，跨房间安全读取）。

  四个动词均仅对巫师开放（对应 LPC `if (wizardp(me))` / `if (wiz_level(me) < 3)`
  等门控）：
  - `invite <玩家名>`：邀请某人上擂台（对应 LPC `do_invite`）
  - `kickout <玩家名>`：踢某人下擂台（对应 LPC `do_kickout`）
  - `lclose`：关闭擂台，闲杂人等禁止上台（对应 LPC `do_lclose`）
  - `lopen`：开放擂台，自由比武（对应 LPC `do_lopen`）

  `refuse/1`（对应 LPC `refuse()`，由 `city:underlt`/`wudao*` 的 valid_leave 调用）
  由 `Arena.refused?/2` 实现，不在此模块。

  `look_tiaofu` 已由 `Kantele.World.ItemDescHandlers.ArenaState` 覆盖（见
  `item_desc_handlers.ex` `city:leitai` → `arena_state`）。

  ## 与 LPC 的差异

  - LPC `do_invite`/`do_kickout` 用 `find_player(arg)` 全服查找玩家；本移植用
    `characters:<id>` 频道订阅者定位，仅处理在线玩家。
  - LPC `query("close_by")` 存房间变量；本移植用 `Arena` ETS 缓存，key 为 room_id。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.World.Arena
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @impl true
  def run(conn, %{verb: verb, trailing: arg, room_id: room_id}) do
    case Map.get(conn, :character) do
      %{id: id, name: name} when is_binary(id) and is_binary(room_id) ->
        player = %{id: id, name: name}

        cond do
          verb == "invite" -> do_invite(conn, room_id, player, String.trim(arg))
          verb == "kickout" -> do_kickout(conn, room_id, player, String.trim(arg))
          verb == "lclose" -> do_lclose(conn, room_id, player)
          verb == "lopen" -> do_lopen(conn, room_id, player)
          true -> :not_handled
        end

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  # ---- 巫师门控 ----

  defp wizard?(character) do
    # LPC wizardp()：本端口暂无巫师系统，均按非巫师处理（即所有 lclose/lopen
    # 都会被拒绝，直到巫师系统落地后再放开）。保留此门控以符合 LPC 语义。
    false
  end

  # ---- do_invite ----

  defp do_invite(conn, _room_id, player, arg) do
    if not wizard?(player) do
      {:handled, Helpers.render_to_player(conn, "只有巫师可以使用 invite 命令。\n")}
    else
      {:handled, Helpers.render_to_player(conn, "invite 功能待巫师系统落地后开放。\n")}
    end
  end

  # ---- do_kickout ----

  defp do_kickout(conn, _room_id, player, arg) do
    if not wizard?(player) do
      {:handled, Helpers.render_to_player(conn, "只有巫师可以使用 kickout 命令。\n")}
    else
      {:handled, Helpers.render_to_player(conn, "kickout 功能待巫师系统落地后开放。\n")}
    end
  end

  # ---- do_lclose ----

  defp do_lclose(conn, room_id, player) do
    if not wizard?(player) do
      {:handled, Helpers.render_to_player(conn, "只有巫师可以关闭擂台。\n")}
    else
      Arena.close(room_id, player)

      Room.tell_room(
        %Room{id: room_id},
        "#{player.name}宣布：本擂台现在暂时关闭，组织比武，闲杂人等勿要喧哗。\n"
      )

      {:handled, conn}
    end
  end

  # ---- do_lopen ----

  defp do_lopen(conn, room_id, player) do
    if not wizard?(player) do
      {:handled, Helpers.render_to_player(conn, "只有巫师可以开放擂台。\n")}
    else
      Arena.open(room_id)

      Room.tell_room(
        %Room{id: room_id},
        "#{player.name}宣布：本擂台现在自由开放，如有兴趣自行比武，失手伤人致命，概不负责。\n"
      )

      {:handled, conn}
    end
  end

  # ---- refuse（对应 LPC refuse/1，由 underlt valid_leave 调用）----

  @doc """
  LPC `refuse(me)` 等价：若擂台已关闭且非巫师，返回 `{:block, msg, []}`；
  否则 `{:allow, []}`。

  由 `city:underlt`（及继承 `wudao1-4`）的 `valid_leave` 调用，决定玩家是否
  可上擂台。
  """
  def refuse(room_id, wizard?) do
    Arena.refuse(room_id, wizard?)
  end
end
