defmodule Kantele.World.RoomActions.Huashan.Lianhua.Jump do
  @moduledoc """
  莲花峰 `jump jianzhong`（`#64`：`d/huashan/lianhua.c::do_jump`）。

  `qi < 300` / busy / fighting 三门；`dodge < 200 || str < 30` 时摔落并损
  `qi / 2` 精力伤，否则 `start_busy(1 + random(3))` 后跃上 `huashan:jianzhong`。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "huashan:lianhua"
  @target "huashan:jianzhong"

  @impl true
  def run(conn, %{verb: "do_jump", trailing: arg, room_id: @room_id}) do
    character = Common.current(conn)

    cond do
      String.trim(to_string(arg || "")) != "jianzhong" ->
        Helpers.render_to_player(conn, "你要往哪儿跳？\n")

      Common.vitals(character).qi < 300 ->
        Helpers.render_to_player(conn, "你力气不加。\n")

      Common.busy_or_fighting?(character) ->
        Helpers.render_to_player(conn, "等你忙完了再说。\n")

      Common.skill(character, "dodge") < 200 or Common.str(character) < 30 ->
        qi = Common.vitals(character).qi

        conn
        |> Common.vision(
          @room_id,
          "$N提一口气，窜高数尺，往莲花峰上峭壁跳去 ……\n$N爬了十来丈，已然力气不加，当即摔了下来，浑身鲜血直流。\n"
        )
        |> Common.wound_vital(:qi, div(qi, 2))

      true ->
        conn
        |> Common.start_busy(1 + :rand.uniform(3))
        |> Common.vision(
          @room_id,
          "\n$N纵身跃起，窜高数尺，左足踏在峭壁上的小洞之中，跟着窜起，右足对准一丛青苔踢了进去，软泥迸出，石壁上竟然又有一个小穴可以容足，$N深吸一口气，双臂抓住石壁上突出的石块，猛地用力一跃，跳上了峭壁。\n"
        )
        |> Helpers.move_to(@target)
    end
  end

  def run(_conn, _params), do: :not_handled
end
