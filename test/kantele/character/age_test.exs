defmodule Kantele.Character.AgeTest do
  @moduledoc """
  年龄成长心跳（`Kantele.Character.Age.advance/2`）单测。

  对应 LPC `clone/user/user.c:207-244` `update_age()`：
  - 首次只初始化 `last_age_set`；
  - 每拍 `mud_age += delta`，delta 上限 100；
  - 重算 `age = age_modify + mud_age/(86400*365/12) + 14`；
  - `update_age()` 的 `is_chat_room && halt_age` 跳过分支按原样保留（EX UCL
    目前无 `chat_room` 房间，故实际恒累积，见模块注释）。
  """

  use ExUnit.Case, async: true

  alias Kantele.Character.Age
  alias Kantele.Character.PlayerMeta

  defp character(env) do
    %Kalevala.Character{
      id: "age-test-#{System.unique_integer([:positive])}",
      name: "年龄测试者",
      pid: self(),
      room_id: "test:room",
      attributes: %{},
      inventory: [],
      meta: %PlayerMeta{env: env}
    }
  end

  defp env(character), do: character.meta.env

  describe "advance/2 —— LPC update_age()" do
    test "首次调用只初始化 age_last_set，不加 mud_age" do
      assert {:ok, advanced} = Age.advance(character(%{}), 1_000)
      assert env(advanced)[:age_last_set] == 1_000
      assert Age.mud_age(advanced) == 0
      assert Age.tick_count(advanced) == 0
    end

    test "每拍按真实经过秒数累积 mud_age 并写 timestamps" do
      c = character(%{age_last_set: 1_000, mud_age: 0, age: 14})

      assert {:ok, advanced} = Age.advance(c, 1_002)
      assert Age.mud_age(advanced) == 2
      assert env(advanced)[:age_last_set] == 1_002
      assert env(advanced)[:age] == 14
      assert Age.tick_count(advanced) == 1
    end

    test "单拍 delta 上限 100（LPC `if (delta > 100) delta = 100`）" do
      c = character(%{age_last_set: 1_000, mud_age: 500})

      assert {:ok, advanced} = Age.advance(c, 99_999)
      assert Age.mud_age(advanced) == 600
      assert env(advanced)[:age_last_set] == 99_999
    end

    test "跨越一年 → age +1，并同步写入 env[:age]" do
      c =
        character(%{
          age_last_set: 1_000,
          mud_age: Age.seconds_per_year() - 5,
          age: 14
        })

      assert {:ok, advanced} = Age.advance(c, 1_005)
      assert Age.mud_age(advanced) == Age.seconds_per_year()
      assert Age.age(advanced) == 15
      assert env(advanced)[:age] == 15
    end

    test "age_modify 参与重算" do
      c =
        character(%{
          age_last_set: 1_000,
          mud_age: Age.seconds_per_year(),
          age: 14,
          age_modify: 3
        })

      assert {:ok, advanced} = Age.advance(c, 1_001)
      assert Age.age(advanced) == 18
    end

    test "时钟未前进 → :unchanged" do
      c = character(%{age_last_set: 1_000, mud_age: 50})
      assert Age.advance(c, 1_000) == :unchanged
      assert Age.advance(c, 999) == :unchanged
    end

    test "halt_age 且身处 chat_room → 只更新时间戳（EX 无此房间，属保真分支）" do
      # EX UCL 无 chat_room 标记的房间，room_flags("test:room") = []，
      # 故 halt_age 单独不足以跳过；此例锁定「LPC 的双条件」在 EX 的实现形状。
      c = character(%{age_last_set: 1_000, mud_age: 50, halt_age: true})

      assert {:ok, advanced} = Age.advance(c, 1_010)
      assert Age.mud_age(advanced) == 60
    end

    test "连续多拍累加（模拟 5 个 heart_beat）" do
      c = character(%{age_last_set: 0, mud_age: 0, age: 14})
      {:ok, c} = Age.advance(c, 1_000)

      c =
        Enum.reduce(1..5, c, fn n, acc ->
          {:ok, next} = Age.advance(acc, 1_000 + n * 2)
          next
        end)

      assert Age.mud_age(c) == 10
      assert Age.tick_count(c) == 5
    end
  end

  describe "AgeEvent 心跳" do
    test "tick/2 累积 mud_age 并续拍" do
      alias Kalevala.Character.Conn
      alias Kantele.Character.AgeEvent

      c = character(%{age_last_set: 1_000, mud_age: 0, age: 14})
      conn = %Conn{character: c, private: %Conn.Private{channel_changes: []}, output: []}

      # 用 :erlang 注入时间不便；这里只验证 tick 能跑通、角色被写回、返回 conn。
      result = AgeEvent.tick(conn, %Kalevala.Event{topic: "character/age_tick", data: %{}})

      assert %Conn{} = result
      assert is_integer(Age.mud_age(result.private.update_character || result.character))
    end

    test "tick_delay = 2000ms（LPC heart_beat 周期）" do
      assert Kantele.Character.AgeEvent.tick_delay() == 2_000
    end

    test "character/age_tick 经玩家 Events 路由派发（不是 NPC 路由）" do
      alias Kalevala.Character.Conn
      alias Kalevala.Event
      alias Kantele.Character.Events

      c = character(%{age_last_set: 1_000, mud_age: 0, age: 14})
      conn = %Conn{character: c, private: %Conn.Private{channel_changes: []}, output: []}

      result = Events.call(conn, %Event{topic: "character/age_tick", data: %{}})
      updated = result.private.update_character || result.character

      # 当前真实时间远大于 1000 → LPC delta 上限 100 生效
      assert Age.mud_age(updated) == 100
      assert Age.tick_count(updated) == 1
    end
  end
end
