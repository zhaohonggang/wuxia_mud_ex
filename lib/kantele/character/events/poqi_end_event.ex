defmodule Kantele.Character.PoqiEndEvent do
  @moduledoc """
  独孤九剑「破气式」no_exert 恢复（LPC `poqi_end`，`call_out("poqi_end", 10 + random(ap/30))`）。

  战斗进程在命中后置位 `meta.no_exert` 并以 `Process.send_after` 投递本事件到
  目标角色进程；本模块在目标进程里检查并清除 `no_exert`，播报恢复文案。

  ## 为什么必须在角色进程执行

  `meta`（含 `no_exert` temp）只有角色自己的进程能安全修改并落盘；
  战斗/房间进程拿不到玩家的 `conn`，也改不了 `private.update_character`。
  这与 `HellZhenEvent` / `DongfangKuihuaEvent` 的跨进程约定一致。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Combat.Broadcast

  @doc "topic: poqi/end -> poqi_end/2"
  def poqi_end(conn, %{data: %{target_id: target_id}}) do
    character = conn.private.update_character || conn.character

    if character.id == target_id and Map.get(character.meta, :no_exert) do
      meta = Map.delete(character.meta, :no_exert)
      character = %{character | meta: meta}

      conn =
        conn
        |> put_character(character)
        |> Broadcast.publish(
          "$N深深吸入一口气，脸色由白转红，看起来好多了。\n",
          n1: character.name
        )

      # 目标私发恢复提示（tell_object 对应）
      send(character.pid, {:room_message, "你感到被扰乱的真气慢慢平静了下来。\n"})

      conn
    else
      conn
    end
  end

  def poqi_end(conn, _event), do: conn
end
