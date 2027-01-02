defmodule Kantele.World.WuduAcceptObjectTest do
  @moduledoc """
  GAP #979：齐云敖龙涎香换金蛇毒液、何铁手收回本门武器。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Item.ItemInstance
  alias Kantele.World.Loader
  alias Kantele.World.WuduJinsheAccept
  alias Kantele.World.WuduWeaponAccept

  setup_all do
    world = Kantele.World.TestWorld.load()

    %{
      qiyunao: Enum.find(world.characters, &(&1.name == "齐云敖")),
      hetieshou: Enum.find(world.characters, &(&1.name == "何铁手"))
    }
  end

  test "齐云敖龙涎香换金蛇毒液并扣 jinshe_count", %{qiyunao: npc} do
    item = ItemInstance.new("i1", "wudu:xiang")

    conn =
      WuduJinsheAccept.handle(
        build_conn(npc),
        npc,
        item,
        %{reply_to: self(), from_id: "player:test"},
        "玩家"
      )

    assert conn.private.update_character.meta.inquiry_state["jinshe_count"] == 0
    assert_received %Kalevala.Event{topic: "npc/give", data: %{item_id: "wudu:jinsheduye"}}
    assert_received %Kalevala.Event{topic: "give/result", data: %{ok: true}}
  end

  test "齐云敖库存为 0 时仍收下龙涎香但不发毒液", %{qiyunao: npc} do
    depleted = %{npc | meta: %{npc.meta | inquiry_state: %{"jinshe_count" => 0}}}
    item = ItemInstance.new("i2", "wudu:xiang")

    conn =
      WuduJinsheAccept.handle(
        build_conn(depleted),
        depleted,
        item,
        %{reply_to: self(), from_id: "player:test"},
        "玩家"
      )

    assert conn.private.update_character.meta.inquiry_state["jinshe_count"] == 0
    refute_received %Kalevala.Event{topic: "npc/give", data: %{item_id: "wudu:jinsheduye"}}
    assert_received %Kalevala.Event{topic: "give/result", data: %{ok: true}}
  end

  test "何铁手收回金蜈钩并 destruct", %{hetieshou: npc} do
    item = ItemInstance.new("i3", "clone_lib:jinwugou")

    conn =
      WuduWeaponAccept.handle(
        build_conn(npc),
        npc,
        item,
        %{reply_to: self(), from_id: "player:test", from_master_id: npc.id},
        "玩家"
      )

    assert_received %Kalevala.Event{topic: "give/result", data: %{ok: true}}

    assert conn.output
           |> Enum.map(fn
             %Kalevala.Character.Conn.Text{data: d} -> IO.iodata_to_binary(d)
             _ -> ""
           end)
           |> Enum.join() =~ "很好"
  end

  test "何铁手拒收非本门武器", %{hetieshou: npc} do
    item = ItemInstance.new("i4", "wudu:xiang")

    _conn =
      WuduWeaponAccept.handle(
        build_conn(npc),
        npc,
        item,
        %{reply_to: self(), from_id: "player:test"},
        "玩家"
      )

    assert_received %Kalevala.Event{topic: "give/result", data: %{ok: false, reason: reason}}
    assert reason =~ "这种东西"
  end

  test "何铁手拒收同名不同物的 d/wudu/obj/jinfenggou（LPC 只认两个 lonely 路径）", %{hetieshou: npc} do
    # LPC `base_name(ob) != JINWUGOU && base_name(ob) != ZHUSUO`：
    # `/d/wudu/obj/jinfenggou.c` 也叫「金蜈钩」但不在其中，必须走拒绝分支。
    item = ItemInstance.new("i5", "wudu:jinfenggou")

    _conn =
      WuduWeaponAccept.handle(
        build_conn(npc),
        npc,
        item,
        %{reply_to: self(), from_id: "player:test"},
        "玩家"
      )

    assert_received %Kalevala.Event{topic: "give/result", data: %{ok: false, reason: reason}}
    assert reason =~ "这种东西"
  end
end
