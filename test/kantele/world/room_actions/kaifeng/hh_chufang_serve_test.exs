defmodule Kantele.World.RoomActions.Kaifeng.HhChufang.ServeTest do
  @moduledoc """
  #59 kaifeng: d/kaifeng/hh_chufang.c::do_serve (厨房领饭)。

  LPC 原文逐条对齐：
  - 非红花会 -> 「红花弟子道：你又不是红花会的，走开。」
  - 背包已有 rice -> 「吃完了再拿，别浪费食物。」
  - 房间地上有 soup -> 同上拒绝（查房间地上，非背包）
  - ricewater > 0 -> 广播「红花弟子将热气腾腾的饭菜递到{npc}手中，笑道：你慢用。」
    + 发 kaifeng:rice 与 kaifeng:soup + ricewater -1
  - ricewater = 0 -> 广播「红花弟子对{npc}歉声道：嗨，吃的喝的都没了。」

  测试 seam：serve.ex 的 ricewater/2 与 room_soup?/2 优先读 conn.private
  注入键（:hh_chufang_ricewater / :hh_chufang_room_soup），未注入时落回
  真实房间 state / 物品判定。测试不依赖房间进程与 Items 缓存。
  """
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kalevala.Character
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Kaifeng.HhChufang.Serve

  @room "kaifeng:hh_chufang"

  defp rice_item do
    %Kalevala.World.Item.Instance{
      id: "inst-rice-1",
      item_id: "kaifeng:rice",
      item: %Kalevala.World.Item{id: "kaifeng:rice", name: "米饭", meta: %{aliases: ["rice"]}},
      meta: %{}
    }
  end

  defp meta(overrides) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %{qi: 200, jing: 200, neili: 100, max_neili: 100, max_qi: 200, max_jing: 200},
        Map.get(overrides, :vitals, %{})
      )

    combat = %{
      Combat.new()
      | busy: Map.get(overrides, :busy, 0),
        enemies: Map.get(overrides, :enemies, [])
    }

    family = Map.get(overrides, :family, nil)
    %PlayerMeta{vitals: vitals, stats: Stats.new(), combat: combat, temp: %{}, family: family}
  end

  defp conn_in(overrides \\ %{}) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    %Conn{
      character: %Character{
        id: "c1",
        name: "测试",
        description: "测试角色",
        room_id: @room,
        pid: self(),
        meta: meta(overrides),
        inventory: Map.get(overrides, :inventory, [])
      },
      private: %Private{
        room: %{id: @room, key: "r", zone_id: "z", actions: %{}},
        channel_changes: []
      },
      output: [],
      events: []
    }
  end

  defp texts(conn) do
    Enum.flat_map(conn.output, fn
      %Text{data: data} -> [data]
      _ -> []
    end)
  end

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.reverse()
    |> Enum.filter(&match?({:publish, _c, _e, _o, _f}, &1))
    |> Enum.map(fn {:publish, _channel, event, _opts, _err} -> event.data.text end)
  end

  defp params(verb, arg), do: %{verb: verb, trailing: arg, room_id: @room}

  describe "do_serve" do
    test "non-honghua family denied" do
      conn = conn_in(family: %{name: "少林派"})
      conn2 = Serve.run(conn, params("serve", ""))
      assert texts(conn2) == ["红花弟子道：你又不是红花会的，走开。\n"]
    end

    test "no family denied" do
      conn = conn_in()
      conn2 = Serve.run(conn, params("serve", ""))
      assert texts(conn2) == ["红花弟子道：你又不是红花会的，走开。\n"]
    end

    test "rice in bag denied" do
      conn = conn_in(family: %{name: "红花会"}, inventory: [rice_item()])
      conn2 = Serve.run(conn, params("serve", ""))
      assert texts(conn2) == ["吃完了再拿，别浪费食物。\n"]
    end

    test "soup on ground denied" do
      conn = conn_in(family: %{name: "红花会"})
      conn = %{conn | private: Map.put(conn.private, :hh_chufang_room_soup, true)}
      conn2 = Serve.run(conn, params("serve", ""))
      assert texts(conn2) == ["吃完了再拿，别浪费食物。\n"]
    end

    test "ricewater > 0 serves and broadcasts" do
      conn = conn_in(family: %{name: "红花会"})
      conn = %{conn | private: Map.put(conn.private, :hh_chufang_ricewater, 5)}
      conn2 = Serve.run(conn, params("serve", ""))

      assert Enum.any?(publishes(conn2), &String.contains?(&1, "热气腾腾的饭菜"))
      assert Enum.any?(publishes(conn2), &String.contains?(&1, "你慢用"))
    end

    test "ricewater = 0 sold out" do
      conn = conn_in(family: %{name: "红花会"})
      conn = %{conn | private: Map.put(conn.private, :hh_chufang_ricewater, 0)}
      conn2 = Serve.run(conn, params("serve", ""))

      assert Enum.any?(publishes(conn2), &String.contains?(&1, "都没了"))
    end
  end
end

