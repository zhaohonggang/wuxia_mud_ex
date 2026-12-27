defmodule Kantele.World.ItemActions.BaituoEat do
  @moduledoc """
  白驼山三件物品的私有 `eat` 动作（LPC `add_action("do_eat", "eat")`）。

  - `do_eat_jindan`（`d/baituo/obj/jindan.c`）：金蛇胆 —
    `if (!id(arg)) return notify_fail("你要吃什么？\\n"); return notify_fail("你找死啊。\\n");`
  - `do_eat_qingdan`（`d/baituo/obj/qingdan.c`）：青蛇胆 — 同金蛇胆。
  - `do_eat_shedangao`（`d/baituo/obj/shedangao.c`）：蛇胆膏 —
    `max_jing >= 200 || max_qi >= 200` 拒服；否则 `max_jing < 180` 时四维 +10、
    否则 +2；播 vision 并销毁。

  LPC 中 `id(arg)` 为假时 `notify_fail` 返回 0（交还后续命令），故 ex 侧返回
  `:not_handled`，不改变全局 `eat` 行为。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @poison "你找死啊。\n"
  @ineffective "你吃『蛇胆膏』已无效用！\n"
  @vision "$N吃下一块蛇胆膏，顿觉一股浩荡真气直涌上来，精，气大增...\n"

  @impl true
  def run(conn, %{handler: handler, trailing: arg, item: item, instance: instance}) do
    if is_binary(arg) and String.trim(arg) != "" and Item.matches?(item, String.trim(arg)) do
      case handler do
        "do_eat_jindan" -> Helpers.render_to_player(conn, @poison)
        "do_eat_qingdan" -> Helpers.render_to_player(conn, @poison)
        "do_eat_shedangao" -> eat_shedangao(conn, instance)
        _ -> :not_handled
      end
    else
      :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp eat_shedangao(conn, instance) do
    character = Helpers.current(conn)
    vitals = character.meta.vitals || %{}
    max_jing = Map.get(vitals, :max_jing, 0) || 0
    max_qi = Map.get(vitals, :max_qi, 0) || 0

    if max_jing >= 200 or max_qi >= 200 do
      Helpers.render_to_player(conn, @ineffective)
    else
      delta = if max_jing < 180, do: 10, else: 2

      vitals = %{
        vitals
        | max_jing: max_jing + delta,
          jing: (Map.get(vitals, :jing, 0) || 0) + delta,
          max_qi: max_qi + delta,
          qi: (Map.get(vitals, :qi, 0) || 0) + delta
      }

      character = %{
        character
        | meta: %{character.meta | vitals: vitals},
          inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(character.room_id, @vision, exclude_actor: true)
      |> Helpers.render_to_player(String.replace(@vision, "$N", "你"))
    end
  end
end
