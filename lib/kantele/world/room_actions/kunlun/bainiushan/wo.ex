defmodule Kantele.World.RoomActions.Kunlun.Bainiushan.Wo do
  @moduledoc """
  白牛山 `d/kunlun/bainiushan.c::do_wo`。

  LPC 原文：

      if (! arg || (arg != "stone") ) return notify_fail("你要卧在什么上面？\n");
      if (this_player()->is_busy()) return notify_fail("你正忙着呢。\n");
      if (this_player()->query_temp("marks/wo")) return notify_fail("你已经躺在青石上了。\n");
      this_player()->set_temp("marks/wo", 1);
      return notify_fail(HIC "你侧身躺于青石上，意守丹田，口眼轻闭，双腿自"
                             "然微曲，全身放松。\n" NOR);

  `valid_leave` 的 `delete_temp("marks/wo")` 由 `RoomLeaveHandlers` 负责。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records
  alias Kantele.World.RoomActions.Helpers

  @arg "你要卧在什么上面？\n"
  @busy "你正忙着呢。\n"
  @again "你已经躺在青石上了。\n"
  @lie "你侧身躺于青石上，意守丹田，口眼轻闭，双腿自然微曲，全身放松。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    if String.trim(arg || "") != "stone" do
      Helpers.render_to_player(conn, @arg)
    else
      character = current(conn)
      combat = character.meta.combat || %Combat{}

      cond do
        Combat.busy?(combat) ->
          Helpers.render_to_player(conn, @busy)

        Map.get(character.meta.temp || %{}, "marks/wo") ->
          Helpers.render_to_player(conn, @again)

        true ->
          character = %{
            character
            | meta: PlayerMeta.put_temp(character.meta, "marks/wo", 1)
          }

          Records.save(character)

          conn
          |> Helpers.render_to_player(@lie)
          |> put_character(character)
      end
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
