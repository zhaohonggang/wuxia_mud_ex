defmodule Kantele.Character.ChannelEventFilterTest do
  @moduledoc """
  P0-3 投递过滤定向测试（`ChannelEvent.delivered?/2`，对应 LPC
  `feature/message.c` 的 tune 检查 + `channeld.c filter_listener/3`）。

  直接调 `delivered?(event, character)` 纯判定（event 为
  `%Kalevala.Event{data: %Message{}}`）；echo 渲染面的 prompt 不崩回归
  由既有 channel_event_test 覆盖，此处只验判定矩阵。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.ChannelEvent
  alias Kalevala.Event
  alias Kalevala.Event.Message

  @vitals %{qi: 88, max_qi: 150, jing: 66, max_jing: 120, neili: 44, max_neili: 200}

  defp player(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player:1"),
      name: Keyword.get(opts, :name, "张三"),
      brain: nil,
      inventory: [],
      room_id: "test:room",
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %{
        vitals: @vitals,
        channels: Keyword.get(opts, :channels, []),
        env: Keyword.get(opts, :env, %{}),
        family: Keyword.get(opts, :family, nil),
        league: Keyword.get(opts, :league, nil)
      }
    }
  end

  defp speaker_party(name) do
    player(id: "speaker:1", name: "李四", env: %{"party/party_name" => name})
  end

  defp event(channel, meta, type, speaker) do
    %Event{
      acting_character: nil,
      from_pid: self(),
      topic: Message,
      data: %Message{
        channel_name: channel,
        character: speaker || player(id: "speaker:1", name: "李四"),
        id: Message.generate_id(),
        text: "消息内容",
        type: type,
        meta: meta
      }
    }
  end

  describe "tune 过滤（feature/message.c 通道子类检查）" do
    test "未 tune 的 chat 不投递" do
      refute ChannelEvent.delivered?(
               event("chat", %{listen_verb: "chat"}, "speech", nil),
               player(channels: [])
             )
    end

    test "已 tune 频道投递" do
      assert ChannelEvent.delivered?(
               event("chat", %{listen_verb: "chat"}, "speech", nil),
               player(channels: ["chat"])
             )
    end

    test "ultra 需 tune ultra（listen_verb 与发布频道 chat 分离）" do
      ev = event("chat", %{listen_verb: "ultra"}, "speech", nil)
      refute ChannelEvent.delivered?(ev, player(channels: ["chat"]))
      assert ChannelEvent.delivered?(ev, player(channels: ["ultra"]))
    end

    test "extra 频道（general/waidi）绕 tune 直接投递" do
      assert ChannelEvent.delivered?(event("general", %{}, "speech", nil), player())
      assert ChannelEvent.delivered?(event("waidi", %{}, "speech", nil), player())
    end
  end

  describe "族群过滤（filter_listener）" do
    test "party 无帮听者不收同帮消息" do
      ev = event("party", %{listen_verb: "party"}, "speech", speaker_party("丐帮"))
      refute ChannelEvent.delivered?(ev, player(channels: ["party"]))
    end

    test "party 同帮投递" do
      listener = player(channels: ["party"], env: %{"party/party_name" => "丐帮"})
      ev = event("party", %{listen_verb: "party"}, "speech", speaker_party("丐帮"))
      assert ChannelEvent.delivered?(ev, listener)
    end

    test "party 异帮拒绝" do
      listener = player(channels: ["party"], env: %{"party/party_name" => "少林"})
      ev = event("party", %{listen_verb: "party"}, "speech", speaker_party("丐帮"))
      refute ChannelEvent.delivered?(ev, listener)
    end

    test "wiz 频道需 wiz_level >= 3" do
      ev = event("wiz", %{listen_verb: "wiz"}, "speech", nil)

      # Access.wiz_level/1 只对 %Kalevala.Character{} 取 attributes（plain map 落 0）；
      # 生产中的 listener 恒为 struct，此处按生产形态构造
      wiz_listener = fn level ->
        %Kalevala.Character{
          id: "player:1",
          name: "张三",
          room_id: "test:room",
          attributes: %{"wiz_level" => level},
          meta: %{
            vitals: @vitals,
            channels: ["wiz"],
            env: %{},
            family: nil,
            league: nil
          }
        }
      end

      refute ChannelEvent.delivered?(ev, wiz_listener.(2))
      assert ChannelEvent.delivered?(ev, wiz_listener.(3))
    end

    test "family 同门派投递、异门派拒绝" do
      listener = player(channels: ["family"], family: %{name: "武当"})
      same = player(id: "s:1", name: "赵六", family: %{name: "武当"})
      diff = player(id: "s:2", name: "孙七", family: %{name: "少林"})

      assert ChannelEvent.delivered?(
               event("family", %{listen_verb: "family"}, "speech", same),
               listener
             )

      refute ChannelEvent.delivered?(
               event("family", %{listen_verb: "family"}, "speech", diff),
               listener
             )
    end

    test "shout 绕 tune 与族群门全服投递" do
      ev = %Event{
        acting_character: nil,
        from_pid: self(),
        topic: Message,
        data: %Message{
          channel_name: "shout",
          character: player(id: "s:1", name: "王五"),
          id: Message.generate_id(),
          text: "听到了吗",
          type: "shout",
          meta: %{
            who: "王五",
            who_kind: "shout",
            character_id: "s:1"
          }
        }
      }

      assert ChannelEvent.delivered?(ev, player())
    end

    test "announcement 直接投递" do
      assert ChannelEvent.delivered?(event("sys", %{}, "announcement", nil), player())
    end
  end
end
