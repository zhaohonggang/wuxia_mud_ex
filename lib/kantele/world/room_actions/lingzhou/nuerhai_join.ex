defmodule Kantele.World.RoomActions.Lingzhou.Nuerhai.Join do
  @moduledoc """
  d/lingzhou/npc/nuerhai.c: do_join("join yipintang")。

  LPC 逻辑：
    1. arg != "yipintang" → notify_fail("努儿海问道：'你要加入什么组织？'")
    2. 已入堂（yipin/joined） → notify_fail("你开什么玩笑？你已经是堂中人了。")
    3. combat_exp < 1000 → notify_fail("我们只要江湖中的成名英雄。你算什么材料？")
    4. 否则 message_vision("努儿海冲着$N笑道：'那好，咱们现在就是一殿之臣，一家人了！'")
       + set("yipin/joined", 1) + command("gongxi <id>)

  ex 侧：`join` 非全局命令，由房间动作拦截。fail 分支给玩家私发文案，
  成功分支广播 vision + 置 meta.env["yipin/joined"] = 1 并落盘。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.Character.Records

  import Kalevala.Character.Conn, only: [put_character: 2]

  @not_yipintang "努儿海问道：“你要加入什么组织？”\n"
  @already_joined "努儿海奇怪地说道：“你开什么玩笑？你已经是堂中人了。”\n"
  @too_weak "努儿海哈的一声大笑起来：“我们只要江湖中的成名英雄。你算什么材料？”\n"
  @success_vision "努儿海冲着{NPC}笑道：“那好，咱们现在就是一殿之臣，一家人了！”\n"

  @impl true
  def run(conn, %{verb: _verb, trailing: trailing, room_id: room_id}) do
    arg = String.trim(trailing || "")

    cond do
      arg != "yipintang" ->
        render_fail(conn, @not_yipintang)

      Helpers.flag?(current_char(conn), "yipin/joined") ->
        render_fail(conn, @already_joined)

      combat_exp_less_than?(current_char(conn), 1000) ->
        render_fail(conn, @too_weak)

      true ->
        do_join_success(conn, room_id)
    end
  end

  defp render_fail(conn, text) do
    conn
    |> Helpers.render_to_player(text)
  end

  defp do_join_success(conn, room_id) do
    name = current_char(conn) |> Map.get(:name, "这位")

    conn
    |> Helpers.broadcast_vision(room_id, String.replace(@success_vision, "{NPC}", name))
    |> then(&set_joined_flag/1)
  end

  defp set_joined_flag(conn) do
    character = current_char(conn)
    meta = character.meta || %{}
    env = Map.put(Map.get(meta, :env, %{}) || %{}, "yipin/joined", 1)
    character = %{character | meta: %{meta | env: env}}

    Records.save(character)
    put_character(conn, character)
  end

  defp current_char(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current_char(%{character: c}), do: c

  defp combat_exp_less_than?(character, threshold) do
    exp =
      character
      |> Map.get(:attributes, %{})
      |> Map.get("combat_exp") ||
        Map.get(character.meta || %{}, :env, %{}) |> Map.get("combat_exp") ||
        0

    is_integer(exp) and exp < threshold
  end
end
