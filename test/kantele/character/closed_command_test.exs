defmodule Kantele.Character.ClosedCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest
  import Kalevala.Character.Conn

  alias Kalevala.Character
  alias Kalevala.Event
  alias Kantele.Character.Closed
  alias Kantele.Character.ClosedCommand
  alias Kantele.Character.ClosedStepEvent
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Communication
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @short_desc "盘膝而坐，正在瞑目闭关修炼。"
  @now 1_700_000_000

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 5000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jing: Keyword.get(opts, :max_jing, 5000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000)
    }

    stats = %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      mapped: Keyword.get(opts, :mapped, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      potential: Keyword.get(opts, :potential, 0),
      learned_points: Keyword.get(opts, :learned_points, 0),
      weiwang: Keyword.get(opts, :weiwang, 0)
    }

    env =
      if Keyword.get(opts, :ultrap, false),
        do: %{"opinion/ultra" => 1},
        else: Keyword.get(opts, :env, %{})

    temp =
      Map.merge(
        %{},
        Keyword.get(opts, :temp, %{})
      )

    %Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: Keyword.get(opts, :room_id, "test:room"),
      inventory: [],
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Keyword.get(opts, :combat, Combat.new()),
        family: Keyword.get(opts, :family, nil),
        env: env,
        temp: temp,
        short_desc: Keyword.get(opts, :short_desc, nil)
      }
    }
  end

  defp busy_combat, do: %{Combat.new() | busy: 5}

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp updated_character(conn), do: conn.private.update_character || conn.character

  defp with_room_flags(conn, flags),
    do: Map.put(conn, :private, Map.put(conn.private, :closed_room_flags, flags))

  defp set_private(conn, key, value),
    do: Map.put(conn, :private, Map.put(conn.private, key, value))

  defp safe_room_conn(character) do
    character
    |> build_conn()
    |> with_room_flags(["no_fight", "sleep_room"])
  end

  # §61 同款：取 {文本, opts} 形式的房间广播与 rumor 发布原文
  defp room_broadcasts(conn) do
    Enum.flat_map(conn.private.channel_changes || [], fn
      {:publish, "rooms:test:room", %Event{data: %{text: text, meta: meta}}, opts, _fun} ->
        [{text, broadcast_opts(opts, meta)}]

      {:publish, "rooms:test:room", %Event{data: %{text: text}}, opts, _fun} ->
        [{text, broadcast_opts(opts, nil)}]

      {:publish, "rooms:test:room", text, opts, _fun} when is_binary(text) ->
        [{text, broadcast_opts(opts, nil)}]

      _ ->
        []
    end)
  end

  # rumor 走 Communication.announce/2 → ETS 频道表 GenServer.call →
  # 向订阅者 pid 直投 %Event{}（不经 conn.private.channel_changes，
  # 那是 Conn.publish_message 的玩家自投通道）；订阅本测试进程后
  # 从邮箱收集（announce 同步 GenServer.call，先订阅即可靠断言）。
  defp subscribe_rumor(pid) do
    assert Communication.subscribe("rumor", pid, []) == :ok
  end

  defp collect_rumor_texts(timeout) do
    receive do
      %Event{data: %Kalevala.Event.Message{channel_name: "rumor", text: text}} ->
        [text | collect_rumor_texts(0)]
    after
      timeout -> []
    end
  end

  defp rumor_texts(conn), do: collect_rumor_texts(300) ++ conn_rumor_texts(conn)

  defp conn_rumor_texts(conn) do
    Enum.flat_map(conn.private.channel_changes || [], fn
      {:publish, "rumor", %Event{data: %Kalevala.Event.Message{text: text}}, _opts, _fun} ->
        [text]

      {:publish, "rumor", %Event{data: %{text: text}}, _opts, _fun} ->
        [text]

      {:publish, "rumor", text, _opts, _fun} when is_binary(text) ->
        [text]

      _ ->
        []
    end)
  end

  defp broadcast_opts(opts, event_meta) do
    cond do
      is_map(event_meta) and map_size(event_meta) > 0 -> Map.to_list(event_meta)
      is_list(opts) -> opts
      true -> []
    end
  end

  defp exclude_actor?(opts), do: Keyword.get(opts, :exclude_actor, false) == true

  # ---------------------------------------------------------------------------
  # Closed.gate/1（与房间无关的八条）
  # ---------------------------------------------------------------------------

  describe "Closed.gate/1 门槛" do
    test "非大宗师拒绝（LPC ultrap 门槛第一条）" do
      p = player(potential: 20000)
      assert Closed.gate(p) == {:error, "你还没有到大宗师的境界，还是好好学习锻炼吧。\n"}
    end

    test "巫师拒绝（LPC wizardp 条）" do
      p = player(ultrap: true, potential: 20000, attributes: %{"wiz_level" => 1})
      assert Closed.gate(p) == {:error, "巫师闭什么关？\n"}
    end

    test "忙碌时拒绝（LPC busy 条文案无叹号）" do
      p = player(combat: busy_combat(), ultrap: true, potential: 20000)
      assert Closed.gate(p) == {:error, "你现在正忙着呢。\n"}
    end

    test "潜能不足拒绝（文案与 LPC 原句一致，无后缀）" do
      p = player(ultrap: true, potential: 5000)
      assert Closed.gate(p) == {:error, "你的潜能不够，没法闭关修行。\n"}
    end

    test "气不足拒绝" do
      p = player(ultrap: true, potential: 20000, qi: 1000, max_qi: 5000)
      assert Closed.gate(p) == {:error, "你现在的气太少了，无法静心闭关。\n"}
    end

    test "精不足拒绝" do
      p = player(ultrap: true, potential: 20000, jing: 1000, max_jing: 5000)
      assert Closed.gate(p) == {:error, "你现在的精太少了，无法静心闭关。\n"}
    end

    test "max_neili 不足 4000 拒绝（LPC 条）" do
      p = player(ultrap: true, potential: 20000, max_neili: 3000, neili: 3000)

      assert Closed.gate(p) ==
               {:error, "你觉得内力颇有不足，看来目前还难以进行长时间的闭关修炼。\n"}
    end

    test "内力不足 90% 拒绝（LPC 条）" do
      p = player(ultrap: true, potential: 20000, max_neili: 10000, neili: 5000)
      assert Closed.gate(p) == {:error, "你现在的内力太少了，无法静心闭关。\n"}
    end

    test "全部满足通过" do
      p = player(ultrap: true, potential: 20000)
      assert Closed.gate(p) == {:ok, p}
    end
  end

  # ---------------------------------------------------------------------------
  # Closed.tick/3（墙钟门 + 一轮转化）
  # ---------------------------------------------------------------------------

  describe "Closed.tick/3 每拍转化" do
    test "潜能耗尽返回 done" do
      p = player(ultrap: true, potential: 0, learned_points: 0, temp: %{"last_closing" => @now})
      assert {:done, _char, []} = Closed.tick(p, @now, fn _ -> 0 end)
    end

    test "未满 PERIOD（864 秒）不产出返回 wait" do
      p =
        player(
          ultrap: true,
          potential: 20000,
          learned_points: 0,
          temp: %{"last_closing" => @now}
        )

      assert {:wait, ^p, []} = Closed.tick(p, @now + 863, fn _ -> 0 end)
    end

    test "时钟回拨重置时间戳且不产出" do
      p =
        player(
          ultrap: true,
          potential: 20000,
          learned_points: 0,
          temp: %{"last_closing" => @now}
        )

      assert {:wait, new_char, []} = Closed.tick(p, @now - 10, fn _ -> 0 end)
      assert PlayerMeta.get_temp(new_char.meta, "last_closing") == @now - 10
      assert new_char.meta.stats.learned_points == 0
    end

    test "满一轮：潜能消耗 + exp + cognize 因子 + 技能感悟 +1" do
      p =
        player(
          ultrap: true,
          potential: 20000,
          learned_points: 0,
          combat_exp: 100,
          int: 100,
          skills: %{
            "sword" => 300,
            "force" => 300,
            "martial-cognize" => 500
          },
          temp: %{"last_closing" => @now - 864}
        )

      # rng 恒 0：潜能 20000 中消耗 50；messages 不含闭关修炼中
      {:ok, new_char, msgs} = Closed.tick(p, @now, fn _ -> 0 end)
      stats = new_char.meta.stats

      assert stats.learned_points == 50
      # exp_inc = (50+0) * (100+500) / 500 * (100+100) / 100 = 60*200/100 = 120
      assert stats.combat_exp == 220
      # martial-cognize 感悟 +1（经验点口径）+ 随机感悟池可能同选 cognize
      # （池含 cognize 本身，非 martial 型外的全部候选；cognize module
      # valid_enable 默认 false、parry/dodge 皆 false → 入选）
      assert stats.skills["martial-cognize"] in [501, 502]
      # 随机感悟只 +1 一项：force/sword/cognize 三选一
      selected_total =
        stats.skills["force"] + stats.skills["sword"] + stats.skills["martial-cognize"]

      assert selected_total in [300 + 300 + 501, 300 + 300 + 502]
      assert stats.skills["sword"] == 300
      assert Enum.any?(msgs, &String.contains?(word(&1), "有所感悟"))
      assert PlayerMeta.get_temp(new_char.meta, "last_closing") == @now
    end

    test "感悟文案带 HIY 色标（LPC 原文 HIY … NOR）" do
      # rng 按调用序：cost(100)->50? 不取关键值；修炼中(10)->1(不中)，
      # neili(100)->50(不中), jingli(100)->50(不中), exp(100)->0, 选技能(1)->0
      p =
        player(
          ultrap: true,
          potential: 20000,
          combat_exp: 10_000_000,
          skills: %{"sword" => 300},
          temp: %{"last_closing" => @now - 864}
        )

      rng = sequence_rng([0, 1, 50, 50, 0, 0])
      {:ok, _char, msgs} = Closed.tick(p, @now, rng)
      assert Enum.any?(msgs, &String.starts_with?(&1, "\e[1;33m"))
    end

    test "等级 <200 的技能不入感悟池" do
      p =
        player(
          ultrap: true,
          potential: 20000,
          skills: %{"sword" => 199},
          temp: %{"last_closing" => @now - 864}
        )

      {:ok, new_char, msgs} = Closed.tick(p, @now, fn _ -> 0 end)
      assert new_char.meta.stats.skills["sword"] == 199
      refute Enum.any?(msgs, &String.contains?(&1, "有所感悟"))
    end

    test "4% 骰中且上限未满时内力/精力领悟文案与抬上限" do
      # max_neili/max_jingli 低于现行 Limit（force=40 时 neili=200、
      # int=20 时 jingli=600）差 1 时 gain=1；rng 按调用序模拟：
      # cost(100)->0, 修炼中(10)->1(不中), neili(100)->0(中), jingli(100)->0(中),
      # exp(100)->0, 选技能(1)->0
      p =
        player(
          ultrap: true,
          potential: 20000,
          combat_exp: 10_000_000,
          max_neili: 199,
          max_jingli: 599,
          skills: %{"sword" => 300, "force" => 40},
          temp: %{"last_closing" => @now - 864}
        )

      rng = sequence_rng([0, 1, 0, 0, 0, 0])
      {:ok, new_char, msgs} = Closed.tick(p, @now, rng)

      assert new_char.meta.vitals.max_neili == 200
      assert new_char.meta.vitals.max_jingli == 600
      assert Enum.any?(msgs, &String.contains?(&1, "感到内力进步了"))
      assert Enum.any?(msgs, &String.contains?(&1, "感到精力进步了"))
    end

    test "上限已满时领悟文案照发但无增长（LPC 原文语义）" do
      p =
        player(
          ultrap: true,
          potential: 20000,
          combat_exp: 10_000_000,
          max_neili: 5000,
          max_jingli: 600,
          # int=20 时 neili Limit=200：5000 远超上限，delta<0 无增长（同口径覆盖）
          skills: %{"sword" => 300},
          temp: %{"last_closing" => @now - 864}
        )

      rng = sequence_rng([0, 1, 0, 0, 0, 0])
      {:ok, new_char, msgs} = Closed.tick(p, @now, rng)

      assert new_char.meta.vitals.max_neili == 5000
      assert new_char.meta.vitals.max_jingli == 600
      assert Enum.any?(msgs, &String.contains?(&1, "感到内力进步了"))
    end
  end

  # ---------------------------------------------------------------------------
  # closed 命令守卫链（LPC 顺序）
  # ---------------------------------------------------------------------------

  describe "closed 命令守卫链" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("closed")
      assert parsed.module == ClosedCommand
    end

    test "猪圈房最先拒绝（先于 ultrap）" do
      p = player(potential: 20000)
      conn = p |> build_conn() |> with_room_flags(["pigging"])
      out = ClosedCommand.run(conn, %{})
      assert output_text(out) == "你还是专心拱猪吧！\n"
    end

    test "非安全房拒绝（LPC no_fight 条；ultrap 通过后）" do
      p = player(ultrap: true, potential: 20000)
      conn = p |> build_conn() |> with_room_flags(["sleep_room"])
      out = ClosedCommand.run(conn, %{})
      assert output_text(out) == "在这里闭关？不太安全吧？\n"
    end

    test "非休息房拒绝（LPC sleep_room 条）" do
      p = player(ultrap: true, potential: 20000)
      conn = p |> build_conn() |> with_room_flags(["no_fight"])
      out = ClosedCommand.run(conn, %{})
      assert output_text(out) == "你得找一个能够休息的地方闭关。\n"
    end

    test "非大宗师时提示" do
      p = player(potential: 20000)
      conn = safe_room_conn(p)
      out = ClosedCommand.run(conn, %{})
      assert output_text(out) =~ "大宗师的境界"
    end

    test "潜能不足时提示" do
      p = player(ultrap: true, potential: 5000)
      conn = safe_room_conn(p)
      out = ClosedCommand.run(conn, %{})
      assert output_text(out) =~ "潜能不够，没法闭关修行。\n"
    end

    test "条件满足时开始闭关：姿态/镜像/广播/rumor/排程齐备" do
      subscribe_rumor(self())
      p = player(ultrap: true, potential: 20000)

      conn =
        p
        |> safe_room_conn()
        |> set_private(:closed_tick, 0)
        |> set_private(:closed_now, @now)

      out = ClosedCommand.run(conn, %{})

      assert output_text(out) =~ "开始冥神运功"
      assert get_session(out, :closed) != nil

      char = updated_character(out)
      assert char.meta.short_desc == @short_desc
      assert char.meta.temp["doing"] == "closed"
      assert char.meta.temp["last_closing"] == @now
      assert char.meta.temp[:closed].startroom == "test:room"

      assert Enum.any?(room_broadcasts(out), fn {text, _opts} ->
               text =~ "盘膝坐下，开始冥神运功，闭关修行。"
             end)

      assert rumor_texts(out) == ["大宗师张三(player-1)开始闭关修行。"]

      assert_receive %Event{topic: "character/closed_step"}, 200
    end
  end

  # ---------------------------------------------------------------------------
  # halt（stop 转发 + HaltCommand 拦截）
  # ---------------------------------------------------------------------------

  describe "halt 出关" do
    test "closed stop 中途出关：回补潜能 + 全文案 + 清状态" do
      subscribe_rumor(self())

      p =
        player(
          ultrap: true,
          potential: 10000,
          learned_points: 12000,
          short_desc: @short_desc,
          temp: %{"doing" => "closed", "last_closing" => @now}
        )

      conn =
        p
        |> build_conn()
        |> put_session(:closed, %{started_at: @now})

      out = ClosedCommand.run(conn, %{"rest" => "stop"})

      assert output_text(out) =~ "你中止了闭关。"
      assert get_session(out, :closed) == nil

      char = updated_character(out)
      # refund = div(12000 - 10000, 2) = 1000
      assert char.meta.stats.potential == 11000
      assert char.meta.short_desc == nil
      assert char.meta.temp["doing"] == nil
      assert char.meta.temp["last_closing"] == nil

      # 房间大喝行（排除行动者）
      assert Enum.any?(room_broadcasts(out), fn {text, opts} ->
               text =~ "大喝一声，睁开眼来" and exclude_actor?(opts)
             end)

      assert rumor_texts(out) == ["听说张三闭关中途突然复出。"]
    end

    test "未闭关时 stop 提示" do
      p = player(ultrap: true, potential: 20000)
      conn = build_conn(p)
      out = ClosedCommand.run(conn, %{"rest" => "stop"})
      assert output_text(out) =~ "你现在没有在闭关。"
    end

    test "HaltCommand 在闭关中拦截 halt_closing（不走战斗停手）" do
      subscribe_rumor(self())

      p =
        player(
          ultrap: true,
          potential: 10000,
          learned_points: 12000,
          short_desc: @short_desc,
          temp: %{"doing" => "closed", "last_closing" => @now}
        )

      conn =
        p
        |> build_conn()
        |> put_session(:closed, %{started_at: @now})

      out = Kantele.Character.HaltCommand.run(conn, %{})

      assert output_text(out) =~ "你中止了闭关。"
      refute output_text(out) =~ "收住招式"
      assert updated_character(out).meta.stats.potential == 11000
      assert rumor_texts(out) == ["听说张三闭关中途突然复出。"]
    end

    test "非闭关时 halt 仍走原战斗停手逻辑" do
      p = player()
      conn = build_conn(p)
      out = Kantele.Character.HaltCommand.run(conn, %{})
      assert output_text(out) =~ "你收住招式，退开几步。"
    end
  end

  # ---------------------------------------------------------------------------
  # ClosedStepEvent 心跳
  # ---------------------------------------------------------------------------

  describe "ClosedStepEvent 心跳" do
    test "潜能耗尽收尾：私有耗尽文案 + 房间行 + rumor + 清状态" do
      subscribe_rumor(self())

      p =
        player(
          ultrap: true,
          potential: 0,
          learned_points: 0,
          short_desc: @short_desc,
          temp: %{"doing" => "closed", "last_closing" => @now}
        )

      conn =
        p
        |> build_conn()
        |> put_session(:closed, %{started_at: @now})
        |> set_private(:closed_no_save, true)
        |> set_private(:closed_now, @now)

      out = ClosedStepEvent.step(conn, %Event{topic: "character/closed_step", data: %{}})

      assert get_session(out, :closed) == nil
      assert output_text(out) =~ "你的潜能耗尽了。"
      assert updated_character(out).meta.short_desc == nil
      assert updated_character(out).meta.temp["doing"] == nil

      assert Enum.any?(room_broadcasts(out), fn {text, opts} ->
               text =~ "睁开双目，缓缓吐了一口气，站了起来。" and exclude_actor?(opts)
             end)

      assert rumor_texts(out) == ["听说张三(player-1)闭关功德圆满。"]
    end

    test "未满周期不产出、保留会话态续拍" do
      p =
        player(
          ultrap: true,
          potential: 20000,
          learned_points: 0,
          combat_exp: 100,
          temp: %{"last_closing" => @now}
        )

      conn =
        p
        |> build_conn()
        |> put_session(:closed, %{started_at: @now})
        |> set_private(:closed_no_save, true)
        |> set_private(:closed_tick, 0)
        |> set_private(:closed_now, @now + 10)

      out = ClosedStepEvent.step(conn, %Event{topic: "character/closed_step", data: %{}})

      assert get_session(out, :closed) != nil
      assert updated_character(out).meta.stats.combat_exp == 100
      assert_receive %Event{topic: "character/closed_step"}, 200
    end

    test "满周期完成一轮转化并续拍" do
      p =
        player(
          ultrap: true,
          potential: 20000,
          learned_points: 0,
          combat_exp: 100,
          skills: %{"sword" => 300},
          temp: %{"last_closing" => @now - 864}
        )

      conn =
        p
        |> build_conn()
        |> put_session(:closed, %{started_at: @now})
        |> set_private(:closed_no_save, true)
        |> set_private(:closed_tick, 0)
        |> set_private(:closed_now, @now)
        |> set_private(:closed_rng, fn _ -> 0 end)

      out = ClosedStepEvent.step(conn, %Event{topic: "character/closed_step", data: %{}})

      assert get_session(out, :closed) != nil
      assert updated_character(out).meta.stats.combat_exp > 100
      assert_receive %Event{topic: "character/closed_step"}, 200
    end

    test "战斗中 tick 走 halt 中断（与 RespirateEvent 同构）" do
      p =
        player(
          ultrap: true,
          potential: 10000,
          learned_points: 12000,
          combat: %{Combat.new() | enemies: ["someone"]},
          temp: %{"doing" => "closed", "last_closing" => @now}
        )

      conn =
        p
        |> build_conn()
        |> put_session(:closed, %{started_at: @now})
        |> set_private(:closed_no_save, true)

      out = ClosedStepEvent.step(conn, %Event{topic: "character/closed_step", data: %{}})

      assert get_session(out, :closed) == nil
      assert output_text(out) =~ "你中止了闭关。"
      assert updated_character(out).meta.stats.potential == 11000
    end
  end

  # 按调用序消费的确定性 rng（不足时回落 0）
  defp sequence_rng(values) do
    agent = start_supervised!({Agent, fn -> values end})

    fn _n ->
      Agent.get_and_update(agent, fn
        [head | tail] -> {head, tail}
        [] -> {0, []}
      end)
    end
  end

  # 去 ANSI 色标后比较文本（断言用）
  defp word(text), do: Regex.replace(~r/\e\[[0-9;]*m/, text, "")
end
