defmodule Kantele.World.RoomActions.GaibangTest do
  @moduledoc """
  #16 `gaibang.comments.txt` 补齐项的定向测试：

  - `gaibang:mishi do_think`（`think wall`）：门序、精消耗、clever 加成、技能提升、busy
  - `gaibang:undertre do_goto`（`goto <城市>`）：丐帮门控、空参、15 城双名映射、
    广播 + `trap/effect` 3 秒延时到达
  - 注册表 `RoomActionHandlers.lookup/2`
  """
  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Gaibang.Mishi.Think
  alias Kantele.World.RoomActions.Gaibang.Undertre.Goto

  @mishi "gaibang:mishi"
  @undertre "gaibang:undertre"

  defp conn_in(room_id, overrides \\ %{}) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %Vitals{qi: 1000, max_qi: 1000, jing: 500, max_jing: 500, neili: 100, max_neili: 100},
        Map.get(overrides, :vitals, %{})
      )

    stats =
      Map.merge(
        %{Stats.new() | int: 20, combat_exp: 100_000},
        Map.get(overrides, :stats, %{})
      )

    combat = %{Combat.new() | busy: Map.get(overrides, :busy, 0)}

    meta = %PlayerMeta{
      vitals: vitals,
      stats: stats,
      combat: combat,
      family: Map.get(overrides, :family),
      env: Map.get(overrides, :env, %{}),
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "c1",
        name: "测试",
        pid: self(),
        room_id: room_id,
        attributes: Map.get(overrides, :attributes, %{}),
        meta: meta
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "gaibang", actions: %{}},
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
    |> Enum.map(fn {:publish, channel, event, _opts, _err} -> {channel, event.data.text} end)
  end

  defp character_of(conn), do: conn.private.update_character || conn.character

  describe "注册表" do
    test "mishi do_think / undertle do_goto 均已注册" do
      assert RoomActionHandlers.lookup(@mishi, "do_think") == {:ok, {Think, :run}}
      assert RoomActionHandlers.lookup(@undertre, "do_goto") == {:ok, {Goto, :run}}
    end
  end

  describe "gaibang:mishi do_think" do
    test "非 wall 参数 → 你要参悟什么？" do
      assert Think.run(conn_in(@mishi), %{verb: "think", trailing: "book", room_id: @mishi})
             |> texts() == ["你要参悟什么？\n"]
    end

    test "is_busy → 你现在正忙着呢。" do
      assert Think.run(conn_in(@mishi, busy: 1), %{
               verb: "think",
               trailing: "wall",
               room_id: @mishi
             })
             |> texts() == ["你现在正忙着呢。\n"]
    end

    test "staff < 80 → 过于高深" do
      c = conn_in(@mishi, stats: %{Stats.new() | int: 20, skills: %{"staff" => 79}})

      assert Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi})
             |> texts() == ["你发现墙上所记载的杖法过于高深，自己无法领会到任何东西。\n"]
    end

    test "staff > 180 → 过于肤浅" do
      c = conn_in(@mishi, stats: %{Stats.new() | int: 20, skills: %{"staff" => 181}})

      assert Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi})
             |> texts() == ["你发现墙上所记载的杖法过于肤浅，自己无法领会到任何东西。\n"]
    end

    test "jing < 120 → 精神不济" do
      c =
        conn_in(@mishi,
          vitals: %{jing: 119},
          stats: %{Stats.new() | int: 20, skills: %{"staff" => 100}}
        )

      assert Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi})
             |> texts() == ["你现在精神不济，过于疲倦，还是先休息一会吧。\n"]
    end

    test "成功：耗精 50..109、staff +int(+clever 10)、广播 + 私有领悟文案" do
      c =
        conn_in(@mishi,
          stats: %{Stats.new() | int: 20, skills: %{"staff" => 100}, combat_exp: 1_000_000},
          attributes: %{"special_skills" => %{"clever" => true}}
        )

      result = Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi})

      assert texts(result) == ["你对「基本杖法」有了新的领悟。\n"]

      assert publishes(result) == [
               {"rooms:" <> @mishi, "\n{npc}聚精会神的参详墙上所记载的杖法，似有所悟。\n"}
             ]

      char = character_of(result)
      # LPC `receive_damage("jing", 50 + random(60))` → 扣 50..109，500 起剩 391..450
      assert char.meta.vitals.jing in 391..450
      assert char.meta.stats.skills["staff"] == 130
      assert char.meta.combat.busy in [0, 1]
    end

    test "无 clever 时加成仅为 int" do
      c =
        conn_in(@mishi,
          stats: %{Stats.new() | int: 20, skills: %{"staff" => 100}, combat_exp: 1_000_000}
        )

      char = Think.run(c, %{verb: "think", trailing: "wall", room_id: @mishi}) |> character_of()
      assert char.meta.stats.skills["staff"] == 120
    end
  end

  describe "gaibang:undertre do_goto" do
    test "非丐帮 → 恶臭止步" do
      c = conn_in(@undertre, family: %{name: "少林派"})

      assert Goto.run(c, %{verb: "goto", trailing: "luoyang", room_id: @undertre})
             |> texts() == ["\n你朝密道走去，突闻一股恶臭从洞内传出，使你连忙止步。\n"]
    end

    test "空参数 → 你要去哪里？" do
      c = conn_in(@undertre, family: %{name: "丐帮"})

      assert Goto.run(c, %{verb: "goto", trailing: "", room_id: @undertre})
             |> texts() == ["你要去哪里？\n"]
    end

    test "未知目的地 → 没有通向那个方向的密道。" do
      c = conn_in(@undertre, family: %{name: "丐帮"})

      assert Goto.run(c, %{verb: "goto", trailing: "wudang", room_id: @undertre})
             |> texts() == ["没有通向那个方向的密道。\n"]
    end

    test "中文名与拼音名均导向同一目标 + 广播 departure" do
      for arg <- ["洛阳", "luoyang"] do
        c = conn_in(@undertre, family: %{name: "丐帮"})
        result = Goto.run(c, %{verb: "goto", trailing: arg, room_id: @undertre})

        assert publishes(result) == [
                 {"rooms:" <> @undertre, "{npc}耸了耸肩，朝洛阳密道内走去。\n"}
               ]

        # 延时回调按 self() pid 下发 trap/effect，断言定向目标房间
        :ok = Goto.fire_arrival(self(), "luoyang:nantou")

        assert_receive %Event{
          topic: "trap/effect",
          data: %{
            effects: [
              {:text, "\n你在漆黑的密道中穿梭着，突然眼前一亮。\n\n"},
              {:force_move, "luoyang:nantou"}
            ]
          }
        }
      end
    end

    test "南阳对应 shaolin:ruzhou（LPC /d/shaolin/ruzhou）" do
      c = conn_in(@undertre, family: %{name: "丐帮"})
      result = Goto.run(c, %{verb: "goto", trailing: "nanyang", room_id: @undertre})

      assert publishes(result) == [
               {"rooms:" <> @undertre, "{npc}耸了耸肩，朝南阳密道内走去。\n"}
             ]

      :ok = Goto.fire_arrival(self(), "shaolin:ruzhou")

      assert_receive %Event{
        topic: "trap/effect",
        data: %{effects: [_, {:force_move, "shaolin:ruzhou"}]}
      }
    end
  end
end

