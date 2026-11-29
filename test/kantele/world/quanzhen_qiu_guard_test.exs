defmodule Kantele.World.QuanzhenQiuGuardTest do
  @moduledoc """
  GAP #970：丘处机 greeting 分支与 check_body 动态强化。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.CombatChat
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.NPC.QiuChuji
  alias Kantele.World.NpcGreeting

  defp npc(opts \\ []) do
    %Kalevala.Character{
      id: "npc:qiu",
      name: "丘处机",
      pid: self(),
      room_id: "test:room",
      meta: %NonPlayerMeta{
        aliases: ["quanzhen_qiu", "qiu chuji", "qiu", "chuji"],
        combat:
          Keyword.get(opts, :combat, %{
            Combat.new()
            | equipped: %{weapon: %{name: "长剑"}}
          }),
        vitals:
          Keyword.get(opts, :vitals, %Vitals{
            qi: 1_000,
            max_qi: 5_000,
            jing: 2_000,
            max_jing: 4_000,
            neili: 500,
            max_neili: 5_000
          }),
        stats: %Stats{mapped: %{"sword" => "quanzhen-jian"}},
        chat_msg_combat: ["perform sword.ding", "recover"]
      }
    }
  end

  defp player(opts) do
    %Kalevala.Character{
      id: "player:test",
      name: "测试玩家",
      pid: self(),
      room_id: "test:room",
      meta: %PlayerMeta{
        stats: %Stats{shen: Keyword.get(opts, :shen, 0)},
        family: Keyword.get(opts, :family)
      }
    }
  end

  test "同门不问候；非本门善人警告；恶人接招" do
    assert :skip = NpcGreeting.greet(npc(), player(family: %{name: "全真教"}))

    assert {:say, [hmm, warn]} = NpcGreeting.greet(npc(), player(shen: 0))
    assert hmm =~ "哼了一声"
    assert warn =~ "这里是本教重地"

    assert {:say, [line], {:kill, _player}} = NpcGreeting.greet(npc(), player(shen: -600))
    assert line =~ "你这魔头"
  end

  test "check_body 在半血以下强化 neili 并切 tonggui-jian" do
    npc = npc()
    conn = QiuChuji.check_body(build_conn(npc), npc)
    updated = conn.private.update_character

    assert updated.meta.vitals.neili == 6_500
    assert updated.meta.vitals.max_neili == 6_500
    assert updated.meta.stats.mapped["sword"] == "tonggui-jian"
    assert updated.meta.chat_msg_combat == ["perform sword.fen", "recover"]
  end

  test "check_body 无武器不强化" do
    npc = npc(combat: Combat.new())
    conn = QiuChuji.check_body(build_conn(npc), npc)

    assert conn.private.update_character == nil
  end

  test "CombatChat 识别 check_body 专用载荷" do
    assert CombatChat.classify("check_body") == :check_body
  end
end
