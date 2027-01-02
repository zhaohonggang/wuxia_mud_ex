defmodule Kantele.World.GaibangCompetitionLostTest do
  @moduledoc """
  任务 #285：丐帮简长老 fight.h:lost() 链。

  LPC 原文（kungfu/class/gaibang/fight.h:127-140）：
    me = query_competitor();
    me->set_temp("newtitle", query("title"));
    me->set_temp("have_cloth", 1);
    ob = new("/d/gaibang/npc/obj/po-bu");
    ob->set("owner", me->name(1));
    ob->set("from", this_object()->name(1));
    ob->move(this_object());
    command("say 厉害，厉害。既然你胜过了我，这块破布就拿去吧。");
    command("give po bu to " + me->query("id"));
    ::lost();

  ex 侧：competition_lost/3 分支 gaibang_competition_lost/3（NPC 进程：广播 say、
  复位竞争状态、向挑战者发 combat/enemy-died gaibang_lost: true），
  enemy_died/2 分支（玩家进程：落地 temp.newtitle/have_cloth、发放 gaibang:po_bu，
  meta.owner/me->name(1)、meta.from/this_object()->name(1)）。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.CombatEvent
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp npc(opts \\ []) do
    %Kalevala.Character{
      id: "clone_lib:gaibang_jian",
      name: "简长老",
      pid: self(),
      room_id: "gaibang:dating",
      meta: %NonPlayerMeta{
        title: "丐帮九袋长老",
        combat: Keyword.get(opts, :combat, Combat.new()),
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 100,
            max_qi: 4200,
            jing: 100,
            max_jing: 3500,
            neili: 100,
            max_neili: 4500
          })
      }
    }
  end

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "gaibang:dating",
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: %Stats{combat_exp: 600_000, potential: 100},
        temp: %{}
      }
    }
  end

  test "gaibang_jian? 识别简长老（title = 丐帮九袋长老）" do
    assert CombatEvent.gaibang_jian?(npc())
    refute CombatEvent.gaibang_jian?(player())
  end

  test "competition_lost：简长老战败，广播 say + 复位竞争状态 + 向挑战者发事件" do
    enemy = %{id: "player:test", pid: self(), name: "测试玩家", room_id: "gaibang:dating"}
    combat = %{Combat.new() | competitor: "player:test", enemies: [enemy]}
    npc = npc(combat: combat)
    conn = CombatEvent.resolve_competition_lost(build_conn(npc), npc, player())

    # NPC 竞争状态被复位
    updated = conn.private.update_character
    assert updated.meta.combat.competitor == nil
    assert updated.meta.vitals.qi == updated.meta.vitals.max_qi

    # 向挑战者进程发送 combat/enemy-died（gaibang_lost: true）
    assert_receive %Event{
      topic: "combat/enemy-died",
      data: %{
        gaibang_lost: true,
        newtitle: "丐帮九袋长老",
        have_cloth: 1,
        item_id: "gaibang:po_bu",
        item_owner: "测试玩家",
        item_from: "简长老"
      }
    }
  end

  test "enemy_died gaibang_lost：玩家进程落地 temp + 发放破布（owner/from）" do
    # 确保 gaibang:po_bu 在物品缓存中（生产环境由 loader 启动时加载）
    Kantele.World.Items.put("gaibang:po_bu", %{id: "gaibang:po_bu", name: "破布"})

    conn0 = build_conn(player())

    conn =
      CombatEvent.enemy_died(
        conn0,
        %Event{
          topic: "combat/enemy-died",
          data: %{
            id: "clone_lib:gaibang_jian",
            name: "简长老",
            gaibang_lost: true,
            newtitle: "丐帮九袋长老",
            have_cloth: 1,
            item_id: "gaibang:po_bu",
            item_owner: "测试玩家",
            item_from: "简长老"
          }
        }
      )

    updated = conn.private.update_character

    # temp 标记落地
    assert updated.meta.temp["newtitle"] == "丐帮九袋长老"
    assert updated.meta.temp["have_cloth"] == 1

    # 破布入包，meta.owner = 玩家名，meta.from = NPC 名
    po_bu =
      Enum.find(updated.inventory, fn inst ->
        inst.item_id == "gaibang:po_bu"
      end)

    refute is_nil(po_bu)
    assert po_bu.meta["owner"] == "测试玩家"
    assert po_bu.meta["from"] == "简长老"

    # 输出文案
    text =
      conn.output
      |> Enum.map(fn
        %Kalevala.Character.Conn.Text{data: data} -> IO.iodata_to_binary(data)
        _ -> ""
      end)
      |> Enum.join()

    assert text =~ "你获得了一块破布"
  end

  test "enemy_died gaibang_lost：物品定义缺失时不动库存" do
    conn0 = build_conn(player())

    conn =
      CombatEvent.enemy_died(
        conn0,
        %Event{
          topic: "combat/enemy-died",
          data: %{
            id: "clone_lib:gaibang_jian",
            name: "简长老",
            gaibang_lost: true,
            newtitle: "丐帮九袋长老",
            have_cloth: 1,
            item_id: "gaibang:nonexistent",
            item_owner: "测试玩家",
            item_from: "简长老"
          }
        }
      )

    updated = conn.private.update_character
    assert updated.meta.temp["newtitle"] == "丐帮九袋长老"
    assert updated.meta.temp["have_cloth"] == 1
    refute Enum.any?(updated.inventory, &(&1.item_id == "gaibang:nonexistent"))
  end
end
