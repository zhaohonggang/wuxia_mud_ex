defmodule Kantele.World.GumuCommentsTest do
  @moduledoc """
  #27 `data/world/gumu.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kantele.Character.{Combat, InteractionFixtures, PlayerMeta, Stats, Vitals}
  alias Kantele.World.{ItemActionHandlers, RoomActionHandlers, Trap}
  alias Kantele.World.ItemActions.QuFeng
  alias Kantele.World.RoomActions.Gumu.{Hanshuitan, Mishi2, Taiyi2, Zhengting}
  alias Kantele.World.Trap.GumuShandongDive

  @block_msg "这么急的水，你想跳下去自杀呀？\n"

  defp char(opts) do
    meta = Keyword.get(opts, :meta, %PlayerMeta{})

    %Character{
      id: Keyword.get(opts, :id, "player:gumu"),
      name: Keyword.get(opts, :name, "测试玩家"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "gumu:zhengting"),
      attributes: Keyword.get(opts, :attributes, %{}),
      inventory: Keyword.get(opts, :inventory, []),
      meta: meta
    }
  end

  defp conn(character, opts \\ []) do
    built = build_conn(character)
    private = Map.merge(built.private, Keyword.get(opts, :private, %{}))
    %{built | private: private}
  end

  defp text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp vision(conn) do
    conn.private.channel_changes
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  test "寒水潭 qian tan 跳入密室，错误参数提示" do
    c = conn(char(room_id: "gumu:hanshuitan"))

    wrong = Hanshuitan.Qian.run(c, %{verb: "qian", trailing: "shui", room_id: "gumu:hanshuitan"})
    assert text(wrong) == "你要往哪里潜水？\n"

    ok = Hanshuitan.Qian.run(c, %{verb: "qian", trailing: "tan", room_id: "gumu:hanshuitan"})
    assert vision(ok) =~ "纵身一跃，跳入水摊之中"
    assert current(ok).room_id == "gumu:mishi1"
  end

  test "密室参悟 think wall：门序与玉女心经提升" do
    meta = %PlayerMeta{
      stats: %Stats{int: 20, skills: %{"force" => 50, "yunv-xinjing" => 200}},
      vitals: %Vitals{jing: 100, max_jing: 100, qi: 500, max_qi: 500},
      combat: Combat.new(),
      marks: %{"can_learn/yunv-xinjing/wall" => 1}
    }

    c = conn(char(room_id: "gumu:mishi2", meta: meta))
    params = %{verb: "think", trailing: "wall", room_id: "gumu:mishi2"}

    assert text(Mishi2.Think.run(c, %{params | trailing: "door"})) == "你要参悟什么？\n"

    success = Mishi2.Think.run(c, params)
    assert vision(success) =~ "聚精会神的参详墙上所记载的心法"
    assert text(success) == "你对「玉女心经」有了新的领悟。\n"
    assert current(success).meta.vitals.jing == 70
    assert current(success).meta.stats.skills["yunv-xinjing"] > 200

    no_mark = %{c | character: %{c.character | meta: %{meta | marks: %{}}}}
    assert text(Mishi2.Think.run(no_mark, params)) == "你研究了半天，却发现墙壁上的心法甚难领悟。\n"

    low_force = %{
      c
      | character: %{
          c.character
          | meta: %{meta | stats: %{meta.stats | skills: %{"force" => 29, "yunv-xinjing" => 200}}}
        }
    }

    assert text(Mishi2.Think.run(low_force, params)) == "你的内功修为不够，无法领悟墙上的心法。\n"
  end

  test "太乙池 swim：qi<40 拒绝，成功扣气并提升 jinyan-gong" do
    low = %PlayerMeta{vitals: %Vitals{qi: 39, max_qi: 500, jing: 100, max_jing: 100}}
    c = conn(char(room_id: "gumu:taiyi2", meta: low))
    assert text(Taiyi2.Swim.run(c, %{room_id: "gumu:taiyi2"})) == "你现在体力不支，没有力气游泳。\n"

    ok_meta = %PlayerMeta{
      stats: %Stats{skills: %{"jinyan-gong" => 10}},
      vitals: %Vitals{qi: 500, max_qi: 500, jing: 100, max_jing: 100},
      combat: Combat.new()
    }

    c2 = conn(char(room_id: "gumu:taiyi2", meta: ok_meta))
    result = Taiyi2.Swim.run(c2, %{room_id: "gumu:taiyi2"})
    assert vision(result) =~ "在太乙池中划了划水"
    assert current(result).meta.vitals.qi < 500
    assert current(result).meta.stats.skills["jinyan-gong"] > 10
  end

  test "寒玉床 sleep：忙碌 / 内力太低 / 无门派上限 / 有效提升" do
    meta = %PlayerMeta{
      stats: %{Stats.new() | skills: %{"force" => 150}},
      vitals: %Vitals{qi: 500, max_qi: 500, jing: 100, max_jing: 100, max_neili: 500},
      combat: Combat.new()
    }

    c = conn(char(meta: meta))
    params = %{room_id: "gumu:zhengting"}

    busy = %{
      c
      | character: %{c.character | meta: %{meta | combat: Combat.start_busy(Combat.new(), 2)}}
    }

    assert text(Zhengting.Sleep.run(busy, params)) =~ "内息未定"

    low = %{
      c
      | character: %{c.character | meta: %{meta | vitals: %{meta.vitals | max_neili: 100}}}
    }

    assert text(Zhengting.Sleep.run(low, params)) == "你现在的内力修为太低无法抵御寒玉床的寒气，去练练再来吧。\n"

    high_outsider = %{
      c
      | character: %{
          c.character
          | meta: %{
              meta
              | vitals: %{meta.vitals | max_neili: 2500},
                family: %{name: "少林派"}
            }
        }
    }

    assert text(Zhengting.Sleep.run(high_outsider, params)) ==
             "以你现在的内力修为再躺寒玉床已经没什么用了。\n"

    result = Zhengting.Sleep.run(c, params)
    assert vision(result) =~ "躺上了寒玉床"
    assert current(result).meta.vitals.max_neili >= 500
    assert current(result).meta.vitals.qi <= 500
  end

  test "山洞 valid_leave：非古墓派 westdown 被拦，古墓派放行并播报入水文案" do
    room = %{
      id: "gumu:shandong",
      exit_vetoes: [
        %{condition: "gumu_shandong_dive(me, dir)", direction: "westdown", message: @block_msg}
      ]
    }

    outsider = char(meta: %PlayerMeta{family: %{name: "丐帮"}})
    assert {:block, @block_msg, []} = Trap.dispatch(room, outsider, "westdown")
    assert {:allow, []} = Trap.dispatch(room, outsider, "out")

    guumu = char(meta: %PlayerMeta{family: %{name: "古墓派"}})
    assert {:allow, effects} = Trap.dispatch(room, guumu, "westdown")
    assert [{:vision, vision_text}] = effects
    assert vision_text =~ "纵身一跃，跳入水摊之中"
    assert {:allow, []} = GumuShandongDive.evaluate(guumu, "out")
  end

  test "墓门守卫与孙婆婆 guarder 配置" do
    assert {:ok, {Kantele.World.RoomActions.Gumu.Mumen.Move, :run}} =
             RoomActionHandlers.lookup("gumu:mumen", "do_move")

    world = Kantele.World.TestWorld.load()
    mumen = Enum.find(world.rooms, &(&1.id == "gumu:mumen"))
    assert mumen.behavior == "guarded_exit"
    assert "south" in mumen.behavior_config.guard_directions
    assert mumen.behavior_config.require_family in [true, "true"]

    sun = Enum.find(world.characters, &(&1.name == "孙婆婆"))
    assert sun.meta.guarder.family == "古墓派"

    assert {:deny, "对不起，不是我们古墓派的人不得入内！"} =
             Kantele.Npc.Guarder.permit_pass(%{
               my_family: "古墓派",
               guest_family: "丐帮",
               msgs: sun.meta.guarder.msgs
             })
  end

  test "蜂浆瓶 qufeng：已注册、门控与驱蜂命中" do
    assert {:ok, {QuFeng, :run}} = ItemActionHandlers.lookup("do_qufeng")

    target = %Character{
      id: "npc:bee_target",
      name: "敌人",
      pid: self(),
      room_id: "gumu:zhengting",
      attributes: %{},
      inventory: [],
      meta: %{
        stats: %Stats{skills: %{"qufeng" => 0, "force" => 100}},
        vitals: %Vitals{qi: 500, max_qi: 500, jing: 500, max_jing: 500},
        combat: Combat.new()
      }
    }

    ping = InteractionFixtures.item(id: "gumu:ping", name: "蜂浆瓶", meta: %{jian: 5})
    inst = InteractionFixtures.instance(id: "ping-1", item: ping)

    base =
      InteractionFixtures.player(id: "player:gumu", room_id: "gumu:zhengting", inventory: [inst])

    player = %{
      base
      | meta: %{
          base.meta
          | stats: %Stats{skills: %{"qufeng" => 100, "force" => 200}},
            combat: %{Combat.new() | enemies: [%{id: target.id}]}
        }
    }

    c =
      conn(player,
        private: %{
          qufeng_targets: [target],
          qufeng_rand: fn _n -> 1 end
        }
      )

    params = %{
      verb: "qufeng",
      trailing: "敌人",
      room_id: "gumu:zhengting",
      item: ping,
      instance: inst
    }

    assert text(QuFeng.run(c, %{params | trailing: ""})) == "你想驱蜂攻击谁？\n"
    assert text(QuFeng.run(c, %{params | trailing: "无人"})) == "这里没有这个人。\n"

    result = QuFeng.run(c, params)
    assert vision(result) =~ "拔开玉瓶塞"
    assert current(result).meta.vitals.jing < 500
    assert consumable_count(result) == 4
  end

  defp consumable_count(conn) do
    conn
    |> current()
    |> Map.get(:inventory)
    |> hd()
    |> Map.get(:meta)
    |> Map.get("jian")
  end

  test "其余已注册古墓房间动作" do
    assert {:ok, {Kantele.World.RoomActions.VisionMove, :run}} =
             RoomActionHandlers.lookup("gumu:taiyi1", "do_jump")

    assert {:ok, {Kantele.World.RoomActions.VisionMove, :run}} =
             RoomActionHandlers.lookup("gumu:taiyi2", "do_climb")

    assert {:ok, {Kantele.World.RoomActions.Gumu.Hanshuitan.Qian, :run}} =
             RoomActionHandlers.lookup("gumu:hanshuitan", "do_qian")

    assert {:ok, {Kantele.World.RoomActions.Gumu.Mishi2.Think, :run}} =
             RoomActionHandlers.lookup("gumu:mishi2", "do_think")

    assert {:ok, {Kantele.World.RoomActions.Gumu.Zhengting.Sleep, :run}} =
             RoomActionHandlers.lookup("gumu:zhengting", "do_sleep")
  end
end
