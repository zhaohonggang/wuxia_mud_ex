defmodule Kantele.World.RoomActions.Shaolin.Damodong.Mianbi do
  @moduledoc """
  `d/shaolin/damodong.c` 的 `do_mianbi`（`面壁` / `mianbi`）。

  LPC 原文：

      message_vision("$N面对着达摩洞後半边的石壁跌坐静思，良久，似有所悟。\n", me);
      me->set_busy(10);
      me->set("shen", 0);
      return 1;

  `me->set("shen", 0)` 对应 `%{stats | shen: 0}`；`start_busy(10)` 用
  `Combat.start_busy/2`。同房间 `init()` 里的竹片 14 根轻功奖励由
  `Kantele.World.RoomActions.Shaolin.Init` 落地。
  """

  use Kantele.World.RoomAction

  alias Kantele.Character.Combat
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @vision "$N面对着达摩洞後半边的石壁跌坐静思，良久，似有所悟。\n"

  @impl true
  def run(conn, %{room_id: room_id}) do
    character = Support.current(conn)
    stats = %{character.meta.stats | shen: 0}
    combat = Combat.start_busy(character.meta.combat || %Combat{}, 10)
    character = %{character | meta: %{character.meta | stats: stats, combat: combat}}

    conn
    |> Support.save(character)
    |> Helpers.broadcast_vision(room_id, @vision)
  end
end
