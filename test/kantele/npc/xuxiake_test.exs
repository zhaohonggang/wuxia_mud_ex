defmodule Kantele.NPC.XuxiakeTest do
  @moduledoc """
  A-5-i 定向测试：徐霞客 `ask_map()` 六分支与地图全集补全。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Communication
  alias Kantele.NPC.Xuxiake
  alias Kantele.World.Loader
  alias Kantele.World.MapData

  @room "test:a5i_map_room"

  defp asker(opts \\ []) do
    %Kalevala.Character{
      id: "player-a5i-map",
      name: "测试玩家",
      pid: self(),
      room_id: @room,
      meta: %PlayerMeta{
        stats: %Stats{
          int: 1000,
          potential: Keyword.get(opts, :potential, 0),
          score: Keyword.get(opts, :score, 0)
        },
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp npc do
    %Kalevala.Character{
      id: "npc-a5i-map",
      name: "徐霞客",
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
    opts = [character: %Kalevala.Character{id: "sub-a5i-map", room_id: @room}]
    :ok = Communication.subscribe("rooms:#{@room}", opts)
    on_exit(fn -> Communication.unsubscribe("rooms:#{@room}", opts) end)
    :ok
  end

  defp full_map(names_per_zone \\ 20) do
    zones = MapData.query_all_map_zone()

    zones
    |> Enum.with_index()
    |> Enum.reject(fn {_zone, index} -> index == 0 end)
    |> Enum.into(%{}, fn {zone, index} ->
      {zone, for(n <- 1..names_per_zone, do: "#{zone}-#{n}")}
    end)
  end

  describe "UCL 接线与门序" do
    test "徐霞客挂 Xuxiake" do
      chars = Kantele.World.TestWorld.load().characters |> Enum.filter(&(&1.name == "徐霞客"))
      assert chars != []
      assert Enum.any?(chars, &(&1.meta.ask_handler == "Kantele.NPC.Xuxiake"))
    end

    test "无 out_family / 已有全集 / 白纸地图册三道门" do
      assert {:error, "你身上带了地图册了么？"} = Xuxiake.execute(asker(), npc(), "map")

      assert {:error, "你的地图册已收录全集了，不如到处多走走吧。"} =
               Xuxiake.execute(asker(env: %{"out_family" => 1, "map_all" => 1}), npc(), "地图")

      assert {:error, "哦？你这本地图册还全是白纸呢。"} =
               Xuxiake.execute(asker(env: %{"out_family" => 1}), npc(), "map")
    end

    test "缺失区域 > 3：点名前三处未绘制区域" do
      map = %{"国内外" => ["京城"]}

      assert {:ok, :silent, _} =
               Xuxiake.execute(asker(env: %{"out_family" => 1, "map" => map}), npc(), "地图")

      assert_receive {:room_message, msg}
      assert String.contains?(msg, "地图还相当不全")
      assert String.contains?(msg, MapData.query_map_short(hd(MapData.query_all_map_zone())))
    end

    test "缺失区域 < 3 但记录 < 750：记载不祥" do
      assert {:ok, :silent, _} =
               Xuxiake.execute(
                 asker(env: %{"out_family" => 1, "map" => full_map(1)}),
                 npc(),
                 "map"
               )

      assert_receive {:room_message, msg}
      assert String.contains?(msg, "记载不祥")
    end
  end

  describe "补全全集" do
    test "缺失区域 < 3 且记录 ≥ 750：清 map、落 map_all、发潜能与阅历" do
      player = asker(env: %{"out_family" => 1, "map" => full_map(20)})

      assert {:ok, :silent, character} = Xuxiake.execute(player, npc(), "地图")

      assert character.meta.env["map_all"] == 1
      refute Map.has_key?(character.meta.env, "map")
      assert character.meta.stats.score == 5000
      assert character.meta.stats.potential > 0

      assert_receive {:room_message, msg}
      assert String.contains?(msg, "这就给你补全吧")

      assert_receive {:room_message, msg}
      assert String.contains?(msg, "获得了九万五千点潜能和五千点江湖阅历")
    end
  end
end
