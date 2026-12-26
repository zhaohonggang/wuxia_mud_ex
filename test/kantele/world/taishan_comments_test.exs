defmodule Kantele.World.TaishanCommentsTest do
  @moduledoc """
  #18 `taishan.comments.txt`（8 块）补齐项的定向测试：

  - `RoomActionHandlers`：`taishan:shijin` `do_study` 注册
  - `RoomActions.Taishan.Shinjin`：stone 参数门序、literate 门槛、jing 损耗、
    buddhism < 100 提升 / ≥ 100 太浅显
  - `RoomLeaveHandlers`：`taishan:kedian2` 下山方向删除 `rent_paid` temp
  - `NpcInit.Taishan`：dao-ke / jian-ke / wei-shi1/2/3 对盟主（id == "mengzhu"）致意
  - `EngageRule` + `Kantele.NPC.Taishan.Jiang`：fight_times ≥ 10 拒绝，< 10 放行
  - 注册表：`RoomLeaveHandlers.rooms()` 包含 `taishan:kedian2`
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Character.Conn.Text
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Npc.EngageRule
  alias Kantele.World.NpcInit.Taishan, as: TaishanInit
  alias Kantele.World.Room
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomLeaveHandlers
  alias Kantele.World.RoomActions.Taishan.Shinjin

  @kedian2 "taishan:kedian2"
  @shijin "taishan:shijin"

  defp conn_in(room_id, overrides \\ %{}) do
    overrides = if is_list(overrides), do: Map.new(overrides), else: overrides

    vitals =
      Map.merge(
        %Vitals{qi: 1000, max_qi: 1000, jing: 500, max_jing: 500, neili: 500, max_neili: 500},
        Map.get(overrides, :vitals, %{})
      )

    stats = Map.get(overrides, :stats) || Stats.new()

    meta = %PlayerMeta{
      vitals: vitals,
      stats: stats,
      env: Map.get(overrides, :env, %{}),
      temp: Map.get(overrides, :temp, %{})
    }

    %Conn{
      character: %Kalevala.Character{
        id: Map.get(overrides, :id, "player:test"),
        name: Map.get(overrides, :name, "测试"),
        pid: self(),
        room_id: room_id,
        attributes: Map.get(overrides, :attributes, %{}),
        inventory: Map.get(overrides, :inventory, []),
        meta: meta
      },
      private: %Private{
        room: %Room{id: room_id, key: "r", zone_id: "taishan", actions: %{}},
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

  defp joined(conn), do: texts(conn) |> Enum.join()

  defp final_char(conn), do: conn.private.update_character || conn.character

  # ---- 注册表 ----

  test "房间动词注册表包含 taishan:shijin do_study" do
    assert {:ok, {Shinjin, :run}} =
             RoomActionHandlers.lookup(@shijin, "do_study")
  end

  test "RoomLeaveHandlers 覆盖 taishan:kedian2" do
    assert "taishan:kedian2" in RoomLeaveHandlers.rooms()
  end

  # ---- Shinjin do_study ----

  test "shijin do_study 非 stone 参数拒绝" do
    conn = conn_in(@shijin)
    result = Shinjin.run(conn, %{verb: "study", trailing: "rock", room_id: @shijin})

    assert joined(result) =~ "你要研究什么？\n"
  end

  test "shijin do_study literate < 1 拒绝" do
    stats = %{stats: %{literate: 0}}
    conn = conn_in(@shijin, stats: stats)
    result = Shinjin.run(conn, %{verb: "study", trailing: "stone", room_id: @shijin})

    assert joined(result) =~ "你是个文盲，先学点文化吧。\n"
  end

  test "shijin do_study stone + literate >= 1 损耗 jing 并广播" do
    stats = Stats.set_skill(Stats.new(), "literate", 1)
    conn = conn_in(@shijin, stats: stats)

    result =
      Shinjin.run(conn, %{verb: "study", trailing: "stone", room_id: @shijin})

    # message_vision → broadcast_vision 发布到房间频道 rooms:taishan:shijin，
    # 不写入当前玩家的 conn.output（私有 write("你对佛学有点心得了。") 才写入 output）
    assert joined(result) =~ "你对佛学有点心得了。\n"
    # jing 应损耗 30
    char = final_char(result)
    vitals = Map.get(char.meta, :vitals)
    assert Map.get(vitals, :jing) == 470
  end

  test "shijin do_study buddhism < 100 提升技能" do
    stats = Stats.set_skill(Stats.set_skill(Stats.new(), "literate", 1), "buddhism", 50)
    conn = conn_in(@shijin, stats: stats)

    result =
      Shinjin.run(conn, %{verb: "study", trailing: "stone", room_id: @shijin})

    assert joined(result) =~ "你对佛学有点心得了。\n"
    char = final_char(result)
    new_stats = Map.get(char.meta, :stats)
    assert Stats.skill(new_stats, "buddhism") == 51
  end

  test "shijin do_study buddhism >= 100 太浅显" do
    stats = Stats.set_skill(Stats.set_skill(Stats.new(), "literate", 1), "buddhism", 100)
    conn = conn_in(@shijin, stats: stats)

    result =
      Shinjin.run(conn, %{verb: "study", trailing: "stone", room_id: @shijin})

    assert joined(result) =~ "太过浅显"
    char = final_char(result)
    new_stats = Map.get(char.meta, :stats)
    assert Stats.skill(new_stats, "buddhism") == 100
  end

  # ---- RoomLeaveHandlers kedian2 down ----

  test "kedian2 下山删除 rent_paid temp" do
    conn =
      conn_in(@kedian2, temp: %{"rent_paid" => 1})

    result =
      RoomLeaveHandlers.run(conn, @kedian2, "down")

    char = final_char(result)
    temp = Map.get(char.meta || %{}, :temp, %{})
    refute Map.has_key?(temp, "rent_paid")
  end

  test "kedian2 非下山方向不删除 rent_paid" do
    conn =
      conn_in(@kedian2, temp: %{"rent_paid" => 1})

    result =
      RoomLeaveHandlers.run(conn, @kedian2, "west")

    char = final_char(result)
    temp = Map.get(char.meta || %{}, :temp, %{})
    assert Map.has_key?(temp, "rent_paid")
  end

  # ---- NpcInit.Taishan ----

  test "taishan NPC 对非盟主玩家不致意" do
    npc = %Kalevala.Character{name: "刀客", meta: %PlayerMeta{}}
    player = %Kalevala.Character{id: "player:zhangsan", name: "张三"}

    assert :skip = TaishanInit.init(npc, player, %Conn{})
  end

  test "taishan NPC 对盟主玩家致意（刀客）" do
    npc = %Kalevala.Character{name: "刀客", meta: %PlayerMeta{}}
    player = %Kalevala.Character{id: "mengzhu", name: "盟主"}

    assert {:vision, text} = TaishanInit.init(npc, player, %Conn{})
    assert text =~ "刀客向盟主躬身为礼"
    assert text =~ "盟主您老人家好"
  end

  test "taishan NPC 对盟主玩家致意（白衣武士）" do
    npc = %Kalevala.Character{name: "白衣武士", meta: %PlayerMeta{}}
    player = %Kalevala.Character{id: "mengzhu", name: "盟主"}

    assert {:vision, text} = TaishanInit.init(npc, player, %Conn{})
    assert text =~ "白衣武士举起长剑"
    assert text =~ "盟主万岁，万岁，万万岁"
  end

  # ---- EngageRule + Jiang ----

  test "jiang fight_times >= 10 拒绝战斗" do
    npc_meta = %{
      engage: %{
        fight: %{accept: true, handler: "Kantele.NPC.Taishan.Jiang"}
      },
      temp: %{"fight_times" => 10}
    }
    npc = %Kalevala.Character{name: "江百胜", meta: npc_meta}
    attacker = %Kalevala.Character{name: "玩家"}

    assert {:deny, msg} = EngageRule.decide(npc_meta, "fight", "江百胜", npc, attacker)
    assert msg =~ "回去练上十年再来吧"
  end

  test "jiang fight_times < 10 放行战斗" do
    npc_meta = %{
      engage: %{
        fight: %{accept: true, handler: "Kantele.NPC.Taishan.Jiang"}
      },
      temp: %{"fight_times" => 3}
    }
    npc = %Kalevala.Character{name: "江百胜", meta: npc_meta}
    attacker = %Kalevala.Character{name: "玩家"}

    assert :allow = EngageRule.decide(npc_meta, "fight", "江百胜", npc, attacker)
  end

  test "jiang 无 fight_times 放行战斗" do
    npc_meta = %{
      engage: %{
        fight: %{accept: true, handler: "Kantele.NPC.Taishan.Jiang"}
      },
      temp: %{}
    }
    npc = %Kalevala.Character{name: "江百胜", meta: npc_meta}
    attacker = %Kalevala.Character{name: "玩家"}

    assert :allow = EngageRule.decide(npc_meta, "fight", "江百胜", npc, attacker)
  end
end
