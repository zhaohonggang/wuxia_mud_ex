defmodule Kantele.World.GuiyunCommentsTest do
  @moduledoc """
  #37 `data/world/guiyun.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, CombatChat, PlayerMeta, Stats, Vitals}

  alias Kantele.World.{
    Items,
    Loader,
    RoomActionHandlers,
    Trap
  }

  alias Kantele.World.InquiryHandlers.GuiyunAskMe
  alias Kantele.World.RoomActions.Guiyun.{Boat, Chufang, Qianyuan}
  alias Kantele.World.RoomActions.Vehicle.Trigger
  alias Kantele.World.Trap.GuiyunGuards

  defp player(opts) do
    %Character{
      id: "player:guiyun",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "guiyun:damen"),
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        stats: Keyword.get(opts, :stats, Stats.new()),
        vitals: Keyword.get(opts, :vitals, Vitals.new()),
        combat: Keyword.get(opts, :combat, %Combat{}),
        env: Keyword.get(opts, :env, %{}),
        temp: Keyword.get(opts, :temp, %{}),
        family: Keyword.get(opts, :family, nil)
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

    for id <- ~w(guiyun:zongzi guiyun:xin wudang:xiangcha) do
      case Enum.find(world.items, &(&1.id == id)) do
        nil -> :ok
        item -> Items.put(id, item)
      end
    end

    %{world: world}
  end

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "guiyun:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "guiyun:#{key}"))

  defp npc(world, name) do
    Enum.find(world.characters, fn c ->
      c.name == name and
        String.starts_with?(
          to_string(Map.get(c.meta.combat_config || %{}, :spawn_room_id) || ""),
          "guiyun:"
        )
    end)
  end

  defp inst(id, item_id, meta \\ %{}) do
    %Instance{id: id, item_id: item_id, meta: meta, created_at: ~U[2026-10-18 00:00:00Z]}
  end

  @rjinbing_text "战船在一阵阵喊杀声中撞上了另一艘大船。\n"

  defp taohua_family, do: %{name: "桃花岛"}

  test "大门/花厅/花园 valid_leave 门派、性别、家丁与书信标记", %{world: world} do
    damen = room(world, "damen")
    huating = room(world, "huating")
    huayuan = room(world, "huayuan")

    assert Enum.any?(
             damen.exit_vetoes,
             &String.contains?(Map.get(&1, :condition) || "", "guiyun_damen_guard(")
           )

    assert Enum.any?(
             huating.exit_vetoes,
             &String.contains?(Map.get(&1, :condition) || "", "guiyun_huating_guard(")
           )

    assert Enum.any?(
             huayuan.exit_vetoes,
             &String.contains?(Map.get(&1, :condition) || "", "guiyun_huayuan_guard(")
           )

    outsider = player(env: %{"gender" => "男性"})
    guard_room = %{id: "guiyun:damen", characters: [%{name: "家丁", aliases: ["jia ding"]}]}

    assert {:block, "家丁做了个揖，说道：尊驾与敝庄素无往来，庄主不见外客，还是请回吧。\n", []} =
             GuiyunGuards.damen(outsider, "in", guard_room)

    assert {:allow, []} =
             GuiyunGuards.damen(outsider, "in", %{id: "guiyun:damen", characters: []})

    assert {:allow, []} = GuiyunGuards.damen(player(family: taohua_family()), "in", guard_room)

    assert {:allow, []} =
             GuiyunGuards.damen(player(temp: %{"marks/guiyun" => 1}), "in", guard_room)

    assert {:block, _, []} =
             Trap.dispatch(
               Map.put(damen, :characters, [%{name: "家丁", aliases: ["jia ding"]}]),
               outsider,
               "in"
             )

    assert {:block, "归云庄不留外客，你不能住在这里！\n", []} = GuiyunGuards.huating(outsider, "east")
    assert {:block, "归云庄不留外客，你不能住在这里！\n", []} = GuiyunGuards.huating(outsider, "west")

    assert {:block, "男女有别，请到对面住！\n", []} =
             GuiyunGuards.huating(
               player(env: %{"gender" => "女性"}, family: taohua_family()),
               "east"
             )

    assert {:block, "男女有别，请到对面住！\n", []} =
             GuiyunGuards.huating(
               player(env: %{"gender" => "男性"}, family: taohua_family()),
               "west"
             )

    assert {:allow, []} =
             GuiyunGuards.huating(
               player(env: %{"gender" => "男性"}, family: taohua_family()),
               "east"
             )

    assert {:allow, []} =
             GuiyunGuards.huating(
               player(env: %{"gender" => "女性"}, family: taohua_family()),
               "west"
             )

    assert {:block, _, []} = Trap.dispatch(huating, outsider, "east")

    assert {:block, "归云庄不留外客，你不能往那里走！\n", []} = GuiyunGuards.huayuan(outsider, "east")
    assert {:allow, []} = GuiyunGuards.huayuan(player(family: taohua_family()), "east")
    assert {:block, _, []} = Trap.dispatch(huayuan, outsider, "east")
  end

  test "厨房 do_serve 门派/持物/余量门控与发粽子香茶" do
    assert RoomActionHandlers.registered?("guiyun:chufang", "do_serve")

    outsider = conn(player(room_id: "guiyun:chufang"))

    assert text(Chufang.run(outsider, %{verb: "serve", room_id: "guiyun:chufang"})) ==
             "厨娘道：你不是桃花岛弟子，不能拿取食物。\n"

    has_zongzi =
      conn(
        player(
          room_id: "guiyun:chufang",
          family: taohua_family(),
          inventory: [inst("z1", "guiyun:zongzi")]
        )
      )

    assert text(Chufang.run(has_zongzi, %{verb: "serve", room_id: "guiyun:chufang"})) ==
             "厨娘道：吃完了再拿，别浪费食物。\n"

    has_tea =
      conn(
        player(
          room_id: "guiyun:chufang",
          family: taohua_family(),
          inventory: [inst("t1", "wudang:xiangcha")]
        )
      )

    assert text(Chufang.run(has_tea, %{verb: "serve", room_id: "guiyun:chufang"})) ==
             "厨娘道：吃完了再拿，别浪费食物。\n"

    ok =
      Chufang.run(conn(player(room_id: "guiyun:chufang", family: taohua_family())), %{
        verb: "serve",
        room_id: "guiyun:chufang"
      })

    assert vision(ok) =~ "厨娘连声答应，递给{npc}一杯香茶和一个粽子。\n"
    assert Enum.map(current(ok).inventory, & &1.item_id) == ~w(wudang:xiangcha guiyun:zongzi)

    sold_out =
      Chufang.run(
        conn(player(room_id: "guiyun:chufang", family: taohua_family()), %{
          guiyun_chufang_ricewater: 0
        }),
        %{verb: "serve", room_id: "guiyun:chufang"}
      )

    assert vision(sold_out) =~ "厨娘对{npc}歉声道：嗨，吃的喝的都没了。\n"
  end

  test "前院骑白雕 do_ride 门派/占用/目的地与落岛延时" do
    assert RoomActionHandlers.registered?("guiyun:qianyuan", "do_ride")
    params = %{verb: "ride", room_id: "guiyun:qianyuan"}

    assert text(
             Qianyuan.run(
               conn(player(room_id: "guiyun:qianyuan")),
               Map.put(params, :trailing, "ma")
             )
           ) ==
             "你要骑什么？\n"

    taken =
      Qianyuan.run(
        conn(player(room_id: "guiyun:qianyuan", family: taohua_family()), %{
          guiyun_qianyuan_sb_ride: 1
        }),
        Map.put(params, :trailing, "diao")
      )

    assert text(taken) == "现在白雕已经被人骑走了，等会儿再来吧。\n"

    rejected =
      Qianyuan.run(conn(player(room_id: "guiyun:qianyuan")), Map.put(params, :trailing, "diao"))

    assert vision(rejected) =~ "结果{npc}摔了个鼻青脸肿"

    flying =
      Qianyuan.run(
        conn(player(room_id: "guiyun:qianyuan", family: taohua_family())),
        Map.put(params, :trailing, "diao")
      )

    assert vision(flying) =~ "突然展翅高飞"
    assert current(flying).room_id == "taohua:lantian"
    assert text(flying) =~ "你不断地飞呀飞，万水千山身下飘过"

    # taohua() 延时回调下发落岛文案与强制移动
    parent = self()
    Qianyuan.fire_taohua(parent)
    assert_received %Kalevala.Event{topic: "trap/effect", data: %{effects: effects}}
    assert {:text, "\n你终于飞到了桃花岛，白雕落了下来。\n\n"} in effects
    assert {:force_move, "taohua:damen"} in effects
  end

  test "码头/太湖 yell/cross/shang 分支与渡船配置" do
    assert RoomActionHandlers.registered?("guiyun:matou", "do_shang")
    assert RoomActionHandlers.registered?("guiyun:taihu", "do_cross")
    assert Trigger.config("guiyun:taihu").dest == "guiyun:matou"
    assert Trigger.config("guiyun:matou").dest == "guiyun:taihu"

    assert Boat.run(conn(player(room_id: "guiyun:matou")), %{
             verb: "yell",
             trailing: "",
             room_id: "guiyun:matou"
           }) ==
             :not_handled

    yelled =
      Boat.run(
        conn(
          player(
            room_id: "guiyun:matou",
            env: %{age_modify: 20},
            vitals: %{Vitals.new() | neili: 600}
          )
        ),
        %{verb: "yell", trailing: "boat", room_id: "guiyun:matou"}
      )

    assert vision(yelled) =~ "{npc}吸了口气，一声“船家”"

    echo =
      Boat.run(conn(player(room_id: "guiyun:taihu")), %{
        verb: "yell",
        trailing: "help",
        room_id: "guiyun:taihu"
      })

    assert vision(echo) =~ "湖面上远远传来一阵回声：“help~~~~~~”"

    low_dodge =
      Boat.run(conn(player(room_id: "guiyun:matou")), %{verb: "cross", room_id: "guiyun:matou"})

    assert text(low_dodge) in [
             "你觉得湖面太宽，没有十足的把握跃过去。\n",
             "你看着浩瀚的太湖，心里不禁打了个突，没敢乱来。\n"
           ]

    low_neili =
      Boat.run(
        conn(
          player(
            room_id: "guiyun:matou",
            stats: %{Stats.new() | skills: %{"dodge" => 120}},
            vitals: %{Vitals.new() | neili: 50}
          )
        ),
        %{verb: "cross", room_id: "guiyun:matou"}
      )

    assert text(low_neili) == "你的内力不够，还是休息一下再说吧。\n"

    crossed =
      Boat.run(
        conn(
          player(
            room_id: "guiyun:matou",
            stats: %{Stats.new() | skills: %{"dodge" => 120}},
            vitals: %{Vitals.new() | neili: 200}
          )
        ),
        %{verb: "cross", room_id: "guiyun:matou"}
      )

    assert vision(crossed) =~ "{npc}身形一晃，已然跃进太湖，只见{npc}脚踏清波，渐渐远去。"
    assert text(crossed) =~ "你顺利的到达了彼岸！"
    assert current(crossed).room_id == "guiyun:taihu"
    assert current(crossed).meta.vitals.neili == 150

    wrong =
      Boat.run(conn(player(room_id: "guiyun:matou")), %{
        verb: "shang",
        trailing: "chuan",
        room_id: "guiyun:matou"
      })

    assert text(wrong) == "你要 enter 哪儿？\n"

    boarded =
      Boat.run(conn(player(room_id: "guiyun:matou")), %{
        verb: "shang",
        trailing: "ship",
        room_id: "guiyun:matou"
      })

    assert vision(boarded) =~ "首领来了，开船喽！杀金狗去！"
    assert current(boarded).room_id == "guiyun:ship"
    assert text(boarded) =~ "你率船在湖上破浪前行，战旗猎猎"

    parent = self()
    Boat.fire_rjinbing(parent)

    assert_received %Kalevala.Event{
      topic: "trap/effect",
      data: %{effects: [{:text, @rjinbing_text}]}
    }
  end

  test "陆冠英 ask_me/decide 书信与家丁收信放行", %{world: world} do
    assert RoomActionHandlers.registered?("guiyun:chufang", "do_serve")
    xiaolu = npc(world, "陆冠英")
    jiading = npc(world, "家丁")
    assert xiaolu != nil and jiading != nil
    assert %{"kind" => "guiyun_ask_me"} = xiaolu.meta.inquiries["归云庄"]
    assert [%{kind: "guiyun_jiading"} | _] = jiading.meta.accept

    asked =
      GuiyunAskMe.run(
        conn(player(room_id: "guiyun:taihu")),
        %{},
        %{asker_id: "player:guiyun"}
      )

    assert text(asked) =~ "归云庄就是在下居处，如果"
    assert text(asked) =~ "有意(decide)，我可修书一封代为引荐。"
    assert PlayerMeta.get_temp(current(asked).meta, "guiyun/decide") == 1

    decided =
      Kantele.World.NpcActions.Decide.run(
        conn(player(room_id: "guiyun:taihu", temp: %{"guiyun/decide" => 1})),
        %{verb: "decide", room_id: "guiyun:taihu", npc: xiaolu, trailing: ""}
      )

    assert Enum.any?(current(decided).inventory, &(&1.item_id == "guiyun:xin"))
    assert PlayerMeta.get_temp(current(decided).meta, "guiyun/decide") == nil

    parent = self()

    Kantele.World.GuiyunJiadingAccept.handle(
      conn(player(room_id: "guiyun:damen")),
      jiading,
      inst("letter-1", "guiyun:xin"),
      %{reply_to: parent, npc_room_id: "guiyun:damen"},
      "测试玩家"
    )

    assert_received %Kalevala.Event{topic: "give_character_object/result", data: data}
    assert data.ok == true
    assert data.temp_set == %{"marks/guiyun" => 1}
    assert data.message == "家丁说道：原来是少庄主的朋友，快快请进。\n"
  end

  test "大悲老人 check_body 半血带十八泥偶暴怒", %{world: world} do
    dabei = npc(world, "大悲老人")
    assert dabei != nil
    assert dabei.meta.chat_chance_combat == 120
    assert "check_body" in (dabei.meta.chat_msg_combat || [])

    # 血量 > 2/3 不触发
    healthy = %Character{
      id: "npc:dabei",
      name: "大悲老人",
      room_id: "guiyun:yixing",
      inventory: [inst("book-1", "clone_lib:18niou")],
      meta: %Kantele.Character.NonPlayerMeta{
        vitals: %{Vitals.new() | qi: 3000, max_qi: 3500},
        combat: %Combat{}
      }
    }

    base_healthy = conn(healthy)
    assert Kantele.NPC.Dabei.check_body(base_healthy, healthy) == base_healthy

    # 无十八泥偶不触发
    no_book = %{
      healthy
      | meta: %{healthy.meta | vitals: %{Vitals.new() | qi: 1000, max_qi: 3500}},
        inventory: []
    }

    base_no_book = conn(no_book)
    assert Kantele.NPC.Dabei.check_body(base_no_book, no_book) == base_no_book

    # 半血 + 带十八泥偶 → 暴怒，攻防与气血、战斗台词全改
    angry = %{no_book | inventory: [inst("book-1", "clone_lib:18niou")]}
    c = Kantele.NPC.Dabei.check_body(conn(angry), angry)
    assert current(c).meta.vitals.qi == 4000
    assert current(c).meta.vitals.max_qi == 4000
    assert current(c).meta.vitals.neili == 5000
    assert current(c).meta.vitals.max_neili == 5000
    assert current(c).meta.combat.jiali == 200
    assert current(c).meta.combat.temp.attack == 150
    assert current(c).meta.combat.temp.armor == 250
    assert current(c).meta.chat_msg_combat == ["perform strike.bei", "exert recover"]

    assert CombatChat.classify("check_body") == :check_body
  end

  test "静态物品 rigidity / food_remaining / shortblade 字段", %{world: world} do
    for key <- ~w(axe biandan gancheng jiandao) do
      assert item(world, key).meta.rigidity == 100
    end

    assert item(world, "zongzi").meta.food_remaining == 3
    assert item(world, "zongzi").meta.food == 20
    assert item(world, "shortblade").meta.value == 1000
    assert item(world, "shortblade").meta.material == "steel"
    assert item(world, "shortblade").meta.unit == "把"
    assert item(world, "shortblade").meta.base_unit == "柄"
    assert item(world, "shortblade").meta.base_weight == 300
    assert item(world, "shortblade").meta.amount == 18
  end
end
