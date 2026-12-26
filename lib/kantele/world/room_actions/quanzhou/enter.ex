defmodule Kantele.World.RoomActions.Quanzhou.Enter do
  @moduledoc """
  泉州/澎湖/赤嵌三处 `enter` 登船动作（`chiqian.c` / `haigang.c` / `penghu.c`
  的 `do_enter` + `tpenghu` / `tdalu` / `ttaiwan`）。

  LPC 流程（三房同构）：

  1. 参数不符 → `tell_object("你要 enter 哪儿？")` / `"你要去哪儿？"`；
  2. 两句 `message_vision`（上船吆喝 + 升帆航向）；
  3. `ob->move(__DIR__"dahai")` + `tell_object("你在海上航行了很久很久.......")`；
  4. `call_out` 10 秒后复查仍在 `dahai`，播报到岸文案并 `move` 到目的地。

  ex 把 10 秒延迟合为同步两段瞬移（`dahai` → 目的地），逐字保留全部文案；
  途中的 `dahai` 不作为可交互停留点（`move_to/2` 会发两段 Movement 事件）。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @voyage "你在海上航行了很久很久.......\n"

  @configs %{
    "quanzhou:chiqian" => %{
      arg: "zhou",
      wrong: "你要 enter 哪儿？\n",
      sail: %{
        v1: "水兵一见有人上船，忙叫了一声：开船喽！\n",
        v2: "水兵升起帆，船就向西方航行。\n",
        arrival: "兵舟终于抵达了海峡中一个大岛。你走下船来。\n",
        dest: "quanzhou:penghu"
      }
    },
    "quanzhou:haigang" => %{
      arg: "chuan",
      wrong: "你要去哪儿？\n",
      sail: %{
        v1: "船夫一见有人上船，忙叫了一声：开船喽！\n",
        v2: "船夫升起帆，船就向东方航行。\n",
        arrival: "大船终于抵达了大海中一个大岛屿。你走下船来。\n",
        dest: "quanzhou:penghu"
      }
    },
    "quanzhou:penghu" => %{
      wrong: "你要去哪儿？\n",
      sail_by_arg: %{
        "chuan" => %{
          v1: "船夫一见有人上船，忙叫了一声：开船喽！\n",
          v2: "船夫升起帆，船就向西方顺风航行。\n",
          arrival: "大船终于抵达了中原的一个繁华城市。你走下船来。\n",
          dest: "quanzhou:haigang"
        },
        "zhou" => %{
          v1: "水兵一见有人上船，忙叫了一声：开船喽！\n",
          v2: "水兵升起帆，船就向东方逆风航行。\n",
          arrival: "战舟终于抵达了台湾的一个破败城市。你走下船来。\n",
          dest: "quanzhou:chiqian"
        }
      }
    }
  }

  @impl true
  def run(conn, %{room_id: room_id, trailing: trailing}) do
    case Map.get(@configs, room_id) do
      nil ->
        conn

      config ->
        arg = String.trim(trailing || "")

        case sail(config, arg) do
          nil ->
            RoomHelpers.render_to_player(conn, config.wrong)

          sail ->
            conn
            |> RoomHelpers.broadcast_vision(room_id, sail.v1)
            |> RoomHelpers.broadcast_vision(room_id, sail.v2)
            |> RoomHelpers.move_to("quanzhou:dahai")
            |> RoomHelpers.render_to_player(@voyage)
            |> RoomHelpers.move_to(sail.dest)
            |> RoomHelpers.render_to_player(sail.arrival)
        end
    end
  end

  defp sail(%{arg: expected, sail: sail}, arg) when arg == expected, do: sail
  defp sail(%{arg: _}, _arg), do: nil

  defp sail(%{sail_by_arg: by_arg}, arg), do: Map.get(by_arg, arg)
end
