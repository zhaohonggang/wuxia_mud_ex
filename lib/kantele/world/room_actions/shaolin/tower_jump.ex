defmodule Kantele.World.RoomActions.Shaolin.TowerJump do
  @moduledoc """
  钟楼 / 鼓楼七层从汉白玉窗台跃下的共享实现
  （`d/shaolin/gulou7.c::do_out` 与 `d/shaolin/zhonglou7.c::do_out`）。

  两份 LPC 除「 divisor 属性」与 `start_busy(5)` 的先后外完全同构：

  | gulou7 | zhonglou7 |
  |---|---|---|
  `ging_cost = 600 / X`、`qi_cost = 500 / X` | `int` | `dex` |
  `start_busy(5)` | 跳之前 | 落地后 |
  落点 | `shaolin:gulou` | `shaolin:zhonglou` |

  流程：`i = query_skill("dodge") + random(5)`；精/气不足支付代价时 `i = 0`；
  广播起跳 → 移动 → 广播落地 → `i < 50` 死亡（置 `temp["die_reason"]`）、
  `i < 125` 昏厥、否则稳稳站地并在 `i > 175 && dodge < 200` 时提升轻功，
  最后扣 `jing`/`qi`。
  """

  alias Kantele.Feature.Damage
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Shaolin.Support

  @leap_vision "$N爬上窗台，一个纵身，跳了下去。\n"
  @land_vision "只听『砰』地一声$N从塔顶跳了下来。\n"
  @safe_vision "$N已稳稳地站在地上。\n"
  @die_reason "从塔顶失足掉了下来摔死了"

  @doc "执行跃下；`opts` 为 `%{room_id:, dest:, divisor:, busy_before:}`。"
  def run(conn, %{room_id: room_id, dest: dest, divisor: divisor, busy_before: busy_before}) do
    character = Support.current(conn)
    denom = Support.attr(character, divisor)

    {ging_cost, qi_cost, i} =
      if denom > 0 do
        {div(600, denom), div(500, denom), Support.skill(character, "dodge") + Support.random(5)}
      else
        {0, 0, 0}
      end

    jing = Map.get(character.meta.vitals, :jing, 0) || 0
    qi = Map.get(character.meta.vitals, :qi, 0) || 0
    i = if jing < ging_cost or qi < qi_cost, do: 0, else: i

    conn =
      if busy_before,
        do: Support.start_busy(conn, 5),
        else: conn

    conn =
      conn
      |> Helpers.broadcast_vision(room_id, @leap_vision)
      |> Helpers.move_to(dest)
      |> then(fn c ->
        if busy_before,
          do: Support.start_busy(c, 5),
          else: c
      end)
      |> Helpers.broadcast_vision(dest, @land_vision)

    cond do
      i < 50 ->
        character = Support.put_temp(Support.current(conn), "die_reason", @die_reason)
        conn |> Support.save(character) |> Break.die()

      i < 125 ->
        Support.unconcious(conn)

      true ->
        land_safely(conn, dest, i, ging_cost, qi_cost)
    end
  end

  defp land_safely(conn, dest, i, ging_cost, qi_cost) do
    conn = Helpers.broadcast_vision(conn, dest, @safe_vision)
    character = Support.current(conn)
    dodge = Support.skill(character, "dodge")

    stats =
      if i > 175 and dodge < 200 do
        Support.improve(
          character.meta.stats,
          "dodge",
          1 + Support.random(Support.attr(character, :dex))
        )
      else
        character.meta.stats
      end

    character = %{character | meta: %{character.meta | stats: stats}}

    case Damage.receive_damage(character, "jing", ging_cost) do
      {:ok, character} ->
        case Damage.receive_damage(character, "qi", qi_cost) do
          {:ok, character} ->
            conn |> Support.save(character)

          _ ->
            conn
        end

      _ ->
        conn
    end
  end
end
