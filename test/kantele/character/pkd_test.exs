defmodule Kantele.Character.PkdTest do
  @moduledoc """
  PK_D 状态机定向测试（LPC `adm/daemons/pkd.c`）。

  纯函数 `heartbeat/3` / `change_state/4` / `reject_join/2` 注入时间与角色，
  覆盖周日四场、180 秒报名期、邀请、开赛/取消/夫妻局、淘汰奖励与门控文案。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Pkd
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  # Calendar uses UTC+8: Sunday local 00:00 == Saturday 16:00 UTC.
  defp sunday_unix(hour, minute) do
    {:ok, dt} = DateTime.from_naive(~N[2026-12-19 16:00:00], "Etc/UTC")
    DateTime.to_unix(dt) + hour * 3600 + minute * 60
  end

  defp monday_unix(hour, minute), do: sunday_unix(24 + hour, minute)

  defp player(opts \\ []) do
    meta = %PlayerMeta{
      vitals: %Vitals{qi: Keyword.get(opts, :qi, 5000), jing: 2000},
      stats: %Stats{combat_exp: Keyword.get(opts, :exp, 200_000)},
      combat: Kantele.Character.Combat.new(),
      damage: Keyword.get(opts, :damage, %{}),
      marks: %{}
    }

    meta =
      if spouse_id = Keyword.get(opts, :spouse_id) do
        %{meta | spouse: %{id: spouse_id}}
      else
        meta
      end

    meta =
      if conditions = Keyword.get(opts, :conditions) do
        PlayerMeta.put_temp(meta, "conditions", conditions)
      else
        meta
      end

    meta =
      if Keyword.get(opts, :team_fight, false) do
        PlayerMeta.put_temp(meta, "team_fight", true)
      else
        meta
      end

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "p1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: Keyword.get(opts, :pid, self()),
      room_id: Keyword.get(opts, :room_id, "pk:ready"),
      meta: meta
    }
  end

  defp deps(opts \\ []) do
    test_pid = Keyword.get(opts, :test_pid, self())

    %{
      now: fn -> Keyword.get(opts, :now, sunday_unix(18, 0)) end,
      characters: fn -> Keyword.get(opts, :characters, []) end,
      announce: fn text -> send(test_pid, {:pkd_announce, text}) end,
      tell_room: fn room, text -> send(test_pid, {:pkd_tell_room, room, text}) end,
      send_event: fn pid, topic, data -> send(test_pid, {:pkd_send, pid, topic, data}) end,
      room_name: fn room -> room end,
      random_pk_room: fn -> Keyword.get(opts, :room_id, "pk:turen1") end
    }
  end

  defp state(opts \\ []) do
    %{
      state: Keyword.get(opts, :state, :none),
      competitors: Keyword.get(opts, :competitors, %{}),
      selected: Keyword.get(opts, :selected, 0),
      ready_time: Keyword.get(opts, :ready_time),
      last_days: Keyword.get(opts, :last_days, [0, 0, 0, 0])
    }
  end

  setup do
    Pkd.ensure!()
    write_state(state())
    :ok
  end

  defp write_state(new_state), do: :ets.insert(:kantele_pkd, {:kantele_pkd, new_state})

  defp effects_of_type(effects, type) do
    Enum.filter(effects, fn
      {^type, _} -> true
      {^type, _, _} -> true
      {^type, _, _, _} -> true
      _ -> false
    end)
  end

  defp assert_announce(effects, fragment) do
    assert Enum.any?(effects_of_type(effects, :announce), fn {_, text} ->
             String.contains?(text, fragment)
           end)
  end

  defp drain_messages do
    receive do
      message -> [message | drain_messages()]
    after
      0 -> []
    end
  end

  describe "competitions/0" do
    test "四场时间窗与经验区间对齐 LPC tlist" do
      assert Enum.map(Pkd.competitions(), &{&1.from, &1.to, &1.exp_low, &1.exp_high}) == [
               {1800, 1810, 100_000, 500_000},
               {1900, 1910, 100_000, 2_000_000},
               {2000, 2010, 100_000, 5_000_000},
               {2100, 2110, 100_000, 2_000_000_000}
             ]
    end
  end

  describe "heartbeat/3" do
    test "周日 18:00 从 SLEEPING 进入 GET_READY，广播并邀请经验区间内非巫师" do
      now = sunday_unix(18, 0)
      eligible = player(id: "p1", exp: 200_000)
      too_low = player(id: "p2", exp: 99_999)

      {new_state, effects} =
        Pkd.heartbeat(state(), now, deps(characters: [eligible, too_low], now: now))

      assert new_state.state == :ready
      assert new_state.selected == 0
      assert new_state.ready_time == now
      assert_announce(effects, "屠人热身赛马上就要举行了")
      assert length(effects_of_type(effects, :send)) == 1
    end

    test "非周日不开赛" do
      now = monday_unix(18, 0)
      {new_state, effects} = Pkd.heartbeat(state(), now, deps(now: now))
      assert new_state.state == :none
      assert effects == []
    end

    test "报名满 180 秒进入 STARTING，随机分配 PK 房间" do
      now = sunday_unix(18, 3)
      p1 = player(id: "p1", name: "张三")
      p2 = player(id: "p2", name: "李四")
      start = now - 180

      {new_state, effects} =
        Pkd.change_state(
          state(state: :ready, ready_time: start),
          :starting,
          now,
          deps(characters: [p1, p2], now: now, room_id: "pk:turen7")
        )

      assert new_state.state == :starting
      assert map_size(new_state.competitors) == 2
      assert Enum.all?(Map.values(new_state.competitors), &(&1.room_id == "pk:turen7"))
      assert_announce(effects, "二名高手")
      assert length(effects_of_type(effects, :tell_room)) == 1
      assert length(effects_of_type(effects, :send)) == 2
    end

    test "准备室少于 2 人取消赛事" do
      now = sunday_unix(18, 3)
      p1 = player(id: "p1")

      {new_state, effects} =
        Pkd.heartbeat(
          state(state: :ready, ready_time: now - 180),
          now,
          deps(characters: [p1], now: now)
        )

      assert new_state.state == :none
      assert_announce(effects, "因故取消了，真是没劲")
    end

    test "准备室只有夫妻二人取消赛事（单向 couple/id 判定）" do
      now = sunday_unix(18, 3)
      p1 = player(id: "p1", name: "张三", spouse_id: "p2")
      p2 = player(id: "p2", name: "李四")

      {new_state, effects} =
        Pkd.heartbeat(
          state(state: :ready, ready_time: now - 180),
          now,
          deps(characters: [p1, p2], now: now)
        )

      assert new_state.state == :none

      assert Enum.any?(effects_of_type(effects, :send), fn {_, _, topic, data} ->
               topic == "pkd/notice" and String.contains?(data.text, "夫妻俩个参加")
             end)
    end

    test "同一天四场只触发一次" do
      now = sunday_unix(18, 0)
      day = div(now, 86_400)

      {new_state, effects} = Pkd.heartbeat(state(last_days: [day, 0, 0, 0]), now, deps(now: now))

      assert new_state.state == :none
      assert effects == []
    end
  end

  describe "reject_join/2" do
    test "STARTING / SLEEPING / 经验上下限文案逐条对齐 LPC" do
      write_state(state(state: :starting))
      assert Pkd.reject_join(player()) == "现在屠人热身赛正在举行，你还是下次再来吧。"

      write_state(state(state: :none))
      assert Pkd.reject_join(player()) == "现在没要举行比赛啊？你跑来干什么？"

      write_state(state(state: :ready))
      assert Pkd.reject_join(player(exp: 99_999)) == "你还是算了吧，你这点经验就别进去现眼了。"
      assert Pkd.reject_join(player(exp: 500_001)) == "哦…您武功如此高强，这次还是别和小辈们争了。"
      assert Pkd.reject_join(player(exp: 200_000)) == nil
    end
  end

  describe "join_competition/2" do
    test "经验 >= 800000 自由进入随机 PK 房间" do
      assert {:ok, :joined} =
               Pkd.join_competition(player(id: "p1", exp: 800_000),
                 deps: deps(room_id: "pk:turen3")
               )

      entry = Map.fetch!(Pkd.read_state().competitors, "p1")
      assert entry.room_id == "pk:turen3"
      assert Enum.any?(drain_messages(), &match?({:pkd_send, _, "pkd/enter", _}, &1))
    end

    test "team_fight 临时标记可绕过经验门槛；condition 拒绝进入" do
      assert {:error, "你这点本事就别进去啦。"} =
               Pkd.join_competition(player(id: "p1", exp: 100_000), deps: deps())

      assert {:ok, :joined} =
               Pkd.join_competition(
                 player(id: "p1", exp: 100_000, team_fight: true),
                 deps: deps()
               )

      write_state(state())

      assert {:error, "你现在状态不佳，还是别进去了。"} =
               Pkd.join_competition(
                 player(id: "p1", exp: 800_000, conditions: %{"poison" => %{}}),
                 deps: deps()
               )
    end
  end

  describe "淘汰与奖励" do
    test "check_out 命中 PK 房间：淘汰文案带击杀者，冠军获得 reward 事件" do
      p1 = player(id: "p1", name: "张三", room_id: "pk:turen1")
      p2 = player(id: "p2", name: "李四", room_id: "pk:turen2")
      now = sunday_unix(18, 3)

      write_state(
        state(
          state: :starting,
          competitors: %{
            "p1" => %{id: "p1", name: "张三", pid: p1.pid, room_id: "pk:turen1", spouse_id: nil},
            "p2" => %{id: "p2", name: "李四", pid: p2.pid, room_id: "pk:turen2", spouse_id: nil}
          }
        )
      )

      assert true = Pkd.check_out(p1, "王五", now: now, deps: deps(now: now))
      messages = drain_messages()

      assert Enum.any?(messages, fn
               {:pkd_announce, text} -> String.contains?(text, "惨遭王五的毒手")
               _ -> false
             end)

      assert Enum.any?(messages, fn
               {:pkd_send, pid, "pkd/reward", _} -> pid == p2.pid
               _ -> false
             end)

      assert Pkd.read_state().state == :none
      assert Pkd.query_all_competitor() == []
    end

    test "check_quit 移除竞争者并广播临阵脱逃" do
      write_state(state(state: :ready, competitors: %{"p1" => %{id: "p1", name: "张三"}}))
      assert true = Pkd.check_quit(player(id: "p1"), deps: deps())
      assert Pkd.query_all_competitor() == []
      assert Enum.any?(drain_messages(), &match?({:pkd_announce, _}, &1))
    end

    test "auto_check 读取 last_damage_name 淘汰败者" do
      now = sunday_unix(18, 3)

      p1 =
        player(
          id: "p1",
          name: "张三",
          room_id: "pk:turen1",
          qi: 0,
          damage: %{last_damage_name: "王五"}
        )

      p2 = player(id: "p2", name: "李四", room_id: "pk:turen2")

      write_state(
        state(
          state: :starting,
          competitors: %{
            "p1" => %{id: "p1", name: "张三", pid: p1.pid, room_id: "pk:turen1", spouse_id: nil},
            "p2" => %{id: "p2", name: "李四", pid: p2.pid, room_id: "pk:turen2", spouse_id: nil}
          }
        )
      )

      {new_state, effects} =
        Pkd.heartbeat(Pkd.read_state(), now, deps(characters: [p1, p2], now: now))

      assert new_state.state == :none
      assert_announce(effects, "惨遭王五的毒手")
      assert_announce(effects, "李四成为屠人冠军")
    end

    test "夫妻双人进入决赛：双双奖励，不判冠军" do
      now = sunday_unix(18, 3)
      p1 = player(id: "p1", name: "张三", room_id: "pk:turen1", spouse_id: "p2")
      p2 = player(id: "p2", name: "李四", room_id: "pk:turen2")

      write_state(
        state(
          state: :starting,
          competitors: %{
            "p1" => %{id: "p1", name: "张三", pid: p1.pid, room_id: "pk:turen1", spouse_id: "p2"},
            "p2" => %{id: "p2", name: "李四", pid: p2.pid, room_id: "pk:turen2", spouse_id: nil}
          }
        )
      )

      {new_state, effects} =
        Pkd.heartbeat(Pkd.read_state(), now, deps(characters: [p1, p2], now: now))

      assert new_state.state == :none
      assert_announce(effects, "夫妻双双把家还")
      assert length(effects_of_type(effects, :send)) == 2
    end
  end
end
