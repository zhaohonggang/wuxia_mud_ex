defmodule Kantele.World.RoomActions.Death.Emptyroom.Get do
  @moduledoc """
  `d/death/emptyroom.c::do_get`：背阴山后房间。

  `init()` 注册 eat/get/kill/fight/cast/bian/fly/look/l/perform/steal 全部走 do_get，
  均 `return 1` 阻断任何动作。Elixir 侧直接返回原 conn（handler 已处理，不做任何
  状态变更），对全局命令零行为影响。
  """

  use Kantele.World.RoomAction

  @impl true
  def run(conn, _params), do: conn
end
