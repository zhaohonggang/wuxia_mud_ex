defmodule Kantele.World.NpcActions.Sign do
  @moduledoc """
  NPC 私有动作：`sign`（乌老大处报名屠人大赛，`d/pk/npc/wu.c do_sign()`）。

  仅注册于 `pk:entry`（屠人赛场入口，UCL `characters.wu` 经
  `room_characters "entry"` 挂入）。

  LPC `do_sign` 全链：

  1. 无条件房间广播「陪着笑脸…签个到」；
  2. `combat_exp < 10000` → 房间广播「就你这点本事？只好参加被屠大赛！」；
  3. `PK_D->reject_join(me)` 返回字符串 → NPC `say` 拒绝；
  4. 骑乘检查 → 拒绝；
  5. `deep_inventory` 携人检查 → 拒绝 + 飞踢 + qi -50；
  6. 房间广播放行文案 → 移入 `/d/pk/ready` → 准备室广播入场。

  PK_D 已由 `Kantele.Character.Pkd` 完整建模，报名期经验区间文案由真实
  `reject_join/2` 给出，不再用「无赛事」静态文案代替。
  """

  use Kantele.World.NpcAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Carry
  alias Kantele.Character.Pkd
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Teleport
  alias Kantele.Feature.Damage
  alias Kantele.World.NpcActions.Helpers

  @room_id "pk:entry"
  @ready_room "pk:ready"
  @npc_name "乌老大"
  @exp_required 10_000

  @impl true
  def run(conn, %{room_id: room_id}) when is_binary(room_id) do
    if room_id == @room_id, do: do_sign(conn), else: :not_handled
  end

  def run(_conn, _params), do: :not_handled

  defp do_sign(conn) do
    conn =
      Helpers.broadcast(
        conn,
        @room_id,
        "\n$N陪着笑脸对#{@npc_name}道：您好，您好，我也来签个到。\n"
      )

    if exp_of(conn) < @exp_required do
      Helpers.broadcast(
        conn,
        @room_id,
        "#{@npc_name}抬头看了看$N，不屑道：就你这点本事？只好参加被屠大赛！\n"
      )
    else
      case Pkd.reject_join(conn.character) do
        msg when is_binary(msg) -> Helpers.say(conn, @room_id, @npc_name, msg)
        nil -> after_join_gate(conn)
      end
    end
  end

  defp after_join_gate(conn) do
    cond do
      riding?(conn) ->
        Helpers.say(conn, @room_id, @npc_name, "屠人大赛又不是马术比赛，骑马的都给我下马！")

      Carry.carrying(conn.character) != [] ->
        conn =
          conn
          |> Helpers.say(@room_id, @npc_name, "你背的谁？去比赛还拖家带口的？快给我滚！")
          |> Helpers.broadcast(@room_id, "#{@npc_name}飞起一脚，把$N踢倒在地！\n")

        receive_damage(conn, 50)

      true ->
        conn =
          Helpers.broadcast(
            conn,
            @room_id,
            "#{@npc_name}点点头，对$N道：很好，很好，你先进去准备吧。\n\n" <>
              "$N点点头，向北面的准备室走去。\n"
          )

        conn = Teleport.teleport(conn, @ready_room)
        name = current(conn).name

        Helpers.broadcast(
          conn,
          @ready_room,
          "#{name}精神抖擞的走了进来。\n",
          exclude_actor: true
        )
    end
  end

  defp riding?(conn) do
    temp = Map.get(conn.character.meta || %PlayerMeta{}, :temp) || %{}
    Map.get(temp, :is_riding, false) != false and Map.get(temp, :is_riding, false) != nil
  end

  defp receive_damage(conn, amount) do
    case Damage.receive_damage(current(conn), :qi, amount) do
      {:ok, character} -> put_character(conn, character)
      _ -> conn
    end
  end

  defp exp_of(conn) do
    stats = (conn.character.meta || %PlayerMeta{}).stats || %Stats{}

    case stats do
      %Stats{combat_exp: value} when is_integer(value) -> value
      _ -> 0
    end
  end

  defp current(%{private: %{update_character: char}}) when not is_nil(char), do: char
  defp current(%{character: char}), do: char
end
