defmodule Kantele.World.YanziwuCommentsTest do
  @moduledoc """
  #39 `data/world/yanziwu.comments.txt` 清理回归测试。
  """
  use ExUnit.Case, async: false

  import Kalevala.ConnTest, only: [build_conn: 1]

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kalevala.World.Item.Instance
  alias Kantele.Character.{Combat, PlayerMeta, Stats, Vitals}
  alias Kantele.Npc.Guarder
  alias Kantele.SectMaster
  alias Kantele.World.{ItemEats, Loader, Room, RoomActionHandlers, RoomLeaveHandlers}
  alias Kantele.World.RoomActions.Yanziwu.{Tingyu, Xiaoting}

  defp player(opts) do
    %Character{
      id: Keyword.get(opts, :id, "player:yanziwu"),
      name: Keyword.get(opts, :name, "测试玩家"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "yanziwu:xiaoting"),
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

  defp room(world, key), do: Enum.find(world.rooms, &(&1.id == "yanziwu:#{key}"))
  defp item(world, key), do: Enum.find(world.items, &(&1.id == "yanziwu:#{key}"))
  defp npc(world, name), do: Enum.find(world.characters, &(&1.name == name))

  setup do
    for key <- ["can_supply", "marks/served"] do
      Room.delete_state_by_id("yanziwu:xiaoting", key)
    end

    :ok
  end

  setup_all do
    Kantele.World.TestWorld.load()
    :ok
  end

  test "静态配置：三处 east 守卫、四家臣拒收、阿朱弹琴/易容门与物品字段" do
    world = Kantele.World.TestWorld.load()

    for key <- ["cuixia", "pindi", "qinyun"] do
      cfg = room(world, key).behavior_config
      assert Map.get(cfg, :guard_directions) == ["east"]
      assert Map.get(cfg, :permit_module) == "Kantele.Npc.Guarder"
    end

    for name <- ["邓百川", "公冶乾", "包不同", "风波恶"] do
      c = npc(world, name)
      assert Map.get(c.meta.guarder, :family) == "慕容世家"
      assert c.meta.apprentice.deny_all == true
      assert c.meta.apprentice.deny_msg == "我们跟随慕容公子，不收徒。"
    end

    azhu = npc(world, "阿朱")
    assert azhu.meta.teach.recognize.profile == "azhu"
    assert azhu.meta.teach.recognize.mark == "can_learn/azhu/pretending"
    assert azhu.meta.teach.recognize.allowed_skills == ["pretending"]
    assert azhu.meta.inquiries["弹琴"]["kind"] == "lpc_say"
    assert azhu.meta.inquiries["弹琴"]["say_mode"] == "raw"

    assert item(world, "cha").meta.liquid_type == "water"
    assert item(world, "gao").meta.food_remaining == 4
    assert item(world, "heiyugao").meta.only_do_effect == true
    assert item(world, "flower_shoe").meta.female_only == true
    assert item(world, "green_cloth").meta.armor_prop == %{personality: 3}
    assert item(world, "pink_cloth").meta.female_only == true
    assert room(world, "xiaoting").state["can_supply"] == 15

    assert RoomActionHandlers.registered?("yanziwu:tingyu", "do_tan")
    assert RoomActionHandlers.registered?("yanziwu:xiaoting", "do_sit")
    assert RoomActionHandlers.registered?("yanziwu:xiaoting", "do_tap")
  end

  test "permit_pass：慕容世家放行，外人按 feature/guarder.c 默认文案拦阻" do
    world = Kantele.World.TestWorld.load()
    guarder = %{meta: %{guarder: npc(world, "邓百川").meta.guarder}}

    assert Guarder.permit_pass(%{
             my_family: guarder.meta.guarder.family,
             guest_family: "慕容世家",
             guest_born_family: nil,
             carried_families: []
           }) == {:allow}

    assert {:deny, msg} =
             Guarder.permit_pass(%{
               my_family: guarder.meta.guarder.family,
               guest_family: "少林派",
               guest_born_family: nil,
               carried_families: []
             })

    assert msg =~ "不是我们慕容世家的人不得入内"
  end

  test "tingyu tan/play qin：弹琴落入 yanziwu:hu，10 秒 mantuo 落 hupan" do
    c = player(room_id: "yanziwu:tingyu")
    g = conn(c, %{room: %{characters: []}})

    assert :not_handled =
             Tingyu.Tan.run(g, %{verb: "do_tan", trailing: "other", room_id: "yanziwu:tingyu"})

    g2 = Tingyu.Tan.run(g, %{verb: "do_tan", trailing: "qin", room_id: "yanziwu:tingyu"})
    assert channel_text(g2) =~ "忽觉脚底一虚"
    assert text(g2) =~ "原来是一艘小船"
    assert current(g2).room_id == "yanziwu:hu"

    Tingyu.Tan.fire_mantuo(self())

    assert_receive %Event{topic: "trap/effect", data: %{effects: effects}}, 1_000

    assert effects == [
             {:text, "船来到了一个不知名的地方，你下得船来，茫然的看看四周，不知所处。\n"},
             {:force_move_if_in, "yanziwu:hu", "yanziwu:hupan", ""}
           ]
  end

  test "xiaoting sit chair / tap desk：座位、素素在场、served 与 can_supply 门序" do
    susu = %Character{id: "npc:susu", name: "素素", pid: self(), room_id: "yanziwu:xiaoting"}
    room_ctx = %{characters: [susu]}
    c = player(room_id: "yanziwu:xiaoting")
    g = conn(c, %{room: room_ctx})

    # 未落座敲桌
    g1 = Xiaoting.run(g, %{verb: "do_tap", trailing: "table", room_id: "yanziwu:xiaoting"})
    assert text(g1) =~ "你突然感觉自己很愚蠢"

    # 落座
    g2 = Xiaoting.run(g, %{verb: "do_sit", trailing: "chair", room_id: "yanziwu:xiaoting"})
    assert text(g2) =~ "你找了个空位座下，等着上茶"
    assert PlayerMeta.get_temp(current(g2).meta, "marks/sit")

    # 重复落座
    assert text(
             Xiaoting.run(g2, %{verb: "do_sit", trailing: "chair", room_id: "yanziwu:xiaoting"})
           ) =~
             "你已经有了个座位了"

    # 素素不在场
    g_no_susu = conn(current(g2), %{room: %{characters: []}})

    assert text(
             Xiaoting.run(g_no_susu, %{
               verb: "do_tap",
               trailing: "desk",
               room_id: "yanziwu:xiaoting"
             })
           ) =~
             "却还是没人理你"

    # 敲桌唤茶（首杯）
    g3 = Xiaoting.run(g2, %{verb: "do_tap", trailing: "desk", room_id: "yanziwu:xiaoting"})
    assert channel_text(g3) =~ "素素一笑，过来招呼"
    assert channel_text(g3) =~ "沏上一杯香浓的碧螺春"
    assert channel_text(g3) =~ "四色点心"
    assert g3.private.yanziwu_xiaoting_can_supply == 14
    assert g3.private.yanziwu_xiaoting_served == 1

    # served 期间再敲
    g4 = Xiaoting.run(g3, %{verb: "do_tap", trailing: "table", room_id: "yanziwu:xiaoting"})
    assert channel_text(g4) =~ "我这里忙着呢"

    # delete_served 定时清理（生产清房间 state；无房间进程时安全 no-op）
    assert :ok = Xiaoting.fire_delete_served("yanziwu:xiaoting")
  end

  test "xiaoting can_supply 耗尽后素素道歉" do
    c = player(room_id: "yanziwu:xiaoting")
    g = conn(c, %{yanziwu_xiaoting_can_supply: 0, room: %{characters: []}})

    g2 = Xiaoting.serve_tea(g, "yanziwu:xiaoting")
    assert channel_text(g2) =~ "现在暂时没有了，过会儿再来吧"
    assert g2.private.yanziwu_xiaoting_can_supply == 0
  end

  test "xiaoting valid_leave 离房清 marks/sit 与 tea_cup" do
    temp = %{"marks/sit" => 1, "tea_cup" => 1}
    c = player(temp: temp)
    g = conn(c)

    g2 = RoomLeaveHandlers.run(g, "yanziwu:xiaoting", "east")
    refute PlayerMeta.get_temp(current(g2).meta, "marks/sit")
    refute PlayerMeta.get_temp(current(g2).meta, "tea_cup")
  end

  test "heiyugao do_effect：curing jing 1000 / qi 2000 并销毁" do
    vitals = %Vitals{
      Vitals.new()
      | qi: 500,
        max_qi: 500,
        base_qi: 3000,
        jing: 400,
        max_jing: 400,
        base_jing: 2000
    }

    inst = %Instance{id: "inst:heiyugao", item_id: "yanziwu:heiyugao", meta: %{}}
    c = player(vitals: vitals, inventory: [inst])
    g = conn(c)

    {:done, g2} = ItemEats.eat(g, inst, %{id: "yanziwu:heiyugao"}, c)
    assert current(g2).meta.vitals.max_qi == 2500
    assert current(g2).meta.vitals.max_jing == 1400
    assert text(g2) =~ "你只觉一股热流在七经八脉中循环了一个周天"
    assert current(g2).inventory == []
  end

  test "azhu recognize_apprentice：须持 can_learn/azhu/pretending 且只教 pretending" do
    world = Kantele.World.TestWorld.load()
    azhu = npc(world, "阿朱")

    student = %{
      meta: %{
        family: %{name: "慕容世家"},
        stats: %{skills: %{}},
        temp: %{"can_learn/azhu/pretending" => 1},
        marks: %{}
      }
    }

    student_no_mark = put_in(student.meta.temp, %{})

    assert SectMaster.teachable?(azhu, student, "pretending") == :ok
    assert {:error, ""} = SectMaster.teachable?(azhu, student, "force")
    assert {:error, ""} = SectMaster.teachable?(azhu, student_no_mark, "pretending")
  end

  test "既有 lanyue / huanshi 通道不回归" do
    assert RoomActionHandlers.registered?("yanziwu:lanyue", "do_knock")
    assert RoomActionHandlers.registered?("yanziwu:lanyue", "do_say")
    assert RoomActionHandlers.registered?("yanziwu:huanshi", "do_move")
    assert RoomActionHandlers.registered?("yanziwu:tingyu", "do_break")
  end
end
