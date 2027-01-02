defmodule Kantele.World.RoomActions.Death.Inn1.RedirectAskTest do
  @moduledoc """
  P2-B F2 `d/death/inn1.c::redirect_ask`（verb `ask`）定向测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Death.Inn1.RedirectAsk
  alias Kantele.World.RoomActions.Helpers

  @room_id "death:inn1"

  @msg_ask "你走上前去, 低声的向那个长得跟你一样的人询问回家的事.\n"
  @msg_room_1 "测试者往壁炉那走去, 和一群黑影般的人不知说了些什麽.\n"
  @msg_room_2 "一眨眼的功夫测试者竟然不见了.\n"
  @msg_collide "那人一句话也不说就往你这边撞过来, 你眼前一阵黑....\n"
  @msg_vision "你忽然发现前面多了一个人影，不过那人影又好像已经在那里\n很久了，只是你一直没发觉。\n"

  describe "注册与分派" do
    test "redirect_ask 已注册到 RedirectAsk" do
      assert RoomActionHandlers.lookup(@room_id, "redirect_ask") ==
               {:ok, {RedirectAsk, :run}}
    end

    test "其它房间 → :not_handled" do
      assert :not_handled =
               RedirectAsk.run(conn(), params("city:kedian", "player:inn1_test about 回家"))
    end

    test "无 about / 关键词不是回家 / 目标不是自己 → :not_handled" do
      assert :not_handled = RedirectAsk.run(conn(), params(@room_id, ""))
      assert :not_handled = RedirectAsk.run(conn(), params(@room_id, "player:inn1_test 回家"))
      assert :not_handled = RedirectAsk.run(conn(), params(@room_id, "player:inn1_test about 别的"))
      assert :not_handled = RedirectAsk.run(conn(), params(@room_id, "别人 about 回家"))
    end
  end

  describe "ask <自身 id> about 回家" do
    test "三步私聊 + 两条房间广播 + 还阳落 city:wumiao + 新人影 vision" do
      result = RedirectAsk.run(conn(ghost: true), params(@room_id, "inn1_test about 回家"))

      assert output_text(result) == @msg_ask <> @msg_collide
      assert vision_text(result) == @msg_room_1 <> @msg_room_2 <> @msg_vision

      character = Helpers.current(result)
      assert character.room_id == "city:wumiao"
      assert character.meta.damage[:ghost] == false
      assert character.meta.env[:ghost] == false
      assert character.meta.env[:startroom] == "city:wumiao"
      assert character.meta.vitals.qi == character.meta.vitals.max_qi
      assert character.meta.vitals.jing == character.meta.vitals.max_jing
      assert character.meta.vitals.neili == character.meta.vitals.max_neili
      assert character.meta.combat == Combat.new()
    end

    test "完整 player: 前缀 id 也可命中" do
      result = RedirectAsk.run(conn(), params(@room_id, "player:inn1_test about 回家"))
      assert output_text(result) == @msg_ask <> @msg_collide
    end
  end

  defp conn(opts \\ []) do
    ghost = Keyword.get(opts, :ghost, false)

    vitals = %Vitals{
      qi: 10,
      max_qi: 150,
      jing: 5,
      max_jing: 120,
      neili: 20,
      max_neili: 200,
      jingli: 0,
      max_jingli: 100
    }

    character = %Kalevala.Character{
      id: "player:inn1_test",
      name: "测试者",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{
        vitals: vitals,
        combat: %Combat{},
        damage: %{"ghost" => ghost},
        env: %{"ghost" => ghost}
      },
      inventory: []
    }

    %Conn{character: character, private: %Private{channel_changes: []}, output: []}
  end

  defp params(room_id, arg), do: %{verb: "ask", trailing: arg, room_id: room_id}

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
