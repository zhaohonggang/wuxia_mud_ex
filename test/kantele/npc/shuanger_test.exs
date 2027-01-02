defmodule Kantele.NPC.ShuangerTest do
  @moduledoc """
  A-5-i 定向测试：双儿 `ask_go()`（LPC `d/beijing/npc/shuanger.c:57-95`）。
  """

  use ExUnit.Case, async: false

  alias Kalevala.Event
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.NPC.Shuanger
  alias Kantele.World.Loader

  @room "test:a5i_shuanger"
  @keyword "你愿不愿意跟我走"

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-a5i-shuanger"),
      name: Keyword.get(opts, :name, "韦小宝"),
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        stats: %Stats{weiwang: Keyword.get(opts, :weiwang, 70)}
      }
    }
  end

  defp npc(opts \\ []) do
    %Kalevala.Character{
      id: "npc-a5i-shuanger",
      name: "双儿",
      pid: Keyword.get(opts, :pid),
      room_id: @room,
      description: "她是一个十分清秀的少女。",
      meta: %NonPlayerMeta{
        aliases: ["shuang er", "shuang", "er"],
        env: Keyword.get(opts, :env, %{})
      }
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
    opts = [character: %Kalevala.Character{id: "sub-a5i-shuanger", room_id: @room}]
    :ok = Communication.subscribe("rooms:#{@room}", opts)
    on_exit(fn -> Communication.unsubscribe("rooms:#{@room}", opts) end)
    :ok
  end

  defp assert_room(text) do
    assert_receive {:room_message, msg}
    assert String.contains?(msg, text)
  end

  test "UCL 接线：双儿挂 Shuanger" do
    shuang = Kantele.World.TestWorld.load().characters |> Enum.filter(&(&1.name == "双儿"))
    assert shuang != []
    assert Enum.any?(shuang, &(&1.meta.ask_handler == "Kantele.NPC.Shuanger"))
  end

  test "已跟随当前玩家：当然愿意啦" do
    player = player()
    owned = npc(env: %{"shuang_er_host_id" => player.id})

    assert {:ok, :silent, ^player} = Shuanger.execute(player, owned, @keyword)
    assert_room("当然愿意啦,我都听你的。")
  end

  test "已被别人领走：不行的,我得听我主人的" do
    player = player()
    owned = npc(env: %{"shuang_er_host_id" => "someone-else"})

    assert {:ok, :silent, ^player} = Shuanger.execute(player, owned, @keyword)
    assert_room("不行的,我得听我主人的。")
  end

  test "威望不足：夫人没有同意" do
    player = player(weiwang: 69)

    assert {:ok, :silent, ^player} = Shuanger.execute(player, npc(), @keyword)
    assert_room("不行的,夫人没有同意。")
  end

  test "威望达标：私发两行 + nod + 跟随事件 + 改名事件" do
    player = player()
    follow_npc = npc(pid: self())

    assert {:ok, :silent, ^player} = Shuanger.execute(player, follow_npc, @keyword)

    assert_receive {:room_message, msg}
    assert String.contains?(msg, "夫人待我恩重如山")

    assert_receive {:room_message, msg}
    assert String.contains?(msg, "夫人要我服侍主人")

    assert_receive {:room_message, msg}
    assert String.contains?(msg, "双儿点了点头。")

    assert_receive %Event{topic: "follow/set-leader"} = leader_event
    assert leader_event.data.leader.id == player.id

    assert_receive %Event{topic: "follow/register"} = register_event
    assert register_event.data.follower.name == "韦小宝的丫环双儿"

    assert_receive %Event{topic: "npc/rename"} = rename_event
    assert rename_event.data.name == "韦小宝的丫环双儿"
    assert rename_event.data.host_id == player.id
    assert rename_event.data.alias == "player-a5i-shuanger's shuang er"
  end

  test "别名中的 host id 也会被识别（无 env 标记时）" do
    player = player(id: "host-x")
    owned = %{npc() | meta: %{npc().meta | env: %{}, aliases: ["host-x's shuang er"]}}

    assert {:ok, :silent, ^player} = Shuanger.execute(player, owned, @keyword)
    assert_room("当然愿意啦,我都听你的。")
  end
end
