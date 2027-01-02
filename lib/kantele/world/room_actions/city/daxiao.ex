defmodule Kantele.World.RoomActions.City.Daxiao do
  @moduledoc """
  大小赌场房动作：`gamble`（P5-9 #9 一次性场景，移植自 `d/city/daxiao.c`）。

  与 `bet` 同构：本模块只做三件事——取状态、分发、落世界。赢输逻辑
  全在纯模块 `Kantele.World.DaxiaoGame`，本模块负责：

  1. **取状态**：房间 `state["daxiao"]`（`Room.get_state_by_id/2`，仅内存）。
     不存在时用 `DaxiaoGame.new/0`（对应 LPC `fresh()` 初始化三粒骰子）。
  2. **分发**：`gamble` 动词按 LPC `do_gamble` 语义校验下注（big/small，金额 1-50，
     上限由货币 base_value 决定），调 `DaxiaoGame.place_bet/4`，扣玩家铜钱，
     把下注记进房间状态并广播 vision。
  3. **落世界**：`{:ok, _}` 时写回房间状态；结算由 `sos/1` 触发（对应 LPC
     `sos()`），判三粒骰子点数和（4-10 小，11-17 大，三枚相同大小通吃），
     广播结果并给赢家发 `daxiao/payout` 事件。

  ## 与 LPC 的差异

  - 货币：LPC 按金/银/币三种通货 + `base_value` 折算上限；本移植是扁平铜钱，
    押注额直接按铜钱计，货币种类 token 仅作语法占位。
  - 骰子画面：LPC 用 ASCII 骰面图，本移植简化为播报点数（视觉等价，非玩法差异）。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.World.DaxiaoGame
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @impl true
  def run(conn, %{verb: "gamble", trailing: arg, room_id: room_id}) do
    case Map.get(conn, :character) do
      %{id: id, name: name} when is_binary(id) and is_binary(room_id) ->
        player = %{id: id, name: name}
        handle_gamble(conn, room_id, player, String.trim(arg))

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  # ---- 下注 ----

  defp handle_gamble(conn, room_id, player, arg) do
    case String.split(arg) do
      [kind, amount_str, _money] ->
        case Integer.parse(amount_str) do
          {amount, ""} -> place(conn, room_id, player, kind, amount)
          _ -> {:handled, Helpers.render_to_player(conn, gamble_usage())}
        end

      _ ->
        {:handled, Helpers.render_to_player(conn, gamble_usage())}
    end
  end

  defp place(conn, room_id, player, kind, amount) do
    state = load(room_id) |> ensure_fresh(room_id)

    case DaxiaoGame.place_bet(state, player, kind, amount) do
      {:error, msg} ->
        {:handled, Helpers.render_to_player(conn, msg)}

      {:ok, new_state} ->
        case deduct(conn, amount) do
          {:error, msg} ->
            {:handled, Helpers.render_to_player(conn, msg)}

          {:ok, conn2} ->
            Room.put_state_by_id(room_id, "daxiao", new_state)

            conn2
            |> Helpers.broadcast_vision(
              room_id,
              "#{player.name}押#{amount}文铜钱于#{DaxiaoGame.kind_name(kind)}。\n"
            )
            |> then(&{:handled, &1})
        end
    end
  end

  # 首次下注前若尚未 fresh，先掷三粒骰子初始化局面。
  defp ensure_fresh(%{dice: nil} = state, room_id) do
    fresh_state = DaxiaoGame.fresh(state)
    Room.put_state_by_id(room_id, "daxiao", fresh_state)
    fresh_state
  end

  defp ensure_fresh(state, _room_id), do: state

  # 扣扁平铜钱；不足返回「你有那么多钱吗」。
  defp deduct(conn, amount) do
    character = current(conn)

    case character.meta.coins do
      coins when is_integer(coins) and coins >= amount ->
        meta = %{character.meta | coins: coins - amount}
        {:ok, put_character(conn, %{character | meta: meta})}

      _ ->
        {:error, "庄家皱眉道：你有那么多钱吗？\n"}
    end
  end

  # ---- 结算（sos）----

  @doc "结算当前盘：判大小、广播、给赢家加币（发 daxiao/payout 事件）、重开盘。"
  def sos(room_id) do
    {state, winner, total, payouts} = DaxiaoGame.finish(load(room_id))
    Room.put_state_by_id(room_id, "daxiao", state)

    if total == 0 do
      broadcast(room_id, "庄家叫道：空盘！\n")
    else
      broadcast(room_id, "庄家叫道：#{DaxiaoGame.kind_name(winner)}！\n")
    end

    Enum.each(payouts, fn p ->
      if p.won and p.payout > 0 do
        send_payout(p.player_id, p.payout)
      end
    end)

    # 结算后立即 fresh 下一盘
    fresh_state = DaxiaoGame.fresh(%{dice: nil})
    Room.put_state_by_id(room_id, "daxiao", fresh_state)
    broadcast(room_id, "庄家重新掷三粒色子，新盘开始押注。\n")

    :ok
  end

  # ---- 状态存取 ----

  defp load(room_id) do
    case Room.get_state_by_id(room_id, "daxiao") do
      %{dice: _} = state -> state
      _ -> DaxiaoGame.new()
    end
  end

  defp broadcast(room_id, text) do
    Room.tell_room(%Room{id: room_id}, text)
    :ok
  end

  # ---- 加币（跨进程，同 bet.ex 的 send_payout/2）----

  defp send_payout(player_id, amount) when is_binary(player_id) and is_integer(amount) do
    for {_channel, pid, _opts} <- Kantele.Communication.subscribers("characters:#{player_id}") do
      if is_pid(pid) do
        send(pid, %Kalevala.Event{
          from_pid: self(),
          topic: "daxiao/payout",
          data: %{amount: amount}
        })
      end
    end

    :ok
  end

  defp send_payout(_player_id, _amount), do: :ok

  defp current(conn), do: conn.private.update_character || conn.character

  defp gamble_usage, do: "庄家讥笑道：哪里有你那样赌钱的？\n"
end
