defmodule Kantele.NPC.BackGuidesTest do
  @moduledoc """
  A-5-i 定向测试：三名「带人返回」NPC 的 `ask_back()` 与朱熹买书静态回话。
  
  LPC 源：
  
  - `d/city/npc/tang.c::ask_back`
  - `kungfu/class/shenlong/pang.c::ask_back`
  - `d/gaochang/npc/waer.c::ask_back`
  - `d/city/npc/zhu.c::ask_buy`
  """

  use ExUnit.Case, async: false

  alias Kalevala.Event
  alias Kantele.Character.PlayerMeta
  alias Kantele.Communication
  alias Kantele.NPC.BackGuides
  alias Kantele.World.Loader

  @room "test:a5i_back_room"

  defp asker(opts \\ []) do
    %Kalevala.Character{
      id: "player-a5i-back",
      name: "测试玩家",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        family: Keyword.get(opts, :family),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp npc(name) do
    %Kalevala.Character{
      id: "npc-a5i-back",
      name: name,
      room_id: @room,
      meta: %Kantele.Character.NonPlayerMeta{}
    }
  end

  setup_all do
    case Communication.register("rooms:#{@room}", Kantele.RoomChannel, room_id: @room) do
      :ok -> :ok
      {:error, :already_registered} -> :ok
    end

    :ok
  end

  setup do
    opts = [character: %Kalevala.Character{id: "sub-a5i-back", room_id: @room}]
    :ok = Communication.subscribe("rooms:#{@room}", opts)
    on_exit(fn -> Communication.unsubscribe("rooms:#{@room}", opts) end)
    :ok
  end

  describe "UCL 接线" do
    test "唐楠/胖头陀/瓦耳拉齐挂 BackGuides" do
      expected = %{
        "唐楠" => "Kantele.NPC.BackGuides",
        "胖头陀" => "Kantele.NPC.BackGuides",
        "瓦耳拉齐" => "Kantele.NPC.BackGuides"
      }

      chars = Kantele.World.TestWorld.load().characters

      for {name, handler} <- expected do
        found = Enum.filter(chars, &(&1.name == name))
        assert found != [], "缺少 NPC #{name}"
        assert Enum.any?(found, &(&1.meta.ask_handler == handler)), "#{name} 未挂 #{handler}"
      end
    end

    test "朱熹买书为 LPC 静态回话" do
      zhus = Kantele.World.TestWorld.load().characters |> Enum.filter(&(&1.name == "朱熹"))
      assert zhus != []

      assert Enum.any?(zhus, fn zhu ->
               zhu.meta.inquiries
               |> Map.get("买书") == "我这可有不少读书人必读的书哟!"
             end)
    end
  end

  describe "ask_back" do
    test "唐楠：非大轮寺弟子被茫然拒绝" do
      player = asker()
      assert {:ok, :silent, ^player} = BackGuides.execute(player, npc("唐楠"), "金轮九转")
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "唐楠一脸茫然道：啥？刚才你说啥？")
      refute_receive %Event{topic: "character/teleport"}, 50
    end

    test "唐楠：大轮寺弟子传送到 city:xsmidao" do
      player = asker(family: %{name: "大轮寺"})

      assert {:ok, :silent, ^player} = BackGuides.execute(player, npc("唐楠"), "金轮九转")
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "就在柜台后面，您快跟我来吧")
      assert_receive %Event{topic: "character/teleport", data: %{room_id: "city:xsmidao"}}
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "就是这里，你一直走南就行了")
    end

    test "胖头陀：非神龙教弟子被冷看" do
      assert {:ok, :silent, _} = BackGuides.execute(asker(), npc("胖头陀"), "神龙飞天")
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "胖头陀冷冷的看了测试玩家一眼")
      refute_receive %Event{topic: "character/teleport"}, 50
    end

    test "胖头陀：神龙教弟子传送到 shenlong:kongdi" do
      player = asker(family: %{name: "神龙教"})

      assert {:ok, :silent, ^player} = BackGuides.execute(player, npc("胖头陀"), "神龙飞天")
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "我就送你回岛")
      assert_receive %Event{topic: "character/teleport", data: %{room_id: "shenlong:kongdi"}}
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "别乱转被毒死了")
    end

    test "瓦耳拉齐：首次放行人并落 marks/back" do
      assert {:ok, :silent, character} = BackGuides.execute(asker(), npc("瓦耳拉齐"), "回去")

      assert PlayerMeta.get_temp(character.meta, "marks/back") == 1
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "这次我送你回去")
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "在迷宫内兜了几个圈子")
      assert_receive %Event{topic: "character/teleport", data: %{room_id: "gaochang:entrance"}}
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "来到了高昌迷宫外")
    end

    test "瓦耳拉齐：marks/back 已置则拒绝" do
      player = asker(temp: %{"marks/back" => 1})

      assert {:ok, :silent, ^player} = BackGuides.execute(player, npc("瓦耳拉齐"), "回去")
      assert_receive {:room_message, msg}
      assert String.contains?(msg, "你是自作自受")
      refute_receive %Event{topic: "character/teleport"}, 50
    end
  end
end
