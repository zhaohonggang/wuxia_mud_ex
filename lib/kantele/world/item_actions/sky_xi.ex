defmodule Kantele.World.ItemActions.SkyXi do
  @moduledoc """
  天界双宝「吸取(xi)」（`d/sky/obj/heshibi.c` / `sheli.c::do_eat`）。

  LPC `init()` 给两件宝物注册 `add_action("do_eat", "xi")`，门顺序：

      if (!id(arg))  return notify_fail("你要干什么？\\n");
      if (me->is_busy()) return notify_fail("你现在正忙着呢。\\n");
      if (me->query("power/何氏壁")) return notify_fail("你已经吸取过一次了，恐怕不能再次经受能量的冲击。\\n");
      message_vision(...); me->start_busy(60); remove_call_out("xiqu1"); call_out("xiqu1", 5, me);

  起链后的 7 拍由 `Kantele.Character.SkyXiStepEvent` 推进。
  UCL 物品侧用 `actions = [ { verb = "xi" handler = "do_xi_heshibi" } ]` 区分两件宝物，
  由 `ItemActionHandlers` 统一派发到本模块。
  """

  use Kantele.World.ItemAction

  alias Kantele.Character.{Combat, Records, SkyXiStepEvent}
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @busy "你现在正忙着呢。\n"
  @already "你已经吸取过一次了，恐怕不能再次经受能量的冲击。\n"
  @no_target "你要干什么？\n"

  @starts %{
    "do_xi_heshibi" => %{
      power: "power/何氏壁",
      vision: "\n$N将双手紧紧贴住何氏壁一侧，只见一股白色光芒从宝玉中澎湃而出，夺目的光华将四周照射得一片明亮。\n"
    },
    "do_xi_sheli" => %{
      power: "power/魔尊舍利",
      vision: "\n$N将双手紧紧贴住魔尊舍利，只见一股光芒从中透出，甚至可以看到能量在两者间奔流窜动。\n"
    }
  }

  def run(conn, %{trailing: trailing, item: item, instance: instance, handler: handler}) do
    character = conn.character
    cfg = @starts[handler]

    cond do
      is_nil(cfg) ->
        :not_handled

      trailing == "" or not Item.matches?(item, trailing) ->
        Helpers.render_to_player(conn, @no_target)

      Combat.busy?(character.meta.combat) ->
        Helpers.render_to_player(conn, @busy)

      Helpers.flag?(character, cfg.power) ->
        Helpers.render_to_player(conn, @already)

      true ->
        start_xi(conn, character, cfg, instance)
    end
  end

  def run(conn, _params), do: Helpers.render_to_player(conn, @no_target)

  defp start_xi(conn, character, cfg, instance) do
    combat = Combat.start_busy(character.meta.combat || %Combat{}, 60)
    character = %{character | meta: %{character.meta | combat: combat}}
    Records.save(character)

    kind =
      case cfg.power do
        "power/何氏壁" -> "heshibi"
        _ -> "sheli"
      end

    tick_ms = Map.get(conn.private, :sky_xi_tick)

    conn
    |> Helpers.broadcast_vision(character.room_id, cfg.vision)
    |> Kalevala.Character.Conn.put_character(character)
    |> SkyXiStepEvent.start(kind, instance, tick_ms)
  end
end
