defmodule Kantele.World.RoomActions.Shenlong.Zhang3.Join do
  @moduledoc """
  d/shenlong/npc/zhang3.c do_join — 加入神龙教(join shenlongjiao)。

  LPC 逻辑：
    do_join(arg)：
      - arg != "shenlongjiao" → notify_fail("章老三问道：'你要加入什么组织？'")
      - 已入神龙教 → notify_fail("你已经是神龙教弟子了。")
      - 否则 → message_vision("章老三 nods...") + set("shenlong/joined", 1)

  ex 实现：RoomAction.handler，动词 `join`，注册于 `shenlong:zhang3`。
  UCL 端：`data/world/shenlong.ucl` `characters.zhang3.init.add_actions = ["join"]`（已存在）。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Records

  @not_shenlongjiao "章老三问道：“你要加入什么组织？”\n"
  @already_joined "你已经是神龙教弟子了。\n"
  @success_vision "章老三对着{NPC}点了点头，说道：“好，从今往后你便是我神龙教中人了。”\n"

  @impl true
  def run(conn, %{room_id: _room_id, trailing: trailing}) do
    arg = String.trim(trailing || "")

    cond do
      arg != "shenlongjiao" ->
        Helpers.render_to_player(conn, @not_shenlongjiao)
        conn

      Helpers.flag?(current_char(conn), "shenlong/joined") ->
        Helpers.render_to_player(conn, @already_joined)
        conn

      true ->
        do_join_success(conn)
    end
  end

  defp do_join_success(conn) do
    name = current_char(conn) |> Map.get(:name, "这位")

    conn
    |> Helpers.broadcast_vision(
      "shenlong:zoulang",
      String.replace(@success_vision, "{NPC}", name)
    )
    |> then(&set_joined_flag/1)
  end

  defp set_joined_flag(conn) do
    character = current_char(conn)
    meta = character.meta || %{}
    env = Map.put(Map.get(meta, :env, %{}) || %{}, "shenlong/joined", 1)
    character = %{character | meta: %{meta | env: env}}

    Records.save(character)
    put_character(conn, character)
  end

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c
end
