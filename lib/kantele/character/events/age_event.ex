defmodule Kantele.Character.AgeEvent do
  @moduledoc """
  年龄成长心跳（对应 LPC `clone/user/user.c::update_age()` 由 heart_beat 调用）。

  玩家进入 `CommandController` 时由 `init/1` 起链，每 2 秒（LPC heart_beat 周期）
  自投一条 `character/age_tick` 到角色 foreman，经 `Kantele.Character.Events`
  路由到 `tick/2`。`tick/2` 调 `Kantele.Character.Age.advance/1` 累积
  `mud_age` / 重算 `age`，然后续拍。

  ## 落盘

  `mud_age`/`age` 存 `meta.env`（`Records.save/1` 会整表落盘）。每 30 拍
  （60 秒）落一次盘，跨越年龄整数边界时也立刻落盘；避免每 2 秒一次 DB 写。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Event
  alias Kantele.Character.Age
  alias Kantele.Character.Records

  @topic "character/age_tick"
  @tick_ms 2_000
  @save_every_ticks 30

  @doc "起链（幂等：多个旧定时器最多造成同一拍多次执行，`advance/2` 自身幂等）"
  def schedule(conn) do
    case conn.character.pid do
      pid when is_pid(pid) ->
        Process.send_after(
          pid,
          %Event{from_pid: self(), topic: @topic, data: %{}},
          @tick_ms
        )

      _ ->
        :ok
    end

    conn
  end

  def tick_delay(), do: @tick_ms

  def tick(conn, _event) do
    before_character = conn.character

    conn =
      case Age.advance(before_character) do
        :unchanged ->
          conn

        {:ok, character} ->
          updated = put_character(conn, character)

          if Age.tick_count(character) != 0 and
               (rem(Age.tick_count(character), @save_every_ticks) == 0 or
                  Age.age(character) != Age.age(before_character)) do
            Records.save(character)
          end

          updated
      end

    schedule(conn)
  end
end
