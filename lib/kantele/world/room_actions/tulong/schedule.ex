defmodule Kantele.World.RoomActions.Tulong.Schedule do
  @moduledoc """
  屠龙区 `call_out` 延时回调的统一桥接（`#63`）。

  LPC `call_out("fn", N, me)` 在没有 `conn` 的定时器进程里执行，本引擎里角色
  meta 只有角色进程能安全修改，故统一通过 `Process.send_after/3` 向角色 pid
  投递 `%Kalevala.Event{topic: "trap/effect", data: %{effects: effects}}`，
  与 `Xiakedao.Haigang.Enter.schedule_home/6` 同源。
  """

  alias Kalevala.Event

  @doc """
  延迟 `delay_ms` 毫秒后把 `effects` 投给 `pid`；`pid` 无效时静默跳过。
  """
  def send_effects(pid, effects, delay_ms) when is_pid(pid) and is_list(effects) do
    Process.send_after(
      pid,
      %Event{from_pid: self(), topic: "trap/effect", data: %{effects: effects}},
      delay_ms
    )

    :ok
  end

  def send_effects(_pid, _effects, _delay_ms), do: :ok

  @doc "取角色进程 pid（优先 `private.update_character`）。"
  def pid_of(conn) do
    character = conn.private.update_character || conn.character
    if is_map(character), do: character.pid
  end
end
