defmodule Kantele.World.KunlunCommentsTest do
  @moduledoc """
  #30 `data/world/kunlun.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kantele.Character.{PlayerMeta, Stats, TempClearEvent, Vitals}
  alias Kantele.World.{ItemDrinks, Loader, RoomActionHandlers, RoomLeaveHandlers}
  alias Kantele.World.Item.Consumable
  alias Kantele.World.RoomActions.Kunlun.Bainiushan.{Breathe, Wo}
  alias Kantele.World.RoomActions.Kunlun.Fufengshan.Climb

  defp player(opts \\ []) do
    stats = %{
      Stats.new()
      | con: Keyword.get(opts, :con, 20),
        combat_exp: 1_000_000,
        skills:
          Map.merge(
            %{
              "force" => 100,
              "liangyi-shengong" => 150,
              "dodge" => Keyword.get(opts, :dodge, 100)
            },
            Keyword.get(opts, :skills, %{})
          )
    }

    %Character{
      id: "player:kunlun",
      name: "测试玩家",
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "kunlun:bainiushan"),
      attributes: %{},
      inventory: Keyword.get(opts, :inventory, []),
      meta: %PlayerMeta{
        vitals: %Vitals{
          qi: 500,
          max_qi: 500,
          jing: 500,
          max_jing: 500,
          water: Keyword.get(opts, :water, 0)
        },
        stats: stats,
        temp: Keyword.get(opts, :temp, %{})
      }
    }
  end

  defp conn(character), do: build_conn(character)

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

  test "白牛山 wo 与离房清 marks/wo" do
    assert {:ok, {Wo, :run}} = RoomActionHandlers.lookup("kunlun:bainiushan", "do_wo")
    assert {:ok, {Breathe, :run}} = RoomActionHandlers.lookup("kunlun:bainiushan", "do_breathe")
    assert "kunlun:bainiushan" in RoomLeaveHandlers.rooms()

    c = conn(player())
    assert text(Wo.run(c, %{trailing: ""})) == "你要卧在什么上面？\n"
    assert text(Wo.run(c, %{trailing: "stone"})) =~ "你侧身躺于青石上"

    laid = Wo.run(c, %{trailing: "stone"})
    assert current(laid).meta.temp["marks/wo"] == 1
    assert text(Wo.run(conn(current(laid)), %{trailing: "stone"})) == "你已经躺在青石上了。\n"

    left = RoomLeaveHandlers.run(laid, "kunlun:bainiushan", "southwest")
    refute Map.has_key?(current(left).meta.temp, "marks/wo")
  end

  test "白牛山 breathe 门序、扣精气与 marks/done 延迟清除" do
    c = conn(player())
    assert text(Breathe.run(c, %{room_id: "kunlun:bainiushan"})) =~ "寒气冲进五脏六腑"

    weak = conn(player(temp: %{"marks/wo" => 1}, skills: %{"liangyi-shengong" => 100}))
    assert text(Breathe.run(weak, %{room_id: "kunlun:bainiushan"})) =~ "内功基底太弱"

    strong = conn(player(temp: %{"marks/wo" => 1}, skills: %{"liangyi-shengong" => 200}))
    assert text(Breathe.run(strong, %{room_id: "kunlun:bainiushan"})) =~ "已经很强了"

    ready = conn(player(temp: %{"marks/wo" => 1}))
    result = Breathe.run(ready, %{room_id: "kunlun:bainiushan"})
    assert vision(result) =~ "集聚体内的两仪真气"
    char = current(result)
    assert char.meta.vitals.jing <= 500
    assert char.meta.vitals.qi <= 500
    assert Stats.skill(char.meta.stats, "liangyi-shengong") == 151
    assert is_integer(char.meta.temp["marks/done"])

    # 延迟清标记：issued_at 匹配时清除，不匹配则保留（防止旧定时器误清）
    done = %{char | meta: PlayerMeta.put_temp(char.meta, "marks/done", 42)}

    cleared =
      TempClearEvent.call(conn(done), %{
        data: %{key: "marks/done", issued_at: 42, character_id: char.id}
      })

    refute Map.has_key?(current(cleared).meta.temp, "marks/done")

    stale =
      TempClearEvent.call(conn(done), %{
        data: %{key: "marks/done", issued_at: 1, character_id: char.id}
      })

    assert current(stale).meta.temp["marks/done"] == 42
  end

  test "扶峰山 climb 摔落与登顶" do
    assert {:ok, {Climb, :run}} = RoomActionHandlers.lookup("kunlun:fufengshan", "do_climb")

    c = conn(player(dodge: 0))
    fall = Climb.run(c, %{room_id: "kunlun:fufengshan", roll: 0})
    assert vision(fall) =~ "深吸了一口气，飞身向山崖奔去"
    assert text(fall) =~ "你从山上滚了下来"
    assert current(fall).meta.vitals.qi < 500
    assert current(fall).room_id == "kunlun:fufengshan"

    c2 = conn(player(room_id: "kunlun:fufengshan", dodge: 100))
    climb = Climb.run(c2, %{room_id: "kunlun:fufengshan", roll: 31})
    assert vision(climb) =~ "提一口真气，足尖连点数下，奔上山去"
    assert vision(climb) =~ "从下面的扶峰山山脚爬了上来"
    assert current(climb).room_id == "kunlun:sanshengao"
  end

  test "前厅/三圣堂守卫门与香茶/两仪剑心得数据落地" do
    world = Kantele.World.TestWorld.load()

    for {room_id, npc, dir} <- [
          {"kunlun:qianting", "xi huazi", "south"},
          {"kunlun:sanshengtang", "ban shuxian", "north"}
        ] do
      room = Enum.find(world.rooms, &(&1.id == room_id))
      assert room.behavior == "guarded_exit"
      assert Map.get(room.behavior_config, :guard_npc) == npc
      assert dir in Map.get(room.behavior_config, :guard_directions)
    end

    book = Enum.find(world.items, &(&1.id == "kunlun:lyj_book"))
    assert book.name == "两仪剑心得"
    assert book.meta.book.skill == "liangyi-jian"

    tea = Enum.find(world.items, &(&1.id == "kunlun:xiangcha"))
    assert tea.meta.remaining == 2
    assert tea.meta.drink_supply == 25
    assert tea.meta.only_do_effect == true
    assert tea.meta.can_drink == true
  end

  test "香茶 do_drink 补水回精与余量归零销毁" do
    item = Enum.find(Kantele.World.TestWorld.load().items, &(&1.id == "kunlun:xiangcha"))

    inst = %Kalevala.World.Item.Instance{
      id: "tea-1",
      item_id: "kunlun:xiangcha",
      meta: %{}
    }

    base = player(inventory: [inst])
    character = %{base | meta: %{base.meta | vitals: %{base.meta.vitals | jing: 400}}}

    assert {:done, first} = ItemDrinks.drink(conn(character), inst, item, character)
    updated = current(first)
    assert updated.meta.vitals.water == 25
    assert updated.meta.vitals.jing == 405
    assert vision(first) =~ "有滋有味地品了几口"
    [inst2 | _] = updated.inventory
    assert Consumable.count(item, inst2, :remaining) == 1
    assert inst2.meta["value"] == 0

    assert {:done, second} = ItemDrinks.drink(conn(updated), inst2, item, updated)
    assert vision(second) =~ "一饮而尽"
    assert current(second).inventory == []
    assert current(second).meta.vitals.water == 50
  end
end
