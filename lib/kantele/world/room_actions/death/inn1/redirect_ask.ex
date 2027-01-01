defmodule Kantele.World.RoomActions.Death.Inn1.RedirectAsk do
  @moduledoc """
  地府客栈（`d/death/inn1.c`）的 `redirect_ask`（`add_action("redirect_ask", "ask")`）。

  LPC 原文（`redirect_ask` / `do_stuff`）：

      name = (string)ob->query("id");
      if (!str) return 0;
      if (sscanf(str,"%s about %s",tmp1, tmp2) == 2) {
              if (tmp1 == name && tmp2 == "回家")
                      return do_stuff(ob);
              else return 0;
      }
      else return 0;

  `do_stuff` 依次：私聊询问回家 → 房间两条旁观文案（排除 room 与玩家）→
  私聊撞过来眼前一黑 → `ob->reincarnate()` → `move("/d/city/wumiao")` →
  新房间 vision「你忽然发现前面多了一个人影……」。

  EX 中玩家 LPC `query("id")` 对应 `character.id` 去掉 `"player:"` 前缀；
  为兼容直接用完整 id 输入，两种写法都接受。非命中分支返回 `:not_handled`
  放行全局 `ask`。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers

  @room_id "death:inn1"
  @revive_room_id "city:wumiao"

  @msg_ask "你走上前去, 低声的向那个长得跟你一样的人询问回家的事.\n"
  @msg_room_1 "往壁炉那走去, 和一群黑影般的人不知说了些什麽.\n"
  @msg_collide "那人一句话也不说就往你这边撞过来, 你眼前一阵黑....\n"
  @msg_vision "你忽然发现前面多了一个人影，不过那人影又好像已经在那里\n很久了，只是你一直没发觉。\n"

  @impl true
  def run(conn, %{verb: "ask", trailing: arg, room_id: @room_id}) do
    character = Helpers.current(conn)

    case parse_ask(arg) do
      {:ok, target, "回家"} ->
        if target in player_ids(character) do
          do_stuff(conn, character)
        else
          :not_handled
        end

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  # 对应 LPC sscanf(str, "%s about %s", tmp1, tmp2) == 2
  defp parse_ask(arg) when is_binary(arg) do
    case String.split(String.trim(arg), " about ", parts: 2) do
      [target, keyword] -> {:ok, String.trim(target), String.trim(keyword)}
      _ -> :error
    end
  end

  defp parse_ask(_), do: :error

  defp player_ids(character) do
    id = character.id || ""

    [String.replace_prefix(id, "player:", ""), id]
    |> Enum.reject(&(&1 == ""))
  end

  defp do_stuff(conn, character) do
    conn =
      conn
      |> Helpers.render_to_player(@msg_ask)
      |> Helpers.broadcast_except(@room_id, "#{character.name}#{@msg_room_1}")
      |> Helpers.broadcast_except(@room_id, "一眨眼的功夫#{character.name}竟然不见了.\n")
      |> Helpers.render_to_player(@msg_collide)

    # LPC ob->reincarnate()：清幽灵态、回满气血/内力、重置战斗与 startroom
    revived = reincarnate(character)
    conn = put_character(conn, revived)
    Records.save(revived)

    conn
    |> Helpers.move_to(@revive_room_id)
    |> Helpers.broadcast_vision(@revive_room_id, @msg_vision)
  end

  defp reincarnate(character) do
    vitals = character.meta.vitals

    full_vitals = %{
      vitals
      | qi: vitals.max_qi,
        jing: vitals.max_jing,
        neili: vitals.max_neili,
        jingli: vitals.max_jingli
    }

    damage = Map.put(character.meta.damage || %{}, :ghost, false)
    env = Map.put(character.meta.env || %{}, :ghost, false)
    env = Map.put(env, :startroom, @revive_room_id)

    meta = %{
      character.meta
      | vitals: full_vitals,
        damage: damage,
        env: env,
        combat: Kantele.Character.Combat.new()
    }

    %{character | meta: meta}
  end
end
