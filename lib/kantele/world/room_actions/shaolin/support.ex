defmodule Kantele.World.RoomActions.Shaolin.Support do
  @moduledoc """
  少林专属房间动作 / 进房回调的共享原语（`d/shaolin/*.c` 移植公共层）。

  集中封装 LPC 与 Elixir 端口之间的常用对应：

  | LPC | Elixir |
  |-----|--------|
  | `random(n)` | `random/1`（返回 `0..n-1`） |
  | `me->query_skill(name, 1)` | `Stats.skill/2` |
  | `me->query("str"/"con"/"int"/"dex")` | `Stats.str/1` 等 |
  | `me->improve_skill(name, n)` | `improve/3`（逐次 `SkillUpgrade.improve/2`） |
  | `me->start_busy(n)` | `Combat.start_busy/2` |
  | `me->unconcious()` / `me->die()` | `Break.unconcious/1` / `Break.die/1` |
  | `call_out("cb", N, me)` | `schedule_callback/3` 或 `schedule_effects/3` |

  延时回调分两类：

  - 只改玩家 meta / 文案 / 位移的 `call_out`，统一投 `"trap/effect"` 给角色进程
    （`Kantele.Character.TrapEvent`），与八卦阵、五行迷宫同通道；
  - 需要分支判断 / 继续链式 `call_out` 的（戒律院三连审、松林陷阱、乔三槐苏醒），
    投 `"shaolin/callback"` 给 `Kantele.Character.ShaolinCallbackEvent`。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{Combat, Records, SkillUpgrade, Stats}
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers, as: RoomHelpers

  @doc "LPC `random(n)`：0..n-1（n<=0 时返回 0）。"
  def random(n) when is_integer(n) and n > 0, do: :rand.uniform(n) - 1
  def random(_), do: 0

  @doc "取当前角色（兼容 `put_character/2` 的暂存语义）。"
  def current(conn), do: RoomHelpers.current(conn)

  @doc "暂存并落盘角色。"
  def save(conn, character) do
    Records.save(character)
    put_character(conn, character)
  end

  @doc "LPC `me->query_skill(name, 1)`。"
  def skill(character, name) do
    character
    |> stats_of()
    |> Stats.skill(name)
  end

  @doc "LPC `me->query(\"str\"/\"con\"/\"int\"/\"dex\")`；`attr` 为 `:str|:con|:int|:dex`。"
  def attr(character, attr) when attr in [:str, :con, :int, :dex] do
    apply(Stats, attr, [stats_of(character)])
  end

  @doc """
  LPC `me->improve_skill(name, add)`：按 `SkillUpgrade.improve/2` 逐次提升 `add` 级。
  返回更新后的 `stats`。
  """
  def improve(stats, name, add) when is_integer(add) and add > 0 do
    Enum.reduce(1..add, stats, fn _, acc ->
      {acc2, _improved} = SkillUpgrade.improve(acc, name)
      acc2
    end)
  end

  def improve(stats, _name, _add), do: stats

  @doc "LPC `me->start_busy(n)`：只写暂存，不直接落盘。"
  def start_busy(conn, rounds) when is_integer(rounds) do
    character = current(conn)
    combat = Combat.start_busy(character.meta.combat || %Combat{}, rounds)
    put_character(conn, %{character | meta: %{character.meta | combat: combat}})
  end

  @doc "LPC `me->unconcious()`。"
  def unconcious(conn), do: Break.unconcious(conn)

  @doc "LPC `me->die()`。"
  def die(conn), do: Break.die(conn)

  @doc "LPC `me->set(\"startroom\", room_id)`（写入 `meta.env`）。"
  def set_startroom(character, room_id) when is_binary(room_id) do
    meta = character.meta || %{}
    env = Map.put(meta.env || %{}, "startroom", room_id)
    %{character | meta: %{meta | env: env}}
  end

  @doc "LPC `me->set_temp(key, value)`（只改结构体，不落盘）。"
  def put_temp(character, key, value) do
    meta = character.meta || %{}
    temp = Map.get(meta, :temp) || %{}
    %{character | meta: %{meta | temp: Map.put(temp, key, value)}}
  end

  @doc "LPC `me->delete_temp(key)`（只改结构体，不落盘）。"
  def delete_temp(character, key) do
    meta = character.meta || %{}
    temp = Map.get(meta, :temp) || %{}
    %{character | meta: %{meta | temp: Map.delete(temp, key)}}
  end

  @doc "读取 `meta.temp` 中的整数计数，缺失或非整数按 0。"
  def temp_int(character, key) do
    case Map.get(character.meta.temp || %{}, key) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  @doc "读取 `meta.temp` 中的标记（0 / false / nil 视为未置位）。"
  def temp_set?(character, key) do
    case Map.get(character.meta.temp || %{}, key) do
      nil -> false
      0 -> false
      false -> false
      _ -> true
    end
  end

  @doc "取当前角色的 `pid`（无 pid 返回 nil）。"
  def pid(conn) do
    case current(conn) do
      %{pid: pid} when is_pid(pid) -> pid
      _ -> nil
    end
  end

  @doc """
  投一条延时到达角色进程的 `"trap/effect"` 事件（等价 `call_out` 的 meta/位移副作用）。
  """
  def schedule_effects(nil, _effects, _ms), do: :ok

  def schedule_effects(pid, effects, ms) when is_pid(pid) and is_list(effects) do
    Process.send_after(
      pid,
      %Kalevala.Event{
        from_pid: self(),
        topic: "trap/effect",
        data: %{effects: effects}
      },
      ms
    )

    :ok
  end

  @doc """
  投一条延时到达角色进程的 `"shaolin/callback"` 事件（需分支/链式回调）。
  `payload` 为 `%{kind: atom, ...}`。
  """
  def schedule_callback(nil, _payload, _ms), do: :ok

  def schedule_callback(pid, payload, ms) when is_pid(pid) and is_map(payload) do
    Process.send_after(
      pid,
      %Kalevala.Event{
        from_pid: self(),
        topic: "shaolin/callback",
        data: payload
      },
      ms
    )

    :ok
  end

  defp stats_of(%{meta: %{stats: stats}}) when is_map(stats), do: stats
  defp stats_of(_), do: %Stats{}
end
