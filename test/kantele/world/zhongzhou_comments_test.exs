defmodule Kantele.World.ZhongzhouCommentsTest do
  @moduledoc """
  #35 `data/world/zhongzhou.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, CombatEvent, EatCommand, PlayerMeta, Stats, Vitals}
  alias Kantele.Combat.Skill, as: CombatSkill
  alias Kantele.World.{Items, Loader, RoomActionHandlers, Trap}

  alias Kantele.World.RoomActions.Zhongzhou.{
    MiaojiaChufang,
    MiaojiaHouyuan,
    MiaojiaShufang
  }

  alias Kantele.World.Trap.ZhongzhouMiaojiaHouting

  defp player(opts \\ []) do
    %Character{
      id: "player:zhongzhou",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "zhongzhou:miaojia_chufang"),
      attributes: Keyword.get(opts, :attributes, %{}),
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        family: Keyword.get(opts, :family, nil),
        stats: Keyword.get(opts, :stats, Stats.new()),
        vitals: Keyword.get(opts, :vitals, Vitals.new()),
        combat: Keyword.get(opts, :combat, %Combat{}),
        marks: Keyword.get(opts, :marks, %{}),
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp conn(character, private \\ %{}) do
    base = build_conn(character)
    private = Enum.reduce(private, base.private, fn {k, v}, acc -> Map.put(acc, k, v) end)
    %{base | private: private}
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

  setup_all do
    world = Kantele.World.TestWorld.load()

    for id <- ["kaifeng:rice", "kaifeng:soup", "zhongzhou:jitui", "zhongzhou:jitui_bone"] do
      case Enum.find(world.items, &(&1.id == id)) do
        nil -> :ok
        item -> Items.put(id, item)
      end
    end

    %{world: world}
  end

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "zhongzhou:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "zhongzhou:#{key}"))
  defp character_by_name(world, name), do: Enum.find(world.characters, &(&1.name == name))

  defp character_by_name_in_zhongzhou(world, name) do
    Enum.find(world.characters, fn c ->
      c.name == name and
        String.starts_with?(
          to_string(Map.get(c.meta.combat_config || %{}, :spawn_room_id) || ""),
          "zhongzhou:"
        )
    end)
  end

  defp inst(id, item_id, meta \\ %{}) do
    %Instance{id: id, item_id: item_id, meta: meta, created_at: ~U[2026-10-18 00:00:00Z]}
  end

  defp stats(opts \\ []) do
    %Stats{
      int: Keyword.get(opts, :int, 20),
      combat_exp: Keyword.get(opts, :combat_exp, 1_000_000),
      potential: Keyword.get(opts, :potential, 1000),
      learned_points: Keyword.get(opts, :learned_points, 0),
      skills: Keyword.get(opts, :skills, %{})
    }
  end

  test "苗家厨房 do_serve：门派、背包米饭、房间汤、余量与发物", %{world: world} do
    chufang = room(world, "miaojia_chufang")
    assert chufang.actions["serve"] == "do_serve"

    assert {:ok, {MiaojiaChufang, :run}} =
             RoomActionHandlers.lookup("zhongzhou:miaojia_chufang", "do_serve")

    outsider = conn(player())

    assert text(
             MiaojiaChufang.run(outsider, %{verb: "serve", room_id: "zhongzhou:miaojia_chufang"})
           ) =~
             "厨师大眼一瞪，说道：你又不是苗家的，吃白食啊？"

    miao = %{name: "中原苗家"}
    carries_rice = conn(player(family: miao, inventory: [inst("r1", "kaifeng:rice")]))

    assert text(
             MiaojiaChufang.run(carries_rice, %{
               verb: "serve",
               room_id: "zhongzhou:miaojia_chufang"
             })
           ) =~
             "厨师眉头一皱，说道：吃完了再拿，别浪费食物。"

    soup_on_floor = conn(player(family: miao), %{miaojia_chufang_room_soup: true})

    assert text(
             MiaojiaChufang.run(soup_on_floor, %{
               verb: "serve",
               room_id: "zhongzhou:miaojia_chufang"
             })
           ) =~
             "厨师眉头一皱，说道：吃完了再拿，别浪费食物。"

    normal = conn(player(family: miao), %{miaojia_chufang_ricewater: 5})
    result = MiaojiaChufang.run(normal, %{verb: "serve", room_id: "zhongzhou:miaojia_chufang"})
    assert vision(result) =~ "厨师将热气腾腾的饭菜递到{npc}手中，笑道：你慢用。"
    assert Enum.map(current(result).inventory, & &1.item_id) == ["kaifeng:soup", "kaifeng:rice"]

    sold_out = conn(player(family: miao), %{miaojia_chufang_ricewater: 0})

    assert vision(
             MiaojiaChufang.run(sold_out, %{verb: "serve", room_id: "zhongzhou:miaojia_chufang"})
           ) =~
             "厨师对{npc}歉声道：嗨，吃的喝的都没了。"
  end

  test "苗家后厅 valid_leave：外人 north/south 被苗人凤拦阻", %{world: world} do
    houting = room(world, "miaojia_houting")
    conditions = Enum.map(houting.exit_vetoes, &Map.get(&1, :condition))
    assert Enum.any?(conditions, &String.contains?(&1, "zhongzhou_miaojia_houting(me, dir)"))

    miao = character_by_name(world, "苗人凤")

    room_with_guard = %{
      id: "zhongzhou:miaojia_houting",
      characters: %{"miao" => %{name: miao.name, aliases: ["miao renfeng", "miao", "renfeng"]}}
    }

    outsider = player()

    assert {:block, "苗人凤眉头微微一皱，喝道：阁下未免太过放肆，是瞧不起苗某人吗？\n", []} =
             ZhongzhouMiaojiaHouting.evaluate(outsider, "north", room_with_guard)

    assert {:block, _, []} = ZhongzhouMiaojiaHouting.evaluate(outsider, "south", room_with_guard)
    assert {:allow, []} = ZhongzhouMiaojiaHouting.evaluate(outsider, "west", room_with_guard)

    assert {:allow, []} =
             ZhongzhouMiaojiaHouting.evaluate(outsider, "north", %{
               room_with_guard
               | characters: %{}
             })

    insider = player(family: %{name: "中原苗家"})
    assert {:allow, []} = ZhongzhouMiaojiaHouting.evaluate(insider, "north", room_with_guard)

    vetoes = [
      %{condition: "zhongzhou_miaojia_houting(me, dir)", direction: "north"},
      %{condition: "zhongzhou_miaojia_houting(me, dir)", direction: "south"}
    ]

    assert {:block, _, []} =
             Trap.dispatch(
               %{exit_vetoes: vetoes, characters: room_with_guard.characters},
               outsider,
               "south"
             )

    assert {:allow, []} =
             Trap.dispatch(
               %{exit_vetoes: vetoes, characters: room_with_guard.characters},
               outsider,
               "west"
             )
  end

  test "苗家大门 guarded_exit 与锺兆文 guarder 配置落地", %{world: world} do
    men = room(world, "miaojia_men")
    assert men.behavior == "guarded_exit"
    assert men.behavior_config.guard_npc == "zhong zhaowen"
    assert men.behavior_config.guard_directions == ["east"]
    assert men.behavior_config.permit_module == "Kantele.Npc.Guarder"

    wen = character_by_name(world, "锺兆文")
    assert wen.meta.guarder.family == "中原苗家"
    assert wen.meta.guarder.msgs.refuse_other =~ "什么人？居然连苗大侠的府邸都敢乱闯！"
    assert wen.meta.guarder.msgs.refuse_carry =~ "你背上背负的是什么人？"
    assert [_coagent] = wen.meta.coagents
  end

  test "苗家后院 do_think(jiashan)：门序与内功提升", %{world: world} do
    houyuan = room(world, "miaojia_houyuan")
    assert houyuan.actions["think"] == "do_think"

    assert {:ok, {MiaojiaHouyuan, :run}} =
             RoomActionHandlers.lookup("zhongzhou:miaojia_houyuan", "do_think")

    run = fn c, arg ->
      MiaojiaHouyuan.run(c, %{verb: "think", trailing: arg, room_id: "zhongzhou:miaojia_houyuan"})
    end

    base = player(stats: stats(skills: %{"miaojia-neigong" => 120}))
    assert text(run.(conn(base), "wall")) =~ "你要参悟什么？"

    assert text(run.(conn(%{base | meta: %{base.meta | combat: %Combat{busy: 1}}}), "jiashan")) =~
             "你现在正忙着呢。"

    assert text(run.(conn(player()), "jiashan")) =~ "你发现假山上所记载的东西与自己所学毫无干系"

    assert text(run.(conn(player(stats: stats(skills: %{"miaojia-neigong" => 50}))), "jiashan")) =~
             "过于深奥"

    assert text(run.(conn(player(stats: stats(skills: %{"miaojia-neigong" => 200}))), "jiashan")) =~
             "过于肤浅"

    assert text(
             run.(
               conn(player(stats: stats(combat_exp: 0, skills: %{"miaojia-neigong" => 120}))),
               "jiashan"
             )
           ) =~
             "可能是实战经验不足的缘故"

    assert text(run.(conn(%{base | meta: %{base.meta | vitals: %Vitals{jing: 40}}}), "jiashan")) =~
             "你现在精神不济"

    result = run.(conn(base), "jiashan")
    assert vision(result) =~ "\n{npc}聚精会神的参详假山上所记载的心法，似有所悟。"
    assert text(result) =~ "你对「苗家内功」有了新的领悟。"
    assert current(result).meta.vitals.jing == Vitals.new().jing - 60
    assert current(result).meta.stats.skills["miaojia-neigong"] > 120
  end

  test "苗家书房 do_think(tu) 与 do_canwu(wall/shu)：潜能与云中探爪", %{world: world} do
    shufang = room(world, "miaojia_shufang")
    assert shufang.actions["think"] == "do_think"
    assert shufang.actions["canwu"] == "do_canwu"

    assert {:ok, {MiaojiaShufang, :run}} =
             RoomActionHandlers.lookup("zhongzhou:miaojia_shufang", "do_canwu")

    think = fn c, arg ->
      MiaojiaShufang.run(c, %{verb: "think", trailing: arg, room_id: "zhongzhou:miaojia_shufang"})
    end

    canwu = fn c, arg, roll ->
      MiaojiaShufang.run(conn(c, %{miaojia_shufang_roll: roll}), %{
        verb: "canwu",
        trailing: arg,
        room_id: "zhongzhou:miaojia_shufang"
      })
    end

    assert text(think.(conn(player()), "wall")) =~ "你要干什么？"
    tu_player = player(stats: stats(skills: %{"strike" => 40, "chongtian-zhang" => 40}))

    assert text(think.(conn(tu_player), "tu")) =~
             "你对「基本掌法」和「白鹤冲天掌」有了新的领悟。"

    assert vision(think.(conn(tu_player), "tu")) =~
             "\n{npc}聚精会神的参详图中所记载的掌法，似有所悟。"

    assert text(canwu.(player(), "book", 1)) =~ "你要参悟什么？"
    p130 = player(stats: stats(skills: %{"panlong-zhao" => 140}))
    assert text(canwu.(p130, "shu", 1)) =~ "你对越空盘龙爪有了更深的理解"
    refute CombatSkill.mark?(current(canwu.(p130, "shu", 1)), "can_perform/panlong-zhao/tan")

    learned = canwu.(p130, "wall", 18)
    assert vision(learned) =~ "{npc}仔细翻看案台上的诸多书籍，阅读其中每个细节。"
    assert text(learned) =~ "你学会了「云中探爪」。"
    assert CombatSkill.mark?(current(learned), "can_perform/panlong-zhao/tan")
    assert current(learned).meta.stats.learned_points == 10
    assert text(canwu.(current(learned), "shu", 1)) =~ "已经没什么东西值得研究了"

    no_potential = player(stats: stats(potential: 5, skills: %{"panlong-zhao" => 140}))
    assert text(canwu.(no_potential, "wall", 1)) =~ "你的潜能不够了，参悟不出什么。"
  end

  test "周松天 unconcious/die 与商人 NPC/货物落地", %{world: world} do
    zhou = character_by_name(world, "周松天")
    assert zhou.meta.unconcious == "die"
    assert zhou.meta.death_msg == "\\n{npc}死了。\\n"
    assert CombatEvent.death_broadcast(zhou) == "\n周松天死了。\n"
    assert zhou.meta.init.add_actions == ["list", "buy", "sell", "value"]

    smith = character_by_name_in_zhongzhou(world, "铁匠")
    assert smith != nil
    assert smith.meta.title == "甲胄店老板"
    assert length(smith.meta.goods) == 3

    wu = character_by_name_in_zhongzhou(world, "巫攀冰")
    assert wu != nil

    assert %Kalevala.Brain{
             root: %Kalevala.Brain.Sequence{
               nodes: [
                 %Kalevala.Brain.ConditionalSelector{
                   nodes: [
                     %Kalevala.Brain.Condition{
                       type: Kantele.Brain.Conditions.ChatChance,
                       data: %{chance: 5}
                     },
                     %Kalevala.Brain.Action{
                       type: Kantele.Character.ChatAction,
                       data: %{lines: chat_lines}
                     }
                   ]
                 }
                 | _
               ]
             }
           } = wu.brain

    assert length(chat_lines) == 3
    assert Enum.count(wu.meta.carry, &(&1 == "clone_lib:mbook1")) == 5
    assert Enum.count(wu.meta.carry, &(&1 == "clone_lib:mbook2")) == 5

    yao = character_by_name_in_zhongzhou(world, "姚德忠")
    assert yao != nil

    assert yao.meta.init.add_actions == [
             "check",
             "chazhang",
             "convert",
             "duihuan",
             "deposit",
             "cun",
             "withdraw",
             "qu"
           ]

    zhao = character_by_name_in_zhongzhou(world, "赵德言")
    assert zhao != nil
    assert length(zhao.meta.goods) == 4
  end

  test "静态食物余量、finish_eat 骨头变身与武器 rigidity", %{world: world} do
    assert item(world, "baozi").meta.food_remaining == 3
    jitui = item(world, "jitui")
    assert jitui.meta.food_remaining == 4
    assert jitui.meta.finish_eat_to == "zhongzhou:jitui_bone"
    bone = item(world, "jitui_bone")
    assert bone.name == "啃得精光的鸡腿骨头"
    assert bone.meta.weight == 150

    for key <- ~w(kusang lingpai zhaohun) do
      assert item(world, key).meta.rigidity == 100
    end

    # LPC jitui.c::finish_eat()：最后一口后同一实例变为骨头
    last_bite = inst("jitui-1", "zhongzhou:jitui", %{"food_remaining" => 1})
    p = player(inventory: [last_bite], vitals: %{Vitals.new() | food: 0})
    result = EatCommand.run(conn(p), %{"item_name" => "炸鸡腿"})
    assert [left] = current(result).inventory
    assert left.id == "jitui-1"
    assert left.item_id == "zhongzhou:jitui_bone"
  end
end
