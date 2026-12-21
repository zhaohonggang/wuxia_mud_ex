defmodule Kantele.NPC.YanluoQuestTest do
  @moduledoc """
  十殿阎罗 `ask_quest()` 定向测试（A-5-d，UCL 8 个 `quest` 问询占位）。

  覆盖 LPC `d/death/npc/yanluo.c:154-196` 的七道门、`message_vision/say/whisper`
  文案、`set_temp("to_answer")` 与 `do_accept()` 的任务落地。
  """

  use ExUnit.Case, async: false

  import Kalevala.ConnTest

  alias Kantele.Character.AcceptCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals
  alias Kantele.NPC.Yanluo
  alias Kantele.Quest

  @room "death:youmingdian"

  defp asker(opts \\ []) do
    %Kalevala.Character{
      id: "player-yanluo",
      name: "测试玩家",
      pid: self(),
      room_id: @room,
      attributes: %{},
      inventory: [],
      meta: %PlayerMeta{
        vitals: %Vitals{qi: 5000, max_qi: 5000, jing: 2000, max_jing: 2000},
        env: Keyword.get(opts, :env, %{ghost: true}),
        stats: %{combat_exp: Keyword.get(opts, :combat_exp, 20_000_000)},
        temp: Keyword.get(opts, :temp, %{}),
        quests: Keyword.get(opts, :quests, Quest.new())
      }
    }
  end

  defp npc, do: %{id: "death:yanluo", name: "十殿阎罗", room_id: @room}

  describe "ask_specs 覆盖 LPC 八个 ask_quest 别名" do
    test "锁阳丹/炼制/炼丹/任务/交差/期限/原料/药引 全部注册" do
      specs = Yanluo.ask_specs()

      for keyword <- ~w(锁阳丹 炼制 炼丹 任务 交差 期限 原料 药引) do
        assert is_map(specs[keyword]), "缺少 ask_quest 别名 #{keyword}"
        assert is_function(specs[keyword].check)
        assert is_function(specs[keyword].execute)
      end
    end
  end

  describe "ask_quest 七道门（LPC 原序）" do
    test "to_answer 期间重复问：别再罗嗦" do
      asker = asker(temp: %{yanluo_quest: %{npc_id: "death:yanluo"}})
      assert {:error, "你这人怎么这么罗嗦，到底干还是不干啊？"} = Yanluo.check(asker, npc(), "交差")
    end

    test "任务已办：上次的事情真是多谢谢你了" do
      {:ok, quests} = Quest.set_solved(Quest.new(), %{file: "hell_quest/锁阳丹"})
      assert {:error, "上次的事情真是多谢谢你了。"} = Yanluo.check(asker(quests: quests), npc(), "任务")
    end

    test "任务在办：原料备齐了吗" do
      {:ok, quests} = Quest.set_todo(Quest.new(), %{file: "hell_quest/锁阳丹", item: []})

      assert {:error, "我要的原料你都备齐了吗？你这人怎么这么罗嗦？"} = Yanluo.check(asker(quests: quests), npc(), "原料")
    end

    test "阳人（非幽灵且非巫师）拒绝" do
      asker = asker(env: %{ghost: false})
      assert {:error, "咦？阳人怎么到这里来了？"} = Yanluo.check(asker, npc(), "炼丹")
    end

    test "combat_exp 不足 10000000 拒绝" do
      assert {:error, "……唉……你能力太低了，是帮不了我的。"} =
               Yanluo.check(asker(combat_exp: 9_999_999), npc(), "期限")
    end

    test "合格幽灵放行" do
      assert :ok = Yanluo.check(asker(), npc(), "锁阳丹")
    end
  end

  describe "ask_quest 发问与 do_accept" do
    test "execute 写 to_answer 临时状态并返回 silent 回执" do
      assert {:ok, :silent, character} = Yanluo.execute(asker(), npc(), "药引")

      assert %{npc_id: "death:yanluo", stage: :to_answer} =
               PlayerMeta.get_temp(character.meta, :yanluo_quest)
    end

    test "accept_quest 落地任务并清 to_answer" do
      asker = asker(temp: %{yanluo_quest: %{npc_id: "death:yanluo", room_id: @room}})

      assert {:ok, accepted} = Yanluo.accept_quest(asker)
      assert Map.has_key?(Quest.get_todo_list(accepted.meta.quests), "hell_quest/锁阳丹")
      refute PlayerMeta.get_temp(accepted.meta, :yanluo_quest)
    end

    test "accept_quest 非阎罗 pending 时 passthrough" do
      assert :passthrough = Yanluo.accept_quest(asker())
    end

    test "AcceptCommand 优先处理阎罗 accept" do
      player = asker(temp: %{yanluo_quest: %{npc_id: "death:yanluo", room_id: @room}})
      conn = AcceptCommand.run(build_conn(player), %{})

      assert_receive {:room_message, msg}
      assert msg =~ "你决定帮助十殿阎罗寻找锁阳丹的四种原料。"

      updated = conn.private.update_character || conn.character
      assert Map.has_key?(Quest.get_todo_list(updated.meta.quests), "hell_quest/锁阳丹")
    end
  end
end
