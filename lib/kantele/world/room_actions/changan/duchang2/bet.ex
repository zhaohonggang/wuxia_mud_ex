defmodule Kantele.World.RoomActions.Changan.Duchang2.Bet do
  @moduledoc """
  `d/changan/duchang2.c` 的 `do_bet`（`add_action("do_bet", "bet")`）。

  LPC 原文：

      int do_bet(string arg)
      {
          object zj;
          if (! objectp(zj = present("zhuang jia", this_object())))
                  return notify_fail("庄家都没有，你要和谁赌？\n");
          if (! living(zj))
                  return notify_fail("你还是等庄家醒了再说吧！\n");
          return notify_fail("对不起，系统测试，目前停止营业！\n");
      }

  与 `changan:duchang`（`City.Bet` 真骰局）不同，本房是「停止营业」的旧赌场，
  只做庄家在场/存活判定后统一返回停业提示，不押注、不扣钱。
  """

  use Kantele.World.RoomAction

  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  @room_id "changan:duchang2"
  @no_dealer "庄家都没有，你要和谁赌？\n"
  @dead_dealer "你还是等庄家醒了再说吧！\n"
  @closed "对不起，系统测试，目前停止营业！\n"

  @impl true
  def run(conn, %{room_id: @room_id}) do
    cond do
      not dealer_present?(characters(conn)) ->
        Helpers.render_to_player(conn, @no_dealer)

      not dealer_alive?(characters(conn)) ->
        Helpers.render_to_player(conn, @dead_dealer)

      true ->
        Helpers.render_to_player(conn, @closed)
    end
  end

  def run(_conn, _params), do: :not_handled

  defp characters(conn), do: Room.characters_for_conn(conn) || []

  defp dealer_present?(characters) do
    Enum.any?(characters, &dealer?/1)
  end

  defp dealer_alive?(characters) do
    case Enum.find(characters, &dealer?/1) do
      nil -> false
      char -> not Map.get(Map.get(Map.get(char, :meta) || %{}, :combat) || %{}, :dead, false)
    end
  end

  defp dealer?(char) do
    name = to_string(Map.get(char, :name) || "")
    aliases = Map.get(Map.get(char, :meta) || %{}, :aliases) || []
    name == "庄家" or "zhuang jia" in Enum.map(List.wrap(aliases), &to_string/1)
  end
end
