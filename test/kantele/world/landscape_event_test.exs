defmodule Kantele.World.LandscapeEventTest do
  use ExUnit.Case, async: true

  alias Kantele.World.LandscapeEvent
  alias Kantele.World.LandscapeEventDaemon

  defp rng_from(values) do
    {:ok, agent} = Agent.start_link(fn -> values end)

    fn _max ->
      Agent.get_and_update(agent, fn
        [head | tail] -> {head, tail}
        [] -> {0, []}
      end)
    end
  end

  defp lpc_now(month, day, hour),
    do: LandscapeEvent.to_lpc_localtime(%{year: 2000, month: month, day: day, hour: hour})

  defp target(opts \\ []) do
    %{
      id: Keyword.get(opts, :id, "player:1"),
      name: Keyword.get(opts, :name, "甲"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "emei:jinding"),
      meta: %{
        stats: %{
          combat_exp: Keyword.get(opts, :combat_exp, 20_000),
          skills: Keyword.get(opts, :skills, %{})
        },
        env: Keyword.get(opts, :env, %{})
      }
    }
  end

  defp player_payloads(actions) do
    Enum.flat_map(actions, fn
      {:player, _target, payload} -> [payload]
      _ -> []
    end)
  end

  defp channel_texts(actions) do
    Enum.flat_map(actions, fn
      {:channel, "rumor", text} -> [text]
      _ -> []
    end)
  end

  describe "LPC 时间键语义" do
    test "at_after 负数为绝对值、非负数为相对量，且不归一化月份/日期" do
      # 本函数接收 LPC 形态（month 0-based）；EX 1-based 时间须先转换。
      now = %{year: 2000, month: 11, day: 31, hour: 23}

      assert LandscapeEvent.at_after(now, {0, 0, 1, -5}) == {2000, 11, 32, 5}
      assert LandscapeEvent.time_key({2000, 11, 32, 5}) == 2_000_113_205
    end

    test "钱塘江首次登记为明年 8 月 17 日 12 时（LPC month 为 0-based）" do
      now = LandscapeEvent.to_lpc_localtime(%{year: 2000, month: 8, day: 1, hour: 9})

      assert LandscapeEvent.create_event(:qiantang, now) == %{
               event: :qiantang,
               at: {2001, 7, 17, 12},
               para: 1
             }
    end

    test "五个事件的首次登记偏移与 LPC 一致" do
      now = LandscapeEvent.to_lpc_localtime(%{year: 2000, month: 1, day: 1, hour: 0})

      assert LandscapeEvent.create_event(:emei, now).at == {2000, 0, 2, 5}
      assert LandscapeEvent.create_event(:huanggs, now).at == {2000, 0, 2, 5}
      assert LandscapeEvent.create_event(:tianchi, now).at == {2000, 0, 2, 1}
      assert LandscapeEvent.create_event(:wuliang, now).at == {2000, 0, 15, 23}
    end
  end

  describe "五个事件的随机分支" do
    test "峨嵋佛光：potential +5000，三技能达 50 时各 +1，并写传闻" do
      result =
        LandscapeEvent.trigger(:emei, nil, lpc_now(1, 2, 5),
          targets: [target()],
          rng: rng_from([0])
        )

      [payload] = player_payloads(result.actions)

      assert payload.effects == [
               {:add_potential, 5000},
               {:set_skill_if_at_least, "buddhism", 50},
               {:set_skill_if_at_least, "mahayana", 50},
               {:set_skill_if_at_least, "lamaism", 50},
               {:record_rumor, "峨嵋佛光", LandscapeEvent.query_detail("峨嵋佛光")}
             ]

      assert channel_texts(result.actions) == [
               "听说峨嵋金顶佛光出现，令人叹为观止，赞叹不已。"
             ]
    end

    test "峨嵋日出：improve_potential(1000 + random(100))" do
      result =
        LandscapeEvent.trigger(:emei, nil, lpc_now(1, 2, 5),
          targets: [target()],
          rng: rng_from([1, 2, 50])
        )

      [payload] = player_payloads(result.actions)
      assert {:improve_potential, 1050} in payload.effects
    end

    test "黄果树激流：combat_exp +5000 / potential +3000" do
      result =
        LandscapeEvent.trigger(:huanggs, nil, lpc_now(1, 2, 5),
          targets: [target()],
          rng: rng_from([0])
        )

      [payload] = player_payloads(result.actions)

      assert {:add_combat_exp, 5000} in payload.effects
      assert {:add_potential, 3000} in payload.effects

      assert channel_texts(result.actions) == [
               "听说黄果树激流澎湃，奇景非凡，无数游人叹羡不已。"
             ]
    end

    test "黄果树瀑布：improve_potential + combat_exp 随机奖励" do
      result =
        LandscapeEvent.trigger(:huanggs, nil, lpc_now(1, 2, 5),
          targets: [target()],
          rng: rng_from([1, 0, 50, 100])
        )

      [payload] = player_payloads(result.actions)

      assert {:improve_potential, 1050} in payload.effects
      assert {:add_combat_exp, 2100} in payload.effects
    end

    test "天池夜空流星：improve_skill(throwing) + 传闻" do
      result =
        LandscapeEvent.trigger(:tianchi, nil, lpc_now(1, 2, 1),
          targets: [target()],
          rng: rng_from([10])
        )

      [payload] = player_payloads(result.actions)
      assert {:lpc_improve_skill, "throwing"} in payload.effects
      assert {:record_rumor, "夜空流星", _detail} = List.last(payload.effects)
    end

    test "无量山仙影：improve_experience(2000 + random(500))" do
      result =
        LandscapeEvent.trigger(:wuliang, nil, lpc_now(1, 15, 23),
          targets: [target()],
          rng: rng_from([10, 1, 100])
        )

      [payload] = player_payloads(result.actions)
      assert {:improve_experience, 2100} in payload.effects
    end

    test "无量山剑舞：combat_exp > 2000000 时不发技能，只发私聊文案" do
      result =
        LandscapeEvent.trigger(:wuliang, nil, lpc_now(1, 15, 23),
          targets: [target(combat_exp: 2_000_001)],
          rng: rng_from([0])
        )

      [payload] = player_payloads(result.actions)

      refute {:lpc_improve_skill, "sword"} in payload.effects

      assert Enum.any?(payload.effects, fn
               {:text, text} -> String.contains?(text, "你心中暗自掂量")
               _ -> false
             end)
    end
  end

  describe "钱塘江三态状态机" do
    test "PROMPT 只发传闻频道，下一拍为次日 18 时 START" do
      now = lpc_now(8, 17, 12)

      result = LandscapeEvent.trigger(:qiantang, 1, now, targets: [target()])

      assert channel_texts(result.actions) == [
               "八月十八又要到了，听说不少人前往钱塘江观潮。"
             ]

      assert result.next == %{
               event: :qiantang,
               at: {2000, 7, 18, 18},
               para: 2
             }
    end

    test "START 对全体播报、按 combat_exp 筛选奖励、下一拍为 1 小时后 END" do
      now = lpc_now(8, 18, 18)
      qualified = target(id: "player:1", name: "甲", combat_exp: 10_000)
      rookie = target(id: "player:2", name: "乙", combat_exp: 9_999)

      result =
        LandscapeEvent.trigger(:qiantang, 2, now,
          targets: [qualified, rookie],
          rng: rng_from([100, 200, 300])
        )

      payloads = player_payloads(result.actions)
      assert length(payloads) == 3

      broadcasts = Enum.take(payloads, 2)
      assert Enum.all?(broadcasts, &String.contains?(&1.text, "潮水如涌一般的向岸边卷来"))

      rewards = Enum.drop(payloads, 2)
      assert length(rewards) == 1
      assert String.contains?(hd(rewards).text, "对武功又有了新的体会")

      assert channel_texts(result.actions) == ["听说八月十八甲、乙等人在钱塘江观潮。"]
      assert result.next.at == {2000, 7, 18, 19}
      assert result.next.para == 3
    end

    test "END 播报退潮并回到下一次年度登记" do
      now = lpc_now(8, 18, 19)

      result = LandscapeEvent.trigger(:qiantang, 3, now, targets: [target()])

      [payload] = player_payloads(result.actions)
      assert payload.text == "潮水渐渐的退了下去，你这才仿佛从梦中醒了过来。\n"
      assert result.next.at == {2001, 7, 17, 12}
      assert result.next.para == 1
    end
  end

  describe "地图册 query_detail" do
    test "九个 topic 均有逐字文本" do
      assert length(LandscapeEvent.rumor_topics()) == 9

      for topic <- LandscapeEvent.rumor_topics() do
        assert is_binary(LandscapeEvent.query_detail(topic))
      end
    end
  end

  describe "LandscapeEventDaemon" do
    test "collect 后到期事件先删除再触发，并写入下一次登记" do
      {:ok, now_agent} = Agent.start_link(fn -> %{year: 2000, month: 1, day: 1, hour: 0} end)
      {:ok, dispatches} = Agent.start_link(fn -> [] end)
      {:ok, channels} = Agent.start_link(fn -> [] end)

      {:ok, pid} =
        LandscapeEventDaemon.start_link(
          name: :anonymous,
          cycle_ms: 1_000_000,
          collect_delay_ms: 1_000_000,
          now: fn -> Agent.get(now_agent, & &1) end,
          rng: rng_from([0]),
          room_loaded?: fn _room_id -> true end,
          find_targets: fn _room_id -> [target()] end,
          dispatch: fn _target, payload ->
            Agent.update(dispatches, &[payload | &1])
            :ok
          end,
          announce: fn channel, text ->
            Agent.update(channels, &[{channel, text} | &1])
            :ok
          end
        )

      on_exit(fn ->
        if Process.alive?(pid), do: GenServer.stop(pid, :normal, 100)
        if Process.alive?(now_agent), do: Agent.stop(now_agent, :normal, 100)
        if Process.alive?(dispatches), do: Agent.stop(dispatches, :normal, 100)
        if Process.alive?(channels), do: Agent.stop(channels, :normal, 100)
      end)

      assert :ok = LandscapeEventDaemon.collect(pid)
      events = LandscapeEventDaemon.query_event_list(pid)
      assert map_size(events) == 5
      assert events.emei.at == {2000, 0, 2, 5}

      Agent.update(now_agent, fn _ -> %{year: 2000, month: 1, day: 2, hour: 5} end)
      assert :ok = LandscapeEventDaemon.tick(pid)

      # 1 月 2 日 05:00 同时到期：emei/huanggs/tianchi（tianchi 定在 01:00）。
      assert length(Agent.get(dispatches, & &1)) == 3
      assert length(Agent.get(channels, & &1)) == 3

      assert Enum.any?(Agent.get(channels, & &1), fn {channel, text} ->
               channel == "rumor" and text =~ "听说峨嵋金顶佛光出现"
             end)

      events = LandscapeEventDaemon.query_event_list(pid)
      assert events.emei.at == {2000, 0, 3, 5}
      assert events.tianchi.at == {2000, 0, 3, 1}

      # 同一时刻再 tick：事件已改期，不再投递。
      assert :ok = LandscapeEventDaemon.tick(pid)
      assert length(Agent.get(dispatches, & &1)) == 3
    end
  end
end
