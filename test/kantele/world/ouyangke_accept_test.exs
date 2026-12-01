defmodule Kantele.World.OuyangkeAcceptTest do
  @moduledoc """
  GAP #962：欧阳克 `accept_object` 送女人完整状态机
  （LPC `kungfu/class/ouyang/ouyangke.c:174-341`）。

  逐条覆盖八道门（性别 / 尸体 / 胞妹 / 丽春院 / 年龄上下限 / 容貌 / 次数）
  与成交结算（银两 `20 + addition`、`shen - addition`、`can_learn` 计数、
  传送丽春院、`do_back` 定时）。
  """

  use ExUnit.Case, async: false

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.Carry
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.Vitals
  alias Kantele.World.OuyangkeAccept, as: Accept

  @room "baituo:dating"
  @lichunyuan "city:lichunyuan"
  @result "give_character_object/result"

  setup do
    Carry.reset()
    :ok
  end

  # ---- 八道门 ----

  describe "gate：性别" do
    test "非女性 → 我欧阳克不需要这件东西。" do
      {conn, _} = run(carried(%{gender: "男性"}))

      assert_receive %Event{topic: @result, data: %{ok: false, reason: reason}}
      assert reason =~ "我欧阳克不需要这件东西"

      # 没有传送
      refute moved_to_lichunyuan?(conn)
    end
  end

  describe "gate：尸体" do
    test "status 含「尸体」→ 拿尸体糊弄" do
      {_conn, _} = run(carried(%{status: "韦春芳的尸体躺在地上。"}))

      assert_receive %Event{topic: @result, data: %{ok: false, reason: reason}}
      assert reason =~ "居然拿具尸体来糊弄我"
    end
  end

  describe "gate：胞妹" do
    test "born_family 欧阳世家 → 踢 + 骂，收下但什么都不做" do
      {conn, _} = run(carried(%{born_family: "欧阳世家"}))

      assert_receive %Event{topic: @result, data: %{ok: true, accepted?: false}}

      # 三句台词（kick / slap / say）都广播了
      texts = publishes(conn)
      assert Enum.any?(texts, &(&1 =~ "连我的胞妹你也敢欺负"))

      # 不传送
      refute moved_to_lichunyuan?(conn)
    end
  end

  describe "gate：丽春院" do
    test "欧阳克已在丽春院 → 我已经有女人了" do
      start_room(@lichunyuan, "丽春院")
      {_conn, _} = run(carried(%{}), npc_room: @lichunyuan)

      assert_receive %Event{topic: @result, data: %{ok: false, reason: reason}}
      assert reason =~ "我已经有女人了"
    end
  end

  describe "gate：年龄" do
    test "age < 18 → 未成年少女我怎敢要！" do
      {_conn, _} = run(carried(%{age: 17}))

      assert_receive %Event{topic: @result, data: %{ok: false, reason: reason}}
      assert reason =~ "未成年少女我怎敢要"
    end

    test "age > 29 → 这种老古董还是留给你自己吧！" do
      {_conn, _} = run(carried(%{age: 30}))

      assert_receive %Event{topic: @result, data: %{ok: false, reason: reason}}
      assert reason =~ "这种老古董还是留给你自己吧"
    end
  end

  describe "gate：玩家目标的容貌与次数" do
    test "sex map 超过 6 项 → 这种女人人尽可夫" do
      sex = Map.new(1..7, fn i -> {"客#{i}", 1} end)
      {_conn, _} = run(carried(%{userp: true, sex: sex}))

      assert_receive %Event{topic: @result, data: %{ok: false, reason: reason}}
      assert reason =~ "人尽可夫"
    end

    test "per < 25 → 这种货色也未免差了点" do
      {_conn, _} = run(carried(%{userp: true, per: 24}))

      assert_receive %Event{topic: @result, data: %{ok: false, reason: reason}}
      assert reason =~ "这种货色也未免差了点"
    end

    test "per < 25 对 NPC 不判（LPC 在 userp 块内）" do
      {conn, _} = run(carried(%{userp: false, per: 10}))

      assert_receive %Event{topic: @result, data: %{ok: true}}
      assert moved_to_lichunyuan?(conn)
    end
  end

  describe "gate：已被欧阳克玩腻" do
    test "sex/欧阳克 >= 3 → 我已经玩腻了" do
      {_conn, _} = run(carried(%{sex: %{"欧阳克" => 3}}))

      assert_receive %Event{topic: @result, data: %{ok: false, reason: reason}}
      assert reason =~ "我已经玩腻了"
    end

    test "sex/欧阳克 == 2 仍收" do
      {conn, _} = run(carried(%{sex: %{"欧阳克" => 2}}))

      assert_receive %Event{topic: @result, data: %{ok: true}}
      assert moved_to_lichunyuan?(conn)
    end
  end

  # ---- 成交 ----

  describe "成交结算" do
    test "NPC 目标：addition = 0 → 20 两白银（2000 文），shen 不变" do
      {_conn, _} = run(carried(%{userp: false, per: 40}))

      assert_receive %Event{topic: @result, data: reply}
      assert reply.ok
      assert reply.coins == 2000
      assert reply.shen_delta == 0
      assert reply.can_learn_add in 1..5
    end

    test "玩家目标：addition = per + 30（处女）→ 银两与 shen 同步" do
      {_conn, _} = run(carried(%{userp: true, per: 30, sex: %{}}))

      assert_receive %Event{topic: @result, data: reply}
      assert reply.ok
      # (20 + 30 + 30) * 100
      assert reply.coins == 8000
      assert reply.shen_delta == -60
    end

    test "玩家目标已非处女：addition = per（不加 30）" do
      {_conn, _} = run(carried(%{userp: true, per: 30, sex: %{"times" => 2}}))

      assert_receive %Event{topic: @result, data: reply}
      assert reply.coins == 5000
      assert reply.shen_delta == -30
    end

    test "处女台词「哇，这还是个处女」出现在广播里" do
      {conn, _} = run(carried(%{userp: true, per: 30, sex: %{}}))
      assert Enum.any?(publishes(conn), &(&1 =~ "这还是个处女"))
    end

    test "两条 message_vision：交给 / 揽在怀里" do
      {conn, _} = run(carried(%{}))

      texts = publishes(conn)
      assert Enum.any?(texts, &(&1 =~ "交给了"))
      assert Enum.any?(texts, &(&1 =~ "揽在怀里"))
    end

    test "欧阳克传送到丽春院，并广播「抱着昏迷不醒的」" do
      {conn, _} = run(carried(%{}))

      assert moved_to_lichunyuan?(conn)
      assert Enum.any?(publishes(conn), &(&1 =~ "抱着昏迷不醒的"))
    end

    test "女子进程收到 characters/taken_by_ouyangke 事件" do
      {_conn, woman_pid} = run(carried(%{}))

      assert_receive {:"$carried_event", %{topic: "characters/taken_by_ouyangke"}}
      assert is_pid(woman_pid)
    end
  end

  # ---- do_back ----

  describe "do_back/1" do
    test "已在 startroom → 什么都不做" do
      {conn, _} = run(carried(%{}))

      # 手工造一个「已回到 startroom」的 conn
      conn = put_character(conn, %{conn.private.update_character | room_id: @room})
      conn = Accept.do_back(conn)

      refute Enum.any?(publishes(conn), &(&1 =~ "飘然而去"))
    end

    test "不在 startroom → 广播「飘然而去」并回到 startroom" do
      {conn, _} = run(carried(%{}))
      conn = Accept.do_back(conn)

      assert Enum.any?(publishes(conn), &(&1 =~ "飘然而去"))
      assert current(conn).room_id == @room
      assert Enum.any?(publishes(conn), &(&1 =~ "施施然的走了过来"))
    end

    test "schedule_do_back/3 投递 npc/ouyangke_do_back 定时" do
      {conn, _} = run(carried(%{}))
      Accept.schedule_do_back(conn, nil, delay_ms: 30)

      assert_receive %Event{topic: "npc/ouyangke_do_back"}, 1_000
    end

    test "do_back_delay_ms 落在 LPC 的 10~19 秒区间（random(10) 是 0..9）" do
      samples = for _ <- 1..200, do: Accept.do_back_delay_ms()

      assert Enum.min(samples) >= 10_000
      assert Enum.max(samples) <= 19_000
      # 端点可达：19 秒说明不是 `10 + uniform(10)`（那会到 20 秒）
      assert Enum.min(samples) <= 11_000
      assert Enum.max(samples) >= 18_000
    end
  end

  # ---- fixtures ----

  defp run(carried, opts \\ []) do
    npc_room = Keyword.get(opts, :npc_room, @room)
    start_room(npc_room, Keyword.get(opts, :room_short, nil))

    npc = npc(npc_room)
    conn = npc_conn(npc)
    test_pid = self()

    woman_pid =
      spawn_link(fn ->
        receive do
          %Event{topic: topic, data: data} = event ->
            send(test_pid, {:"$carried_event", %{topic: topic, data: data, raw: event}})
        end
      end)

    carried = Map.merge(carried, %{pid: woman_pid})

    data = %{
      from_id: "player:test",
      from_name: "测试玩家",
      reply_to: self()
    }

    {Accept.handle(conn, npc, carried, data, "测试玩家", nil), woman_pid}
  end

  defp npc(room_id) do
    %Character{
      id: "ouyang_ouyangke",
      name: "欧阳克",
      room_id: room_id,
      inventory: [],
      meta: %NonPlayerMeta{
        vitals: Vitals.new(),
        gender: "男性",
        age: 27,
        combat_config: %Kantele.Character.NPCConfig{spawn_room_id: @room}
      }
    }
  end

  defp npc_conn(npc) do
    %Conn{
      character: npc,
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp carried(overrides) do
    Map.merge(
      %{
        id: "npc:woman",
        name: "韦春芳",
        pid: nil,
        gender: "女性",
        age: 20,
        per: 30,
        userp: false,
        born_family: "没有",
        family_name: nil,
        sex: %{},
        weight: 1_000_000,
        status: nil
      },
      overrides
    )
  end

  # ---- 断言辅助 ----

  defp current(conn), do: conn.private.update_character || conn.character

  defp moved_to_lichunyuan?(conn), do: current(conn).room_id == @lichunyuan

  defp publishes(conn) do
    conn.private.channel_changes
    |> Enum.filter(fn
      {:publish, "rooms:" <> _, _, _, _} -> true
      _ -> false
    end)
    |> Enum.map(fn {:publish, _channel, msg, _options, _fun} -> msg.data.text end)
  end

  # `Room.snapshot/1` 走 `:global.whereis_name({Kalevala.World.Room, room_id})`
  # + `:sys.get_state/1`，故注册一个假房间进程即可控制 `attrs["short"]`。
  defp start_room(room_id, short) do
    case :global.whereis_name({Kalevala.World.Room, room_id}) do
      pid when is_pid(pid) ->
        :ok

      _ ->
        name = short || room_id

        pid =
          spawn_link(fn ->
            fake_room_loop(%{
              data: %{id: room_id, name: name, flags: [], exits: [], actions: %{}},
              private: %{characters: [], item_instances: []}
            })
          end)

        :global.register_name({Kalevala.World.Room, room_id}, pid)
        Process.sleep(10)
        :ok
    end
  end

  defp fake_room_loop(state) do
    receive do
      # `:sys.get_state(pid)` 发出的是 `{:system, {from_pid, ref}, :get_state}`，
      # 回包是 `{ref, state}`（见 OTP `sys:handle_system_msg/4` + `reply/2`）。
      {:system, {from, ref}, :get_state} ->
        send(from, {ref, state})
        fake_room_loop(state)

      _other ->
        fake_room_loop(state)
    end
  end
end
