defmodule Kantele.World.RoomActions.Death.Sky.Move do
  @moduledoc """
  地府一重天至十二重天（`d/death/sky/sky1.c`–`sky12.c`）的 `do_move`。

  十二间房 `init()` 均把 `jump`/`move`/`tiao`/`enter`/`up` 注册到本房 `do_move`：

      if (! arg || arg == "") return 0;
      if (arg == "yunti") {
          if (present("tian shen", environment(me))) { write(...); return 1; }
          message_vision(HIW "\\n$N顺着云梯轻轻一纵，身体便随着气流飘了上去……\\n" NOR, me);
          me->move("<下一层>");
          return 1;
      }
      return 0;

  天神（`death:tianshen` / `tian shen` / 天神）在场时按层级给不同私聊拦阻
  （sky1/sky3 含 `RANK_D->query_respect(me)`，sky2 剑气拦路，sky4–12 统一
  「只见一个人影突然晃动」）；不在场则播云梯 vision 并瞬移下一重天
  （sky12 → `death:skylocal`）。仅 `arg == "yunti"` 命中，其余 `:not_handled`
  放行全局命令。

  ## 测试注入

  `conn.private[:sky_guard_present]` 可显式覆盖守卫在场判定（`true`/`false`）。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @ascend "\n$N顺着云梯轻轻一纵，身体便随着气流飘了上去……\n"
  @guard_identifiers ["death:tianshen", "tian shen", "tian", "shen", "天神"]

  @blocked_by_room %{
    "death:sky1" => "只听天神一声暴喝：“这位{respect}，请停步。”\n",
    "death:sky2" => "只见天神身形一晃，剑如闪电，一剑凌空刺出，剑气纵横，挡住了去路。\n",
    "death:sky3" => "只听天神说道：“这位{respect}，你还是下来吧。”\n"
  }

  @blocked_default "只见一个人影突然晃动，挡在你面前。\n"

  @next_room %{
    "death:sky1" => "death:sky2",
    "death:sky2" => "death:sky3",
    "death:sky3" => "death:sky4",
    "death:sky4" => "death:sky5",
    "death:sky5" => "death:sky6",
    "death:sky6" => "death:sky7",
    "death:sky7" => "death:sky8",
    "death:sky8" => "death:sky9",
    "death:sky9" => "death:sky10",
    "death:sky10" => "death:sky11",
    "death:sky11" => "death:sky12",
    "death:sky12" => "death:skylocal"
  }

  @impl true
  def run(conn, %{trailing: "yunti", room_id: room_id}) do
    case @next_room[room_id] do
      nil ->
        :not_handled

      next ->
        if guard_present?(conn, room_id) do
          text = blocked_text(conn, room_id)
          Helpers.render_to_player(conn, text)
        else
          conn
          |> Helpers.broadcast_vision(room_id, @ascend)
          |> Helpers.move_to(next)
        end
    end
  end

  def run(_conn, _params), do: :not_handled

  def blocked_text(conn, room_id) do
    text = Map.get(@blocked_by_room, room_id, @blocked_default)

    if String.contains?(text, "{respect}") do
      String.replace(text, "{respect}", NpcHelpers.respect(conn.character))
    else
      text
    end
  end

  defp guard_present?(conn, room_id) do
    case Map.get(conn.private, :sky_guard_present) do
      override when is_boolean(override) ->
        override

      _ ->
        chars = Room.characters_for_conn(conn)
        chars = if chars == [], do: Room.npc_characters_by_id(room_id), else: chars

        # 房间快照为空（无房间进程）时按 UCL 静态常驻天神视为在场。
        chars == [] or
          Enum.any?(chars, fn c ->
            meta = Map.get(c, :meta) || %{}
            aliases = Map.get(meta, :aliases) || Map.get(c, :aliases) || []
            values = [Map.get(c, :id), Map.get(c, :name)] ++ List.wrap(aliases)
            Enum.any?(values, &(&1 in @guard_identifiers))
          end)
    end
  end
end
