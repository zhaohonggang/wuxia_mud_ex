defmodule Kantele.World.Story.ChallengeSettlementTest do
  @moduledoc """
  S-05 残余：generate 类摆擂 NPC 的 competitor 伤害门槛、lost()/win() 结算。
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
  alias Kantele.Communication

  setup do
    :ok = Communication.subscribe("rumor", %{}, [])

    on_exit(fn ->
      Communication.unsubscribe("rumor", %{}, [])
    end)

    :ok
  end

  defp challenger(class, opts \\ []) do
    enemy = %{
      id: "player:test",
      pid: self(),
      name: "张三",
      room_id: "test:room"
    }

    combat = %{Combat.new() | competitor: "player:test", enemies: [enemy]}

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "npc:challenger"),
      name: Keyword.get(opts, :name, "天竺人"),
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %NonPlayerMeta{
        zone_id: "test",
        env: %{
          "challenge_class" => class,
          "chat_lost" => "中原武学真是名不虚传。",
          "chat_win" => "中原武林，不堪一击！"
        },
        stats: %Stats{Stats.new() | combat_exp: 3_000_000},
        vitals: %Vitals{
          qi: 900,
          max_qi: 900,
          jing: 300,
          max_jing: 300,
          neili: 600,
          max_neili: 600
        },
        combat: combat
      }
    }
  end

  defp player do
    %Kalevala.Character{
      id: "player:test",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: %Stats{Stats.new() | weiwang: 100},
        combat: Combat.new()
      }
    }
  end

  test "摆擂者只接受 competitor 的伤害" do
    npc = challenger("indian")
    outsider = %{id: "player:outsider", pid: self(), name: "路人", room_id: "test:room"}

    conn =
      CombatEvent.incoming(build_conn(npc), %Event{
        topic: "combat/incoming",
        data: %{attacker: outsider, fighter: nil, jiali_paid: 0}
      })

    refute conn.private.update_character
  end

  test "天竺 lost()：base 奖励 + state/challenge_win + 菩提子赠礼 + rumor" do
    npc = challenger("indian")
    attacker = %{id: "player:test", pid: self(), name: "张三", room_id: "test:room"}

    conn = CombatEvent.resolve_competition_lost(build_conn(npc), npc, attacker)

    assert_receive %Event{
      topic: "combat/enemy-died",
      data: %{
        id: "npc:challenger",
        mark: "state/challenge_win",
        competition: true,
        exp: exp,
        potential: pot,
        drops: drops,
        competition_text: text
      }
    }

    assert exp >= 5_000
    assert pot >= 8_000

    assert drops in [
             ["clone_lib:puti4"],
             ["clone_lib:sheli4"],
             ["liuxi:gift/str2"],
             ["liuxi:gift/int2"],
             ["liuxi:gift/con2"],
             ["liuxi:gift/dex2"]
           ]

    assert text =~ "点经验、"
    assert text =~ "点江湖阅历。"

    assert_receive %Event{
      data: %Event.Message{channel_name: "rumor", text: rumor}
    }

    assert rumor == "听说张三打败了天竺人，捍卫了中原武林的尊严。"

    updated = conn.private.update_character
    assert updated.meta.combat.competitor == nil
    assert updated.meta.vitals.qi == updated.meta.vitals.max_qi
  end

  test "英吉利 lost()：掉宝类赠礼不进 enemy-died drops" do
    npc = challenger("english", name: "英国人")
    attacker = %{id: "player:test", pid: self(), name: "张三", room_id: "test:room"}

    CombatEvent.resolve_competition_lost(build_conn(npc), npc, attacker)

    assert_receive %Event{
                     topic: "combat/enemy-died",
                     data: %{mark: "state/challenge_win"}
                   } = message

    refute Map.has_key?(message.data, :drops)
  end

  test "win()：败者 weiwang 减 1/25，rumor 逐字" do
    killer = %{
      id: "npc:challenger",
      pid: self(),
      name: "田中",
      room_id: "test:room",
      challenge_class: "japanese"
    }

    conn = CombatEvent.resolve_challenger_win(build_conn(player()), killer)

    assert conn.private.update_character.meta.stats.weiwang == 96

    assert_receive %Event{
      data: %Event.Message{channel_name: "rumor", text: rumor}
    }

    assert rumor == "听说张三输给了田中，丢尽了中原武林的脸面。"
  end
end
