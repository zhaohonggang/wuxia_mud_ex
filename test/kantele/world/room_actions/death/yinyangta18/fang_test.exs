defmodule Kantele.World.RoomActions.Death.Yinyangta18.FangTest do
  @moduledoc """
  P2-B F15 `d/death/yinyangta18.c::do_fang`（verb fang/put）定向测试。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.World.Item
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Death.Yinyangta18.Fang
  alias Kantele.World.RoomActions.Helpers

  @room_id "death:yinyangta18"

  @msg_busy "你现在正忙着呢。\n"
  @msg_present "朱雀已经现身了，还寻什么呀，赶快战斗吧！\n"
  @msg_slain "朱雀已经被宰了，你再怎么寻也是寻不到的！\n"
  @msg_wrong_arg "你必须放上至宝七色璎珞，才能招引神兽朱雀！\n"
  @msg_no_item "你身上没有至宝七色璎珞！\n"

  @vision_place "\n{npc}你小心翼翼的将至宝七色璎珞放到供奉台，开始目不转睛的寻找朱雀。\n"
  @vision_spawn "\n神兽朱雀受到至宝七色璎珞的招引，突然出现在供奉台，你顿时大喜！\n"

  setup_all do
    world = Kantele.World.TestWorld.load()
    item = Enum.find(world.items, &(&1.id == "death:qise"))
    if item, do: Kantele.World.Items.put(item.id, item)
    :ok
  end

  describe "注册与分派" do
    test "fang 与 put 均指向 do_fang → Fang" do
      assert RoomActionHandlers.lookup(@room_id, "do_fang") == {:ok, {Fang, :run}}
    end

    test "其它房间 → :not_handled" do
      assert :not_handled = Fang.run(conn(), params("city:kedian", "qise yingluo", "fang"))
    end
  end

  describe "五道 notify_fail 守门（按 LPC 顺序）" do
    test "busy 优先于一切" do
      c = conn(combat: %Combat{busy: 2}, zhuque_present: true, zhuque_state: 0)
      assert output_text(Fang.run(c, params(@room_id, "wrong", "put"))) == @msg_busy
    end

    test "朱雀已现身" do
      c = conn(zhuque_present: true)
      assert output_text(Fang.run(c, params(@room_id, "qise yingluo", "fang"))) == @msg_present
    end

    test "朱雀已被宰（room state zhuque=0）" do
      c = conn(zhuque_state: 0)
      assert output_text(Fang.run(c, params(@room_id, "qise yingluo", "fang"))) == @msg_slain
    end

    test "参数不是 qise yingluo" do
      assert output_text(Fang.run(conn(), params(@room_id, "something", "fang"))) ==
               @msg_wrong_arg
    end

    test "身上没有七色璎珞" do
      assert output_text(Fang.run(conn(item: nil), params(@room_id, "qise yingluo", "put"))) ==
               @msg_no_item
    end
  end

  describe "成功招引朱雀" do
    test "消耗七色璎珞，播两段 vision" do
      result = Fang.run(conn(), params(@room_id, "qise yingluo", "fang"))

      assert vision_text(result) == @vision_place <> @vision_spawn
      refute Helpers.carries?(Helpers.current(result), "qise yingluo")
      assert output_text(result) == ""
    end
  end

  describe "状态判定" do
    test "zhuque_available?/1 缺省为 true，显式 0 为 false" do
      assert Fang.zhuque_available?(conn())
      refute Fang.zhuque_available?(conn(zhuque_state: 0))
    end

    test "zhuque_present?/1 识别朱雀 NPC 在场" do
      chars = [%{id: "death:zhuque", name: "朱雀", meta: %{aliases: ["zhu que"]}}]
      assert Fang.zhuque_present?(conn(characters: chars))
      refute Fang.zhuque_present?(conn(characters: []))
    end
  end

  defp conn(opts \\ []) do
    combat = Keyword.get(opts, :combat, %Combat{})
    zhuque_present = Keyword.get(opts, :zhuque_present, false)
    zhuque_state = Keyword.get(opts, :zhuque_state, nil)
    characters = Keyword.get(opts, :characters, [])

    inventory =
      case Keyword.get(opts, :item, :yingluo) do
        nil ->
          []

        _ ->
          [
            %Item.Instance{
              id: "inst_yingluo",
              item_id: "death:qise",
              created_at: DateTime.utc_now()
            }
          ]
      end

    character = %Kalevala.Character{
      id: "player:yinyangta18_fang_test",
      name: "测试者",
      pid: self(),
      room_id: @room_id,
      meta: %PlayerMeta{combat: combat},
      inventory: inventory
    }

    private =
      %Private{channel_changes: []}
      |> Map.put(:zhuque_state, zhuque_state)
      |> Map.put(:room, %{
        id: @room_id,
        characters:
          if(zhuque_present,
            do: [%{name: "朱雀", meta: %{aliases: ["zhu que"]}}],
            else: characters
          )
      })

    %Conn{character: character, private: private, output: []}
  end

  defp params(room_id, arg, verb), do: %{verb: verb, trailing: arg, room_id: room_id}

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
