defmodule Kantele.Character.CombatChatTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.Combat
  alias Kantele.Character.CombatChat
  alias Kantele.Character.EmoteCommand
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  describe "classify/1（GAP #954）" do
    test "显式命令前缀" do
      assert CombatChat.classify("perform sword.hua") == {:perform, "sword.hua"}
      assert CombatChat.classify("exert recover") == {:exert, "recover"}
      assert CombatChat.classify("yun shield") == {:exert, "shield"}
      assert CombatChat.classify("wield changjian") == {:wield, "changjian"}
      assert CombatChat.classify("unwield jili") == {:unwield, "jili"}

      assert CombatChat.classify("prepare finger.nianhua-zhi") ==
               {:prepare, "finger.nianhua-zhi"}
    end

    test "转换器降级后的裸绝招载荷" do
      assert CombatChat.classify("sword.hua") == {:perform, "sword.hua"}
      assert CombatChat.classify("strike.zhen twice") == {:perform, "strike.zhen twice"}

      assert CombatChat.classify("strike.fei and strike.hui") ==
               {:perform, "strike.fei and strike.hui"}
    end

    test "裸运功函数名" do
      for function <-
            ~w(recover powerup shield heal regenerate dispel freeze freezing shengang hup) do
        assert CombatChat.classify(function) == {:exert, function}
      end
    end

    test "表情与普通台词" do
      assert CombatChat.classify("haha") == {:emote, "haha"}
      assert CombatChat.classify("官兵喝道：大胆刁民，竟敢造反不成？") == :say
      assert CombatChat.classify("E)7r=P5@#:I1HKDD#!I1HKDD#!") == :say
      assert CombatChat.classify("") == :say
    end
  end

  test "haha 已注册为可直接输入的表情命令" do
    assert {:ok, parsed} = Kantele.Character.Commands.parse("haha")
    assert parsed.module == EmoteCommand
  end

  test "run/3 执行 haha 时按 emote 广播而不是 say" do
    npc = %Kalevala.Character{
      id: "npc-1",
      name: "张无忌",
      room_id: "test:room",
      meta: %NonPlayerMeta{}
    }

    conn = build_conn(npc)
    conn = CombatChat.run(conn, npc, "haha")

    assert [{:publish, "rooms:test:room", event, opts, _error_fun}] = conn.private.channel_changes

    assert event.data.type == "emote"
    assert event.data.text == "「哈哈哈」大笑几声。"
    assert opts[:character].name == "张无忌"
  end

  test "run/3 把裸 recover 还原为运功命令并写回角色" do
    vitals = %{Vitals.new() | qi: 100, max_qi: 150, neili: 200, max_neili: 200}

    character = %Kalevala.Character{
      id: "npc-2",
      name: "张无忌",
      room_id: "test:room",
      meta: %PlayerMeta{
        vitals: vitals,
        stats: Stats.new(),
        combat: Combat.new()
      }
    }

    conn = build_conn(character)
    conn = CombatChat.run(conn, character, "recover")

    assert updated = conn.private.update_character
    assert updated.meta.vitals.qi > 100

    assert Enum.any?(conn.private.channel_changes, fn
             {:publish, "rooms:test:room", event, _opts, _error_fun} ->
               event.data.type == "combat"

             _ ->
               false
           end)
  end
end
