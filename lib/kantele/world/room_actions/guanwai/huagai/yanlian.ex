defmodule Kantele.World.RoomActions.Guanwai.Huagai.Yanlian do
  @moduledoc """
  华盖峰（`d/guanwai/huagai.c`）的 `do_yanlian`（`add_action("do_yanlian", "yanlian")`）。

  苗家剑法 >= 250、性格「光明磊落」、未学胡家刀法、手持刀/剑、
  `random(10)==1`、`shen > 50000` 时触发 16 段对白，末段授「胡家刀法」1 级；
  否则 `:not_handled` 放行全局 `yanlian` 演练命令。

  时序与文案见 `Kantele.World.RoomActions.Guanwai.YanlianStory`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Guanwai.YanlianStory

  @room_id "guanwai:huagai"

  @impl true
  def run(conn, %{room_id: @room_id} = params), do: YanlianStory.run(conn, params)

  def run(_conn, _params), do: :not_handled
end
