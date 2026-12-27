defmodule Kantele.World.RoomActions.Meizhuang.Neitang.Push do
  @moduledoc """
  `d/meizhuang/neitang.c` 的 `do_push`（`add_action("do_push", "push")`）。

  LPC 原文：

      int do_push(string arg)
      {
              object me=this_player();

              if( !arg || arg=="" ) {write("你想推什么？\\n");return 1;}

              if( arg=="eye" ) {
                      write("你使劲推了一下鹦鹉的眼睛，墙壁悄然旋开。\\n");
                      if((int)me->query_skill("force",1)>=100)
                      {write("顺着墙壁旋开的夹缝，你进到里面的密室。\\n");
                      me->move(__DIR__"mishi");
                       return 1;}
                      write("你试着推了一下鹦鹉的眼睛，但什么都没有发生。\\n");

                      me->add("jing",-10);
                      me->add("qi",-10);

                      return 1;
              }
      }

  ## 移植要点

  - `force >= 100` 入密室 `meizhuang:mishi`；否则扣 `jing` 10 与 `qi` 10
    （`Vitals.damage/3` 改当前值，不改上限），文案逐字保留。
  - `arg` 为空 → `write` + `return 1`（本人提示，不交给全局命令）；非 `eye`
    → LPC 隐含 `return 0` → `:not_handled`。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActions.Helpers

  @dest_room "meizhuang:mishi"
  @ask_what "你想推什么？\n"
  @opened "你使劲推了一下鹦鹉的眼睛，墙壁悄然旋开。\n"
  @enter "顺着墙壁旋开的夹缝，你进到里面的密室。\n"
  @failed "你试着推了一下鹦鹉的眼睛，但什么都没有发生。\n"

  @impl true
  def run(conn, %{trailing: arg}) do
    arg = String.trim(arg)

    cond do
      arg == "" ->
        Helpers.render_to_player(conn, @ask_what)

      arg == "eye" ->
        conn
        |> Helpers.render_to_player(@opened)
        |> push_eye(current(conn))

      true ->
        :not_handled
    end
  end

  defp push_eye(conn, character) do
    force = Stats.skill(Map.get(character.meta, :stats) || %{}, "force")

    if force >= 100 do
      conn
      |> Helpers.render_to_player(@enter)
      |> Helpers.move_to(@dest_room)
    else
      vitals =
        (Map.get(character.meta, :vitals) || Vitals.new())
        |> Vitals.damage(:jing, 10)
        |> Vitals.damage(:qi, 10)

      character = %{character | meta: %{character.meta | vitals: vitals}}
      Records.save(character)

      conn
      |> Helpers.render_to_player(@failed)
      |> put_character(character)
    end
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c
end
