defmodule Kantele.World.NpcActions.Join do
  @moduledoc """
  NPC 私有动作：`join`（乌老大处自由进入屠人场，`d/pk/npc/wu.c do_join()`）。

  仅注册于 `pk:entry`。与 `sign` 的赛事报名不同，`join` 走 LPC
  `PK_D->join_competition(me)`： SLEEPING 态、经验 >= 800000 或
  `team_fight` 临时标记、无 condition，随后由 daemon 发 `pkd/enter`
  把玩家送入随机 PK 房间（`pk:turen1..12`）。
  """

  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [render: 4]

  alias Kantele.Character.CommandView
  alias Kantele.Character.Pkd
  alias Kantele.World.NpcActions.Helpers

  @room_id "pk:entry"
  @npc_name "乌老大"

  @impl true
  def run(conn, %{room_id: room_id}) when is_binary(room_id) do
    if room_id == @room_id, do: do_join(conn), else: :not_handled
  end

  def run(_conn, _params), do: :not_handled

  defp do_join(conn) do
    cond do
      Pkd.is_pking() ->
        notify_fail(conn, "#{@npc_name}眉头一皱道：现在里面正比赛呢，你这些人等等吧。\n")

      Pkd.is_ready() ->
        notify_fail(conn, "#{@npc_name}懒懒道：要想正式比赛就进去，其他人先等着。\n")

      true ->
        conn =
          Helpers.broadcast(
            conn,
            @room_id,
            "$N赔笑对#{@npc_name}道：我进去溜达溜达，放行可好？\n"
          )

        case Pkd.join_competition(current(conn)) do
          {:ok, :joined} ->
            name = current(conn).name
            Helpers.broadcast(conn, @room_id, "#{name}一溜小跑进了屠人场。\n")

          {:error, msg} ->
            notify_fail(conn, "#{msg}\n")
        end
    end
  end

  defp notify_fail(conn, text) do
    render(conn, CommandView, "text", %{text: text})
  end

  defp current(%{private: %{update_character: char}}) when not is_nil(char), do: char
  defp current(%{character: char}), do: char
end
