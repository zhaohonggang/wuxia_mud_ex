defmodule Kantele.World.RoomActions.Death.Sky.MoveTest do
  @moduledoc """
  P2-B F3–F14 `d/death/sky/sky1.c`–`sky12.c::do_move`（verb enter/jump/move/tiao/up）定向测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Death.Sky.Move
  alias Kantele.World.RoomActions.Helpers

  @sky_rooms Enum.map(1..12, &"death:sky#{&1}")

  @ascend "\n{npc}顺着云梯轻轻一纵，身体便随着气流飘了上去……\n"
  @blocked_sky1 "只听天神一声暴喝：“这位少侠，请停步。”\n"
  @blocked_sky2 "只见天神身形一晃，剑如闪电，一剑凌空刺出，剑气纵横，挡住了去路。\n"
  @blocked_sky3 "只听天神说道：“这位少侠，你还是下来吧。”\n"
  @blocked_default "只见一个人影突然晃动，挡在你面前。\n"

  describe "注册与分派" do
    test "sky1–sky12 的 do_move 均注册到 Move" do
      for room_id <- @sky_rooms do
        assert RoomActionHandlers.lookup(room_id, "do_move") == {:ok, {Move, :run}}
      end
    end

    test "其它房间 / 非 yunti 参数 → :not_handled" do
      assert :not_handled = Move.run(conn("city:kedian", false), params("city:kedian", "yunti"))
      assert :not_handled = Move.run(conn("death:sky1", false), params("death:sky1", ""))
      assert :not_handled = Move.run(conn("death:sky1", false), params("death:sky1", "door"))
    end
  end

  describe "天神在场拦阻" do
    test "sky1 / sky3 含敬称" do
      assert output_text(Move.run(conn("death:sky1", true), params("death:sky1", "yunti"))) ==
               @blocked_sky1

      assert output_text(Move.run(conn("death:sky3", true), params("death:sky3", "yunti"))) ==
               @blocked_sky3
    end

    test "sky2 剑气拦路；sky4–sky12 统一人影晃动" do
      assert output_text(Move.run(conn("death:sky2", true), params("death:sky2", "yunti"))) ==
               @blocked_sky2

      for room_id <- Enum.map(4..12, &"death:sky#{&1}") do
        assert output_text(Move.run(conn(room_id, true), params(room_id, "yunti"))) ==
                 @blocked_default
      end
    end
  end

  describe "天神不在：逐层上升" do
    test "sky1–sky11 依次进入下一重天并播云梯 vision" do
      for n <- 1..11 do
        from = "death:sky#{n}"
        to = "death:sky#{n + 1}"
        result = Move.run(conn(from, false), params(from, "yunti"))

        assert Helpers.current(result).room_id == to
        assert vision_text(result) == @ascend
      end
    end

    test "sky12 进入 death:skylocal" do
      result = Move.run(conn("death:sky12", false), params("death:sky12", "yunti"))
      assert Helpers.current(result).room_id == "death:skylocal"
      assert vision_text(result) == @ascend
    end
  end

  describe "blocked_text/2" do
    test "按层级渲染拦阻文案" do
      assert Move.blocked_text(conn("death:sky1", true), "death:sky1") == @blocked_sky1
      assert Move.blocked_text(conn("death:sky9", true), "death:sky9") == @blocked_default
    end
  end

  defp conn(room_id, guard_present) do
    character = %Kalevala.Character{
      id: "player:death_sky_move_test",
      name: "少侠",
      pid: self(),
      room_id: room_id,
      attributes: %{"rank_info/respect" => "少侠"},
      meta: %PlayerMeta{},
      inventory: []
    }

    %Conn{
      character: character,
      private: Map.put(%Private{channel_changes: []}, :sky_guard_present, guard_present),
      output: []
    }
  end

  defp params(room_id, arg), do: %{verb: "up", trailing: arg, room_id: room_id}

  defp output_text(conn), do: Enum.map_join(conn.output, & &1.data)

  defp vision_text(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(fn
      {:publish, _chan, %{data: %{type: "vision"}}, _opts, _fun} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _chan, message, _opts, _fun} -> message.data.text end)
    |> Enum.join("")
  end
end
