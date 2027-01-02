defmodule Kantele.World.TaohuaCommentsTest do
  @moduledoc """
  #38 `data/world/taohua.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals, TrapEvent}

  alias Kantele.World.{
    ItemActionHandlers,
    Items,
    Loader,
    RoomActionHandlers,
    TaohuaChuanfu
  }

  alias Kantele.World.InquiryHandlers.TaohuaChuHai
  alias Kantele.World.ItemActions.{TaohuaBagua, TaohuaXiang}
  alias Kantele.World.RoomActions.Taohua.{Chufang, Damen, Formation, Haitan, Mudi}

  defp player(opts \\ []) do
    %Character{
      id: Keyword.get(opts, :id, "player:taohua"),
      name: Keyword.get(opts, :name, "测试玩家"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "taohua:chufang"),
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
    (conn.private.channel_changes || [])
    |> Enum.flat_map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  defp inst(id, item_id, meta \\ %{}) do
    %Instance{id: id, item_id: item_id, meta: meta, created_at: ~U[2026-10-18 00:00:00Z]}
  end

  defp taohua_family, do: %{name: "桃花岛"}

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "taohua:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "taohua:#{key}"))

  defp npc(world, name, zone) do
    Enum.find(world.characters, fn c ->
      c.name == name and
        String.starts_with?(
          to_string(Map.get(c.meta.combat_config || %{}, :spawn_room_id) || ""),
          "#{zone}:"
        )
    end)
  end

  setup do
    flush_mailbox()
    :ok
  end

  defp flush_mailbox do
    receive do
      _ -> flush_mailbox()
    after
      0 -> :ok
    end
  end

  # 忽略前序测试 5 秒 call_out 定时器投递的残余事件，只断言目标事件。
  defp assert_event(pred, timeout \\ 1_000) when is_function(pred, 1) do
    receive do
      msg ->
        if pred.(msg), do: :ok, else: assert_event(pred, timeout)
    after
      timeout -> flunk("expected matching event within #{timeout}ms")
    end
  end

  setup_all do
    world = Kantele.World.TestWorld.load()

    for id <- ~w(taohua:gao taohua:cha taohua:xiang taohua:bagua) do
      case Enum.find(world.items, &(&1.id == id)) do
        nil -> :ok
        item -> Items.put(id, item)
      end
    end

    # 货币定义（与 #36 KunmingLaobanAccept 测试同款：KItem.is_currency?/1 读 meta["is_money"]）
    Items.put("test:gold_low", %Kalevala.World.Item{
      id: "test:gold_low",
      name: "黄金",
      meta: %{"is_money" => true, "amount" => 999}
    })

    Items.put("test:gold_ok", %Kalevala.World.Item{
      id: "test:gold_ok",
      name: "黄金",
      meta: %{"is_money" => true, "amount" => 10000}
    })

    %{world: world}
  end

  test "静态房间状态、物品字段、动作注册与老船夫配置", %{world: world} do
    assert room(world, "chufang").state["ricewater"] == 5
    assert room(world, "damen").state["sb_ride"] == 0
    assert room(world, "mudi").state["left_trigger"] == 0
    assert room(world, "mudi").state["right_trigger"] == 0

    assert item(world, "gao").meta.food_remaining == 6
    assert item(world, "cha").meta.liquid_type == "water"
    assert item(world, "xiang").meta.count == 5
    assert item(world, "huaban").meta.amount == 50
    assert item(world, "huaban").meta.base_weight == 1
    assert item(world, "shizi").meta.amount == 10
    assert item(world, "shizi").meta.base_weight == 100

    assert {:ok, _} = RoomActionHandlers.lookup("taohua:chufang", "do_serve")
    assert {:ok, _} = RoomActionHandlers.lookup("taohua:damen", "do_ride")
    assert {:ok, _} = RoomActionHandlers.lookup("taohua:haitan", "do_enter")
    assert {:ok, _} = RoomActionHandlers.lookup("taohua:mudi", "do_push")
    assert {:ok, {TaohuaBagua, :run}} = ItemActionHandlers.lookup("do_break")
    assert {:ok, {TaohuaBagua, :run}} = ItemActionHandlers.lookup("pozhen")
    assert {:ok, {TaohuaXiang, :run}} = ItemActionHandlers.lookup("do_array")
    assert {:ok, {TaohuaXiang, :run}} = ItemActionHandlers.lookup("buzhen")
    assert Kantele.World.InquiryHandlers.lookup("taohua_chu_hai") == TaohuaChuHai

    chuanfu = npc(world, "老船夫", "quanzhou")
    assert chuanfu != nil
    assert chuanfu.meta.unconcious == "die"

    assert %{"kind" => "taohua_chu_hai"} =
             get_in(chuanfu.meta.inquiries || %{}, ["出海", :value]) ||
               Enum.find_value(chuanfu.meta.inquiries || [], fn
                 {"出海", %{"kind" => "taohua_chu_hai"} = v} -> v
                 _ -> nil
               end)

    assert Enum.any?(chuanfu.meta.accept || [], &(&1.kind == "taohua_chuanfu"))

    # 既有的两处 #38 前置实现仍生效
    assert Enum.any?(
             room(world, "tao0").exit_vetoes,
             &String.contains?(Map.get(&1, :condition) || "", "taohua_maze(")
           )

    assert room(world, "dating").behavior == "guarded_exit"
  end

  test "厨房 do_serve 门派、持物与余量门控", %{world: _world} do
    c = conn(player(family: %{name: "全真教"}))

    assert text(Chufang.run(c, %{verb: "serve", room_id: "taohua:chufang"})) =~
             "你不是岛上的弟子，我不能供饭"

    c = conn(player(family: taohua_family(), inventory: [inst("i1", "taohua:gao")]))

    assert text(Chufang.run(c, %{verb: "serve", room_id: "taohua:chufang"})) =~
             "吃完了再拿"

    c = conn(player(family: taohua_family()), %{taohua_chufang_ricewater: 0})

    # 房间 state 在本单测中未启动房间进程，ricewater/1 回退初值 5；故用纯判定验证门派/持物
    assert Chufang.eligible?(current(c), false)
    refute Chufang.eligible?(current(c), true)
    refute Chufang.eligible?(current(conn(player(family: %{name: "丐帮"}))), false)
  end

  test "正门骑白雕 do_ride 门派/参数门控与飞行分支", %{world: _world} do
    c = conn(player(room_id: "taohua:damen", family: taohua_family()))

    assert text(Damen.run(c, %{verb: "ride", trailing: "ma", room_id: "taohua:damen"})) ==
             "你要骑什么？\n"

    taken =
      conn(player(room_id: "taohua:damen", family: taohua_family()), %{
        taohua_damen_sb_ride: 1
      })

    assert text(Damen.run(taken, %{verb: "ride", trailing: "diao", room_id: "taohua:damen"})) ==
             "现在白雕已经被人骑走了，等会儿再来吧。\n"

    outsider = conn(player(room_id: "taohua:damen", family: %{name: "全真教"}))

    assert vision(Damen.run(outsider, %{verb: "ride", trailing: "diao", room_id: "taohua:damen"})) =~
             "摔了个鼻青脸肿"

    flying = Damen.run(c, %{verb: "ride", trailing: "diao", room_id: "taohua:damen"})
    assert vision(flying) =~ "突然展翅高飞"
    assert current(flying).room_id == "taohua:lantian"
    assert text(flying) =~ "万水千山身下飘过"
  end

  test "海滩 enter chuan 登船与 rtaohua 条件传送", %{world: _world} do
    c = conn(player(room_id: "taohua:haitan"))

    assert text(Haitan.run(c, %{verb: "enter", trailing: "ship", room_id: "taohua:haitan"})) ==
             "你要 enter 哪儿？\n"

    boarded = Haitan.run(c, %{verb: "enter", trailing: "chuan", room_id: "taohua:haitan"})
    assert vision(boarded) =~ "开船喽"
    assert current(boarded).room_id == "taohua:dahai"
    assert text(boarded) =~ "你在海上航行了很久很久"
    assert Combat.busy?(current(boarded).meta.combat)

    at_sea = conn(player(room_id: "taohua:dahai"))

    arrived =
      TrapEvent.run(at_sea, %{
        data: %{effects: [{:force_move_if_in, "taohua:dahai", "quanzhou:jiaxinggang", "抵达中原\n"}]}
      })

    assert current(arrived).room_id == "quanzhou:jiaxinggang"
    assert text(arrived) =~ "抵达中原"

    elsewhere = conn(player(room_id: "taohua:haitan"))

    skipped =
      TrapEvent.run(elsewhere, %{
        data: %{effects: [{:force_move_if_in, "taohua:dahai", "quanzhou:jiaxinggang", "抵达中原\n"}]}
      })

    assert current(skipped).room_id == "taohua:haitan"
    refute text(skipped) =~ "抵达中原"
  end

  test "墓地推碑 do_push 判定顺序与开关条件", %{world: _world} do
    assert Mudi.push_direction("bei left") == "left"
    assert Mudi.push_direction("bei right") == "right"
    assert Mudi.push_direction("bei other") == :invalid
    assert Mudi.push_direction("gao") == :invalid
    assert Mudi.ready?(3, 3, false)
    refute Mudi.ready?(3, 2, false)
    refute Mudi.ready?(3, 3, true)

    c = conn(player(room_id: "taohua:mudi"))
    assert Mudi.run(c, %{verb: "push", trailing: "", room_id: "taohua:mudi"}) == :not_handled

    opened = conn(player(room_id: "taohua:mudi"), %{taohua_mudi_down: true})

    assert text(Mudi.run(opened, %{verb: "push", trailing: "bei left", room_id: "taohua:mudi"})) =~
             "墓门都已经开了"

    assert text(Mudi.run(c, %{verb: "push", trailing: "bei", room_id: "taohua:mudi"})) =~
             "可以左右推动"

    weak = conn(player(room_id: "taohua:mudi", vitals: %{Vitals.new() | max_neili: 999}))

    assert text(Mudi.run(weak, %{verb: "push", trailing: "bei left", room_id: "taohua:mudi"})) =~
             "怎么也推之不动"

    strong = conn(player(room_id: "taohua:mudi", vitals: %{Vitals.new() | max_neili: 1000}))

    assert text(Mudi.run(strong, %{verb: "push", trailing: "bei up", room_id: "taohua:mudi"})) =~
             "推向那个方向"
  end

  test "奇门阵法三档出口与布阵/破阵门控顺序", %{world: _world} do
    assert Formation.array_exits(149) == ~w(east south west north)

    assert Formation.array_exits(150) ==
             ~w(east south west north northwest northeast southeast southwest)

    assert length(Formation.array_exits(180)) == 12
    assert "in" in Formation.array_exits(180)

    vitals = %Vitals{Vitals.new() | max_jingli: 800, jingli: 500, jing: 300}
    stats = %Stats{Stats.new() | skills: %{"qimen-wuxing" => 180}}
    character = player(stats: stats, vitals: vitals)
    snapshot = %{id: "taohua:road1", attrs: %{"outdoors" => true}, data: %{}}

    assert Formation.array_guard(character, snapshot, 180, 5) == :ok
    assert {:error, msg} = Formation.array_guard(character, snapshot, 0, 0)
    assert msg =~ "不知如何下手"

    assert {:error, msg} = Formation.array_guard(character, snapshot, 0, 5)
    assert msg =~ "不知如何下手"
    assert {:error, msg} = Formation.array_guard(character, snapshot, 180, 0)
    assert msg =~ "对象已经用完"
    assert {:error, msg} = Formation.array_guard(character, snapshot, 119, 5)
    assert msg =~ "尚且无法布阵"

    indoor = %{snapshot | attrs: %{"outdoors" => false}}
    assert {:error, "室内空间过于狭小，难以布阵。\n"} = Formation.array_guard(character, indoor, 180, 5)

    assert Formation.break_guard(character, snapshot, 120, nil, true) ==
             {:error, "这里并没有被布下奇门阵法。\n"}

    buzhen = %{snapshot | data: %{th_buzhen: 1, th_pozhen: 180}}
    assert {:weak_break, "阵"} = Formation.break_guard(character, buzhen, 120, "other:id", true)
    assert :owner_gone = Formation.break_guard(character, buzhen, 120, "missing:id", false)
    assert :ok = Formation.break_guard(character, buzhen, 120, character.id, true)
  end

  test "老船夫出海问询与赠金 accept_object 分支", %{world: _world} do
    outsider = conn(player(id: "player:outsider", room_id: "quanzhou:jiaxinggang"))

    refused =
      TaohuaChuHai.run(outsider, %{}, %{
        asker_id: "player:outsider",
        npc_room_id: "quanzhou:jiaxinggang"
      })

    assert vision(refused) =~ "一两金子"
    assert current(refused).meta.temp["出海"] == 1
    assert current(refused).room_id == "quanzhou:jiaxinggang"

    member =
      conn(player(id: "player:taohua", room_id: "quanzhou:jiaxinggang", family: taohua_family()))

    boarded =
      TaohuaChuHai.run(member, %{}, %{
        asker_id: "player:taohua",
        npc_room_id: "quanzhou:jiaxinggang"
      })

    assert current(boarded).room_id == "taohua:dahai"
    assert Combat.busy?(current(boarded).meta.combat)

    # 无「出海」temp：拒收
    data = %{
      reply_to: self(),
      npc_room_id: "quanzhou:jiaxinggang",
      from_name: "测试玩家",
      from_temp_chuhai: 0
    }

    TaohuaChuanfu.handle(conn(player()), player(), inst("i0", "taohua:gold"), data, "测试玩家")

    assert_event(
      &match?(%Kalevala.Event{topic: "give_character_object/result", data: %{ok: false}}, &1)
    )

    # 有 temp 但金额不足：拒收
    gold_low = inst("i1", "test:gold_low")

    TaohuaChuanfu.handle(
      conn(player()),
      player(),
      gold_low,
      Map.merge(data, %{from_temp_chuhai: 1}),
      "测试玩家"
    )

    assert_event(
      &match?(%Kalevala.Event{topic: "give_character_object/result", data: %{ok: false}}, &1)
    )

    # 有 temp 且 >= 10000：收下、删 temp、登船、5 秒后 goto_taohua
    gold_ok = inst("i2", "test:gold_ok")

    TaohuaChuanfu.handle(
      conn(player()),
      player(),
      gold_ok,
      Map.merge(data, %{from_temp_chuhai: 1, respect: "少侠"}),
      "测试玩家"
    )

    assert_event(fn
      %Kalevala.Event{
        topic: "give_character_object/result",
        data: %{ok: true, temp_delete: ["出海"], message: "你在海上航行了很久很久.......\n"}
      } ->
        true

      _ ->
        false
    end)

    assert_event(fn
      %Kalevala.Event{
        topic: "trap/effect",
        data: %{effects: [{:force_move, "taohua:dahai"}, {:start_busy_if_idle, 5}]}
      } ->
        true

      _ ->
        false
    end)
  end

  test "桃花迷阵与大厅黄药师守卫仍生效", %{world: world} do
    assert room(world, "tao0").exit_vetoes != []
    assert room(world, "dating").behavior == "guarded_exit"
  end
end
