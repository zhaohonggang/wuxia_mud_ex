defmodule Kantele.World.RoomActions.Lanzhou.Guangchang.Zuan do
  @moduledoc """
  兰州中央广场 `d/lanzhou/guangchang.c` 的 `do_zuan`（`add_action("do_zuan", "zuan")`）——
  明教弟子钻入地道。

  LPC 原文：

      if (me->is_busy() || me->is_fighting())
              return notify_fail("等你忙完了再说吧！\\n");
      if (me->query("family/family_name") != "明教")
              return notify_fail("什么？\\n");
      me->start_busy(1);
      write(HIC "你趁人不注意，悄悄地钻进地道。\\n" NOR);
      me->move("/d/mingjiao/didao2");
      return 1;
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Combat
  alias Kantele.World.RoomActions.Helpers

  @busy "等你忙完了再说吧！\n"
  @deny "什么？\n"
  @enter "你趁人不注意，悄悄地钻进地道。\n"
  @target "mingjiao:didao2"

  @impl true
  def run(conn, _params) do
    character = current(conn)
    combat = character.meta.combat || %Combat{}

    cond do
      Combat.busy?(combat) or Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, @busy)

      family_name(character) != "明教" ->
        Helpers.render_to_player(conn, @deny)

      true ->
        combat2 = Combat.start_busy(combat, 1)
        character = %{character | meta: %{character.meta | combat: combat2}}

        conn
        |> Helpers.render_to_player(@enter)
        |> put_character(character)
        |> Helpers.move_to(@target)
    end
  end

  defp family_name(character) do
    case Map.get(character.meta || %{}, :family) do
      family when is_map(family) -> Map.get(family, :name)
      family when is_binary(family) -> family
      _ -> nil
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
