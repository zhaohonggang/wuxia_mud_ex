defmodule Kantele.World.RoomActions.Shaolin.Zhushe.Move do
  @moduledoc """
  `d/shaolin/zhushe.c` 的 `do_move`（`move stone`，猪舍石块下发现乔三槐）。

  LPC 原文要点：

  - `!arg || arg == "" || !query_temp("available")` → `return 0`（`:not_handled`）
  - `arg == "stone"` → 私发「你试著把石块一块块地搬开……」并清 `temp["available"]`
    （UCL 以房间 state `available = 1` 播种，与 `query_temp` 语义等价）
  - `new(npc/lao-qiao, 1)->move(zhushe)` 生成乔三槐
  - 两句 `message_vision` 交代前半段走法与昏死
  - `me->unconcious()` + `remove_call_out("fainting");
    call_out("fainting", 20, me, ob)` → 20 秒后由
    `Kantele.Character.ShaolinCallbackEvent` 的 `:zhushe_fainting` 分支结算

  LPC 里的 `do_remove()` 与 `npc/miao.c` 的 `ask_book` / `ask_hujia_book` 一样
  只是前向声明、全文无定义（`d/shaolin/zhushe.c:7`），属原版死声明。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Spawn
  alias Kantele.World.RoomActions.Shaolin.Support

  @npc_id "shaolin:lao_qiao"
  @available_key "available"

  @found_text "你试著把石块一块块地搬开，突然发现下面埋着个奄奄一息的老人 !\n\n"
  @words "老人断断续续地说道: 我是乔三槐，快...，快往北山上走...，\n" <>
           "进了松林...，往南...，往东...，往西...，往东...，再往北......\n\n"
  @faint_vision "乔三槐嘴唇动了动，似乎还想说些什麽，却因伤重难支，昏死了过去。\n"

  @impl true
  def run(conn, %{trailing: arg, room_id: room_id}) do
    if String.trim(arg) != "stone" or not available?(room_id) do
      :not_handled
    else
      Room.put_state_by_id(room_id, @available_key, 0)

      conn =
        conn
        |> Helpers.render_to_player(@found_text)
        |> Helpers.broadcast_vision(room_id, @words)
        |> Helpers.broadcast_vision(room_id, @faint_vision)

      # LPC `me->unconcious()` 后 qi 通常低于 50（20 秒内无治疗），
      # 若需另一分支可在房间 state["lao_qiao_qi"] 覆盖。
      qi =
        case Room.get_state_by_id(room_id, "lao_qiao_qi") do
          n when is_integer(n) -> n
          _ -> 0
        end

      case Spawn.npc(room_id, @npc_id) do
        {:ok, _npc} -> :ok
        _ -> :ok
      end

      Support.schedule_callback(
        Support.pid(conn),
        %{kind: :zhushe_fainting, room_id: room_id, qi: qi},
        20_000
      )

      conn
    end
  end

  defp available?(room_id) do
    case Room.get_state_by_id(room_id, @available_key) do
      0 -> false
      false -> false
      nil -> true
      _ -> true
    end
  end
end
