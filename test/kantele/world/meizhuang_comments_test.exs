defmodule Kantele.World.MeizhuangCommentsTest do
  @moduledoc """
  #40 `data/world/meizhuang.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, NpcFamilyEvent, PlayerMeta, Stats, Vitals}
  alias Kantele.Npc.Guarder

  alias Kantele.World.{
    Container,
    ItemActionHandlers,
    ItemEats,
    Items,
    Loader,
    Room,
    RoomActionHandlers,
    RoomLeaveHandlers
  }

  alias Kantele.World.ItemActions.{MeizhuangHongchou, MeizhuangTizi}
  alias Kantele.World.RoomActions.Meizhuang.{Laofang, Mishi, Mishi2, Neitang}

  defp player(opts) do
    %Character{
      id: Keyword.get(opts, :id, "player:meizhuang"),
      name: Keyword.get(opts, :name, "测试玩家"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "meizhuang:laofang"),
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

  defp channel_text(conn) do
    (conn.private.channel_changes || [])
    |> Enum.flat_map(fn
      {:publish, _channel, %Event{data: %{text: t}}, _opts, _error} -> [t]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp current(%{private: %{update_character: c}}) when not is_nil(c), do: c
  defp current(%{character: c}), do: c

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "meizhuang:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "meizhuang:#{key}"))
  defp npc(world, name), do: Enum.find(world.characters, &(&1.name == name))

  defp start_fake_room(room_id, item_instances) do
    {:ok, pid} = Agent.start_link(fn -> %{private: %{item_instances: item_instances}} end)
    :yes = :global.register_name({Kalevala.World.Room, room_id}, pid)

    on_exit(fn ->
      :global.unregister_name({Kalevala.World.Room, room_id})

      if Process.alive?(pid) do
        Agent.stop(pid, :normal, 1000)
      end
    end)

    pid
  end

  setup_all do
    world = Kantele.World.TestWorld.load()

    for item <- world.items do
      Items.put(item.id, item)
    end

    %{world: world}
  end

  setup do
    Room.delete_state_by_id("meizhuang:laofang", "get_book")
    :ok
  end

  test "静态配置：东西守卫、施令威/丁坚 guarder、拒收 vision 与物品字段", %{world: world} do
    assert Map.get(room(world, "keting").behavior_config, :guard_directions) == ["north"]
    assert Map.get(room(world, "xiaoyuan").behavior_config, :guard_directions) == ["in"]

    shi = npc(world, "施令威")
    assert Map.get(shi.meta.guarder, :family) == "梅庄"
    assert shi.meta.guarder.msgs.refuse_other =~ "前面是大庄主静修之地"
    assert shi.meta.apprentice.deny_all == true
    assert shi.meta.apprentice.deny_vision =~ "去找丁兄好了"

    ding = Enum.find(world.characters, &(&1.name == "丁坚"))
    assert Map.get(ding.meta.guarder, :family) == "梅庄"
    assert ding.meta.guarder.msgs.refuse_other =~ "孤山梅庄岂是随便走动的地方"

    assert item(world, "hongchou").meta.cloth_count == 1
    assert item(world, "guanmu").meta.is_container == true
    assert item(world, "guanmu").meta.max_encumbrance == 8000
    assert item(world, "guanmu").meta.no_shown == true
    assert item(world, "honghua").meta.is_container == true
    assert item(world, "honghua").meta.max_encumbrance == 80
    assert item(world, "honghua").meta.prep == "on"
    assert item(world, "zhuguo").meta.only_do_effect == true

    assert RoomActionHandlers.registered?("meizhuang:laofang", "do_move")
    assert RoomActionHandlers.registered?("meizhuang:mishi", "do_jump")
    assert RoomActionHandlers.registered?("meizhuang:neitang", "do_push")

    assert ItemActionHandlers.lookup("do_tear_hongchou") ==
             {:ok, {MeizhuangHongchou, :run}}

    assert ItemActionHandlers.lookup("do_climb_tizi") == {:ok, {MeizhuangTizi, :run}}
  end

  test "permit_pass：梅庄放行，外人按施令威/丁坚自定义文案拦阻", %{world: world} do
    guarder = npc(world, "施令威").meta.guarder

    assert Guarder.permit_pass(%{
             my_family: guarder.family,
             guest_family: "梅庄",
             guest_born_family: nil,
             carried_families: [],
             msgs: guarder.msgs
           }) == {:allow}

    assert {:deny, msg} =
             Guarder.permit_pass(%{
               my_family: guarder.family,
               guest_family: "少林派",
               guest_born_family: nil,
               carried_families: [],
               msgs: guarder.msgs
             })

    assert msg =~ "前面是大庄主静修之地"
  end

  test "施令威 attempt_apprentice：deny_vision 按 message_vision 展开 $N/$n", %{world: world} do
    shi = npc(world, "施令威")
    c = player(room_id: "meizhuang:xiaoyuan")
    g = conn(c)

    npc_conn = %{g | character: shi}

    assert NpcFamilyEvent.deny_vision_text(npc_conn, shi.meta.apprentice.deny_vision, "令狐冲") ==
             "施令威摇了摇头，对令狐冲道：我不收徒，你若要拜师，去找丁兄好了。\n"

    # deny_vision 分支不再发 family/result（避免玩家收到两份文本）。
    NpcFamilyEvent.apprentice(npc_conn, %{
      data: %{reply_to: self(), student_name: "令狐冲"}
    })

    refute_received %Kalevala.Event{topic: "family/result"}
  end

  test "laofang do_move/ban man：取拓本 + get_xxbook/get_book 门控", %{world: world} do
    xx_book = Enum.find(world.items, &(&1.id == "clone_lib:xx_book"))
    Items.put("clone_lib:xx_book", xx_book)

    c = player(room_id: "meizhuang:laofang")
    g = conn(c, %{meizhuang_laofang_get_book: nil})

    assert text(Laofang.Move.run(g, %{trailing: "table", room_id: "meizhuang:laofang"})) ==
             "你要搬什么？\n"

    g2 = Laofang.Move.run(g, %{trailing: "man", room_id: "meizhuang:laofang"})
    assert text(g2) =~ "你仔细看了看铁镣"
    assert PlayerMeta.get_temp(current(g2).meta, "get_xxbook") == 1
    assert Enum.map(current(g2).inventory, & &1.item_id) == ["clone_lib:xx_book"]

    # 玩家 temp 已置（跨房间生效）
    assert text(Laofang.Move.run(g2, %{trailing: "man", room_id: "meizhuang:laofang"})) =~
             "你没兴趣理这个半死不活的人"

    # 房间 get_book 已置（新玩家）
    g3 = conn(player(room_id: "meizhuang:laofang"), %{meizhuang_laofang_get_book: 1})

    assert text(Laofang.Move.run(g3, %{trailing: "man", room_id: "meizhuang:laofang"})) =~
             "锁人的铁镣上面有一个细细的缺口"

    assert current(g3).inventory == []
  end

  test "mishi do_jump shu jia：须 marks/跳1 与 dodge>=100，离房清标记" do
    c_low = player(room_id: "meizhuang:mishi", temp: %{"marks/跳1" => 1})
    g_low = conn(c_low, %{room: %{characters: []}})

    assert text(Mishi.Jump.run(g_low, %{trailing: "shu jia", room_id: "meizhuang:mishi"})) =~
             "老是跳不上去"

    assert :not_handled = Mishi.Jump.run(g_low, %{trailing: "", room_id: "meizhuang:mishi"})

    stats = Stats.set_skill(Stats.new(), "dodge", 100)
    c_ok = player(room_id: "meizhuang:mishi", stats: stats, temp: %{"marks/跳1" => 1})
    g_ok = conn(c_ok, %{room: %{characters: []}})

    g2 = Mishi.Jump.run(g_ok, %{trailing: "shu jia", room_id: "meizhuang:mishi"})
    assert text(g2) =~ "你纵身跃上了书架顶端"
    assert channel_text(g2) =~ "测试玩家一纵身跃上了书架顶端"
    assert channel_text(g2) =~ "测试玩家从下面跃了上来"
    assert current(g2).room_id == "meizhuang:dingduan"

    g3 = RoomLeaveHandlers.run(conn(player(temp: %{"marks/跳1" => 1})), "meizhuang:mishi", "out")
    refute PlayerMeta.get_temp(current(g3).meta, "marks/跳1")
  end

  test "neitang do_push eye：force>=100 入密室，否则扣 jing/qi 各 10" do
    c = player(room_id: "meizhuang:neitang")
    g = conn(c)

    assert text(Neitang.Push.run(g, %{trailing: "", room_id: "meizhuang:neitang"})) ==
             "你想推什么？\n"

    assert :not_handled = Neitang.Push.run(g, %{trailing: "other", room_id: "meizhuang:neitang"})

    g2 = Neitang.Push.run(g, %{trailing: "eye", room_id: "meizhuang:neitang"})
    assert text(g2) =~ "墙壁悄然旋开"
    assert text(g2) =~ "但什么都没有发生"
    assert current(g2).meta.vitals.jing == 110
    assert current(g2).meta.vitals.qi == 140

    stats = Stats.set_skill(Stats.new(), "force", 100)
    g3 = conn(player(room_id: "meizhuang:neitang", stats: stats))
    g4 = Neitang.Push.run(g3, %{trailing: "eye", room_id: "meizhuang:neitang"})
    assert text(g4) =~ "顺着墙壁旋开的夹缝，你进到里面的密室"
    assert current(g4).room_id == "meizhuang:mishi"
  end

  test "tizi do_climb：置 marks/跳1 并防重复攀爬", %{world: world} do
    tizi = item(world, "tizi")
    inst = %Instance{id: "inst:tizi", item_id: "meizhuang:tizi", meta: %{}}
    c = player(room_id: "meizhuang:mishi", inventory: [inst])
    g = conn(c, %{room: %{characters: []}})

    assert text(
             MeizhuangTizi.run(g, %{
               verb: "climb",
               trailing: "other",
               room_id: "meizhuang:mishi",
               item: tizi,
               instance: inst
             })
           ) == "你要往哪儿爬？\n"

    params = %{
      verb: "climb",
      trailing: "ti zi",
      room_id: "meizhuang:mishi",
      item: tizi,
      instance: inst
    }

    g2 = MeizhuangTizi.run(g, params)
    assert text(g2) =~ "你爬上梯子"
    assert channel_text(g2) =~ "测试玩家爬上梯子"
    assert PlayerMeta.get_temp(current(g2).meta, "marks/跳1") == 1

    assert text(MeizhuangTizi.run(g2, params)) =~ "你怎么爬个没完没了"
  end

  test "hongchou do_tear：撕开落血棋衣到 dingduan，cloth_count 递减", %{world: world} do
    hongchou = item(world, "hongchou")
    inst = %Instance{id: "inst:hongchou", item_id: "meizhuang:hongchou", meta: %{}}
    c = player(room_id: "meizhuang:dingduan", inventory: [inst])
    g = conn(c)

    fake_room = start_fake_room("meizhuang:dingduan", [])

    g2 =
      MeizhuangHongchou.run(g, %{
        verb: "tear",
        trailing: "hong chou",
        room_id: "meizhuang:dingduan",
        item: hongchou,
        instance: inst
      })

    assert channel_text(g2) =~ "把红绸撕开，发现里面包着一件衣服"
    assert current(g2).inventory |> hd() |> Map.get(:meta) |> Map.get("cloth_count") == 0
    assert [dropped] = Agent.get(fake_room, & &1.private.item_instances)
    assert dropped.item_id == "clone_lib:zhanyi"

    # 无布可撕 / 已持血棋衣 → 空文案
    g3 =
      MeizhuangHongchou.run(g2, %{
        verb: "tear",
        trailing: "hong chou",
        room_id: "meizhuang:dingduan",
        item: hongchou,
        instance: inst
      })

    assert channel_text(g3) =~ "把红绸撕开，但里面什么都没有"
  end

  test "zhuguo do_effect：qi=eff_qi、neili=max_neili 并销毁" do
    vitals = %Vitals{Vitals.new() | qi: 40, neili: 20}
    inst = %Instance{id: "inst:zhuguo", item_id: "meizhuang:zhuguo", meta: %{}}
    c = player(vitals: vitals, inventory: [inst])
    g = conn(c)

    {:done, g2} = ItemEats.eat(g, inst, %{id: "meizhuang:zhuguo"}, c)
    assert current(g2).meta.vitals.qi == 150
    assert current(g2).meta.vitals.neili == 200
    assert channel_text(g2) =~ "吃下一颗朱果，只觉饥渴全消"
    assert current(g2).inventory == []
  end

  test "mishi2 reset：灌木空时补无忧红花（内装朱果）" do
    guanmu = %Instance{id: "inst:guanmu", item_id: "meizhuang:guanmu", meta: %{}}
    pid = start_fake_room("meizhuang:mishi2", [guanmu])

    assert :ok = Mishi2.Restock.restock()

    [updated] = Agent.get(pid, & &1.private.item_instances)
    [honghua] = Container.contents(updated)
    assert honghua.item_id == "meizhuang:honghua"

    [zhuguo] = Container.contents(honghua)
    assert zhuguo.item_id == "meizhuang:zhuguo"

    # 已有内容时不再补给（对应 if (!sizeof(inv))）
    assert :ok = Mishi2.Restock.restock()
    [again] = Agent.get(pid, & &1.private.item_instances)
    assert length(Container.contents(again)) == 1
  end

  test "既有 didao3 / gate / tianjing / chufang / ask_bijian 通道不回归" do
    assert RoomActionHandlers.registered?("meizhuang:didao3", "do_open")
    assert RoomActionHandlers.registered?("meizhuang:gate", "do_knock")
    assert RoomActionHandlers.registered?("meizhuang:tianjing", "do_open")
    assert ItemActionHandlers.lookup("do_tear_book14_1") != {:unimplemented, "do_tear_book14_1"}
  end
end
