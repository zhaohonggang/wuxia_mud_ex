defmodule Kantele.World.QuanzhenZhouCompetitionTest do
  @moduledoc """
  GAP #968：周伯通 accept_fight 四门、competition competitor 状态与 lost 奖励落点。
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
  alias Kantele.Npc.EngageRule

  @mark "can_learn/zuoyou-hubo/zhou"

  defp npc(opts \\ []) do
    %Kalevala.Character{
      id: "npc:zhou",
      name: "周伯通",
      pid: self(),
      room_id: "test:room",
      meta: %NonPlayerMeta{
        combat: Keyword.get(opts, :combat, Combat.new()),
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 6_000,
            max_qi: 6_000,
            jing: 4_000,
            max_jing: 4_000,
            neili: 7_000,
            max_neili: 7_000
          })
      }
    }
  end

  defp player(opts \\ []) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "test:room",
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: %Stats{combat_exp: Keyword.get(opts, :exp, 600_000), potential: 100},
        marks: Keyword.get(opts, :marks, %{})
      }
    }
  end

  defp engage_meta do
    %{
      engage: %{
        fight: %{
          accept: true,
          handler: "Kantele.NPC.ZhouBotong",
          competition: true,
          msg: nil
        }
      }
    }
  end

  test "competition=true 且等级足够 → allow，房间侧转 duel" do
    assert EngageRule.competition?(engage_meta(), "fight")
    assert :allow = EngageRule.decide(engage_meta(), "fight", "周伯通", npc(), player())
  end

  test "经验不足 / 已会标记 → 分别拒绝与 allow" do
    assert {:deny, ""} =
             EngageRule.decide(engage_meta(), "fight", "周伯通", npc(), player(exp: 499_999))

    assert :allow =
             EngageRule.decide(
               engage_meta(),
               "fight",
               "周伯通",
               npc(),
               player(marks: %{@mark => 1})
             )
  end

  test "duel 开战给 NPC 写 competitor" do
    enemy = %{id: "player:test", pid: self(), name: "测试玩家", room_id: "test:room"}

    conn =
      CombatEvent.start(build_conn(npc()), %Event{
        topic: "combat/start",
        data: %{enemy: enemy, initiator_id: "player:test", type: "duel"}
      })

    updated = conn.private.update_character
    assert updated.meta.combat.competitor == "player:test"
  end

  test "competition_lost：发奖励事件并复位 NPC" do
    enemy = %{id: "player:test", pid: self(), name: "测试玩家", room_id: "test:room"}
    combat = %{Combat.new() | competitor: "player:test", enemies: [enemy]}
    npc = npc(combat: combat)
    conn = CombatEvent.resolve_competition_lost(build_conn(npc), npc, player())

    assert_receive %Event{
      topic: "combat/enemy-died",
      data: %{id: "npc:zhou", mark: @mark, competition: true, exp: exp, score: score}
    }

    assert exp >= 20_000
    assert score >= 800

    updated = conn.private.update_character
    assert updated.meta.combat.competitor == nil
    assert updated.meta.vitals.qi == updated.meta.vitals.max_qi
  end

  test "competition 奖励：exp/potential/score/weiwang + 左右互搏 mark + 文案" do
    enemy = %{id: "npc:zhou", pid: self(), name: "周伯通", room_id: "test:room"}
    conn0 = build_conn(player())
    conn0 = put_in(conn0.character.meta.combat, %{Combat.new() | enemies: [enemy]})

    conn =
      CombatEvent.enemy_died(conn0, %Event{
        topic: "combat/enemy-died",
        data: %{
          id: "npc:zhou",
          name: "周伯通",
          exp: 20_000,
          potential: 2_000,
          score: 800,
          weiwang: 800,
          mark: @mark,
          competition: true,
          competition_text: "周伯通同意传授你「左右互搏」。\n"
        }
      })

    updated = conn.private.update_character
    assert updated.meta.stats.combat_exp == 620_000
    assert updated.meta.stats.potential == 2_100
    assert updated.meta.stats.score == 800
    assert updated.meta.stats.weiwang == 800
    assert updated.meta.marks[@mark] == 1

    text =
      conn.output
      |> Enum.map(fn
        %Kalevala.Character.Conn.Text{data: data} -> IO.iodata_to_binary(data)
        _ -> ""
      end)
      |> Enum.join()

    assert text =~ "周伯通同意传授你「左右互搏」。"
  end
end
