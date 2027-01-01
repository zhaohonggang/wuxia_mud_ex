defmodule Kantele.World.RoomActions.Guanwai.Tiyun.Yanlian do
  @moduledoc """
  梯云峰（`d/guanwai/tiyun.c`）的 `do_yanlian`（`add_action("do_yanlian", "yanlian")`）。

  胡家刀法 >= 250、性格「光明磊落」或「国士无双」、未学苗家剑法、
  手持刀/剑、`random(10)==1`、`shen > 50000` 时触发 16 段对白，
  末段授「苗家剑法」1 级；否则 `:not_handled` 放行全局 `yanlian` 演练命令。

  时序与文案见 `Kantele.World.RoomActions.Guanwai.YanlianStory`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Guanwai.YanlianStory

  @room_id "guanwai:tiyun"

  @impl true
  def run(conn, %{room_id: @room_id} = params), do: YanlianStory.run(conn, params)

  def run(_conn, _params), do: :not_handled
end
