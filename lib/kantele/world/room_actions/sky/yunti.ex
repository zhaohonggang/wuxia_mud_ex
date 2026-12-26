defmodule Kantele.World.RoomActions.Sky.Yunti do
  @moduledoc """
  天梯 `do_move`（对应 `d/sky/sky1.c`–`sky5.c::do_move`）。

  五间房在 `init()` 里都把 `jump` / `move` / `tiao` / `enter` / `up` 注册到
  各自独立的 `do_move`，逻辑同构：

      if (! arg || arg == "") return 0;
      if (arg == "yunti") {
          if (present("<守卫>", environment(me))) { write(...); return 1; }
          message_vision(HIW "\\n$N顺着云梯轻轻一纵，身体便随着气流飘了上去……\\n", me);
          me->move("<下一层>");
          return 1;
      }
      return 0;

  守卫在则只给行动者私发拦阻文案（sky1/sky3 含 `RANK_D->query_respect(me)`），
  不在则房间广播 + 瞬移到下一层（sky5 终点是 `/u/mudren/workroom`）。
  守卫判定复用 `Room.characters_for_conn/1`（生产走房间进程快照，单测可注入
  `conn.private.room.characters`）；快照缺失时按 UCL 静态常驻视为守卫在场。

  ## 测试注入

  `conn.private[:sky_guard_present]` 可显式覆盖守卫在场判定（`true`/`false`），
  便于不造房间进程时覆盖两条分支。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @ascend "\n$N顺着云梯轻轻一纵，身体便随着气流飘了上去……\n"

  # 守卫 id / 别名 / LPC present() 用名，任一命中即拦阻。
  @rules %{
    "sky:sky1" => %{
      guards: ["sky:tie", "tie chuanjia", "铁传甲"],
      blocked: "只听铁传甲一声暴喝：“这位{respect}，请停步。”\n",
      next: "sky:sky2"
    },
    "sky:sky2" => %{
      guards: ["sky:li2", "li xiaoyao", "李逍遥"],
      blocked: "只见李逍遥身形一晃，剑如闪电，一剑凌空刺出，剑气纵横，挡住了去路。\n",
      next: "sky:sky3"
    },
    "sky:sky3" => %{
      guards: ["sky:hua", "hua yingxiong", "华英雄"],
      blocked: "只听华英雄说道：“这位{respect}，你还是下来吧。”\n",
      next: "sky:sky4"
    },
    "sky:sky4" => %{
      guards: ["sky:kou", "kou zhong", "寇仲", "sky:xu", "xu ziling", "徐子陵"],
      blocked: "只见一个人影突然晃动，挡在你面前。\n",
      next: "sky:sky5"
    },
    "sky:sky5" => %{
      guards: ["sky:beichou", "bei chou", "北丑"],
      blocked: "只见一个人影突然晃动，挡在你面前。\n",
      next: "mudren:workroom"
    }
  }

  def run(conn, %{trailing: trailing, room_id: room_id}) do
    case {@rules[room_id], trailing} do
      {%{guards: guards, blocked: blocked, next: next}, "yunti"} ->
        if guard_present?(conn, room_id, guards) do
          text =
            if String.contains?(blocked, "{respect}") do
              String.replace(blocked, "{respect}", NpcHelpers.respect(conn.character))
            else
              blocked
            end

          Helpers.render_to_player(conn, text)
        else
          conn
          |> Helpers.broadcast_vision(room_id, @ascend)
          |> Helpers.move_to(next)
        end

      _ ->
        # LPC `return 0`：无参或 arg != "yunti" 交回全局命令
        :not_handled
    end
  end

  def run(conn, _params), do: run(conn, %{trailing: "", room_id: conn.character.room_id})

  defp guard_present?(conn, room_id, guards) do
    case Map.get(conn.private, :sky_guard_present) do
      override when is_boolean(override) ->
        override

      _ ->
        chars = Room.characters_for_conn(conn)
        chars = if chars == [], do: Room.npc_characters_by_id(room_id), else: chars

        # 房间快照为空（未注入/无房间进程）时按 UCL 静态常驻视为守卫在场。
        chars == [] or
          Enum.any?(chars, fn c ->
            meta = Map.get(c, :meta) || %{}
            aliases = Map.get(meta, :aliases) || Map.get(c, :aliases) || []
            values = [Map.get(c, :id), Map.get(c, :name)] ++ List.wrap(aliases)
            Enum.any?(values, &(&1 in guards))
          end)
    end
  end
end
