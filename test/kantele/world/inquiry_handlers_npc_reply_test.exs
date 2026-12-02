defmodule Kantele.World.InquiryHandlers.NpcReplyTest do
  @moduledoc """
  `Kantele.World.InquiryHandlers.NpcReply` 的 #1045 少林道果服务型问询：

  `dao-guo.c#ask_me` 四步逐条对应——门派门、NPC say、`follow <id>` 双向事件、
  `return "我们走罢！\\n"`（含 set_temp("pending/daoguo_repair", 1)）。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.NpcReply

  defp conn(opts \\ []) do
    family = Keyword.get(opts, :family, %{name: "少林派", generation: 39})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 100},
      stats: %Stats{combat_exp: 2_000_000, shen: 0, skills: %{}},
      family: family,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        pid: self(),
        room_id: "shaolin:twdian",
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.map(fn
      %Conn.Text{data: data} -> data
      %Conn.EventText{text: %Conn.Text{data: data}} -> data
      _ -> ""
    end)
    |> Enum.join()
  end

  defp channel_texts(conn) do
    (conn.private.channel_changes || [])
    |> Enum.map(fn
      {:publish, _channel, %Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp base_config do
    %{"kind" => "npc_reply"}
  end

  defp base_data(opts \\ []) do
    %{
      asker_id: "player:test",
      npc_id: "shaolin:dao_guo",
      npc_pid: Keyword.get(opts, :npc_pid, self()),
      npc_name: "道果禅师",
      npc_room_id: "shaolin:twdian"
    }
  end

  describe "少林派检查" do
    test "family == 少林派：say + follow 双向事件 + set_temp + 返回「我们走罢！」" do
      conn0 = conn()
      result = NpcReply.run(conn0, base_config(), base_data())

      # LPC command("say ...")：NPC 侧房间广播，不写玩家私有 output
      assert channel_texts(result) =~ "道果禅师说道：木人打坏了是吧？ 好吧，我跟你去看看。"

      # LPC command("follow " + ob->query("id"))：NPC 记 leader，玩家登记 follower
      assert_receive %Event{topic: "follow/set-leader", data: %{leader: leader}}
      assert leader.id == "player:test"
      assert leader.pid == self()

      assert_receive %Event{topic: "follow/register", data: %{follower: follower}}
      assert follower.id == "shaolin:dao_guo"
      assert follower.name == "道果禅师"

      # LPC set_temp("pending/daoguo_repair", 1)
      character = result.private.update_character || result.character
      temp = Map.get(character.meta, :temp) || %{}
      assert Map.get(temp, "pending/daoguo_repair") == 1
      assert Map.get(temp, :pending_daoguo_repair) == true

      # LPC return "我们走罢！\n"
      assert String.starts_with?(output_text(result), "我们走罢！\n")
    end

    test "family != 少林派：敬称 + 拒绝文案，不 say / 不 follow / 不设标记" do
      conn0 = conn(family: %{name: "武当派", generation: 35})
      result = NpcReply.run(conn0, base_config(), base_data())

      assert output_text(result) =~ "与本派素无来往，不知此话从何谈起？"
      refute channel_texts(result) =~ "木人打坏了是吧"
      refute_received %Event{topic: "follow/set-leader"}
      refute_received %Event{topic: "follow/register"}

      character = result.private.update_character || result.character
      temp = Map.get(character.meta, :temp) || %{}
      refute Map.get(temp, "pending/daoguo_repair") == 1
      refute Map.get(temp, :pending_daoguo_repair) == true
    end

    test "无 family：返回拒绝文案" do
      conn0 = conn(family: nil)
      result = NpcReply.run(conn0, base_config(), base_data())

      assert output_text(result) =~ "与本派素无来往"
      refute_received %Event{topic: "follow/set-leader"}
    end

    test "npc_pid 缺失：仍按 LPC 顺序 say + reply，但不发 follow 事件" do
      conn0 = conn()
      result = NpcReply.run(conn0, base_config(), base_data(npc_pid: nil))

      assert channel_texts(result) =~ "木人打坏了是吧？ 好吧，我跟你去看看。"
      assert output_text(result) =~ "我们走罢！"
      refute_received %Event{topic: "follow/set-leader"}
      refute_received %Event{topic: "follow/register"}
    end

    test "UCL 覆盖文案优先（family/npc_say/reply/{nl}）" do
      config = %{
        "kind" => "npc_reply",
        "family" => "少林派",
        "npc_say" => "自定义台词",
        "reply" => "自定义返回{nl}"
      }

      result = NpcReply.run(conn(), config, base_data())

      assert channel_texts(result) =~ "道果禅师说道：自定义台词"
      assert String.starts_with?(output_text(result), "自定义返回\n")
    end
  end
end
