defmodule Kantele.World.RoomActions.Guanwai.Taxue.Amble do
  @moduledoc """
  `d/guanwai/taxue.c::do_amble`（verb `amble`，踏雪院踏雪无痕）。

  LPC 逻辑：

  1. `is_busy()` → notify_fail("你现在忙着呢。\\n")
  2. `is_fighting()` → notify_fail("你正忙着打架呢。\\n")
  3. `start_busy(2 + random(3))`（2..4 轮）
  4. `is_valid()` = `NATURE_D->query_month() >= 10 || <= 2`（冬月）：
     - 非冬月 → write("你在院子里面慢慢的溜达了一圈，满惬意，就是太无聊了。\\n")，结束
  5. `neili < 100` → write("你看了看满院的积雪，提了一口真气，忽然觉得内力有些不济。\\n")，结束
  6. `add("neili", -50 - random(50))`（扣 50..99）+
     write("你深吸一口气，脚点积雪，轻飘飘的迈开步去。\\n")
  7. `lvl = query_skill("sixiang-bufa", 1)`：
     - `lvl < 50` → 陷雪 vision
     - `lvl < 100` → 留下深浅不一脚印 vision
     - `>= 100` → 三选一 vision + `can_improve_skill` 判定下
       `improve_skill("dodge", lvl/2 + random(lvl/2))` 与
       `improve_skill("sixiang-bufa", lvl/2 + random(lvl/2))`

  `is_valid?/1` 与 `amble/3` 为纯/可注入月份的入口，便于定向测试覆盖冬月与非冬月。
  """

  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.GameTime
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common

  @room_id "guanwai:taxue"
  @skill "sixiang-bufa"

  @busy "你现在忙着呢。\n"
  @fighting "你正忙着打架呢。\n"
  @not_winter "你在院子里面慢慢的溜达了一圈，满惬意，就是太无聊了。\n"
  @low_neili "你看了看满院的积雪，提了一口真气，忽然觉得内力有些不济。\n"
  @start "你深吸一口气，脚点积雪，轻飘飘的迈开步去。\n"

  @vision_low "$N晃晃悠悠的走了两步，“噗”的一下脚深深的陷入了雪中，一脸懊丧之色。\n"
  @vision_mid "$N勉勉强强的绕着院子走了一圈，留了一地深浅不一的脚印，惹得众人大笑。\n"

  @vision_high [
    "$N哈哈一笑，双足连环踏雪而走，身形飘洒之极！\n",
    "$N脸色木然，只是不住的凝神前行，背后几乎没有留下半点脚印。\n",
    "$N迈开大步，一步步的走了出去，不一会儿便走了一圈，自顾坐下冥神思索。\n"
  ]

  @impl true
  def run(conn, params) do
    amble(conn, params, current_month())
  end

  @doc "LPC `is_valid()`：`m >= 10 || m <= 2`。"
  def is_valid?(month) when is_integer(month), do: month >= 10 or month <= 2

  @doc false
  def current_month, do: GameTime.game_localtime().month

  @doc "按可注入游戏月份执行 `do_amble`（`run/2` 调用入口）。"
  def amble(conn, %{room_id: @room_id}, month) when is_integer(month) do
    character = Helpers.current(conn)
    combat = Map.get(character.meta, :combat) || %Combat{}

    cond do
      Combat.busy?(combat) ->
        Helpers.render_to_player(conn, @busy)

      Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, @fighting)

      true ->
        conn = Common.start_busy(conn, 2 + :rand.uniform(3) - 1)

        if not is_valid?(month) do
          Helpers.render_to_player(conn, @not_winter)
        else
          character = Helpers.current(conn)
          vitals = Map.get(character.meta, :vitals) || %Vitals{}

          if (vitals.neili || 0) < 100 do
            Helpers.render_to_player(conn, @low_neili)
          else
            winter_amble(conn, character, vitals)
          end
        end
    end
  end

  def amble(_conn, _params, _month), do: :not_handled

  defp winter_amble(conn, character, vitals) do
    cost = 50 + :rand.uniform(50) - 1
    neili = max((vitals.neili || 0) - cost, 0)

    conn =
      put_character(conn, %{
        character
        | meta: %{character.meta | vitals: %{vitals | neili: neili}}
      })

    conn = Helpers.render_to_player(conn, @start)

    level = Stats.skill(Common.stats(Helpers.current(conn)), @skill)

    cond do
      level < 50 ->
        Helpers.broadcast_vision(conn, @room_id, @vision_low)

      level < 100 ->
        Helpers.broadcast_vision(conn, @room_id, @vision_mid)

      true ->
        vision = Enum.at(@vision_high, :rand.uniform(3) - 1)
        points = div(level, 2) + :rand.uniform(div(level, 2)) - 1

        conn
        |> Helpers.broadcast_vision(@room_id, vision)
        |> Common.gain_skill("dodge", points)
        |> Common.gain_skill(@skill, points)
    end
  end
end
