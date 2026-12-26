defmodule Kantele.Character.TempClearEvent do
  @moduledoc """
  延迟清除玩家 `meta.temp` 键（对应 LPC `call_out("delete_done", 5, me)`）。

  由房间动作（如 `d/kunlun/bainiushan.c::do_breathe`）以
  `Process.send_after(character.pid, %Event{topic: "character/temp_clear", data: ...}, ms)`
  投递到玩家进程；带 `issued_at` 与当前 temp 值比对，防止过期定时器清掉
  后续一次动作新设的同名标记（EX 侧对 LPC call_out 的健壮化补充）。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Records

  def call(conn, %{data: %{key: key, issued_at: issued_at}}) do
    character = conn.character
    temp = Map.get(character.meta, :temp) || %{}

    case Map.get(temp, key) do
      ^issued_at ->
        character = %{character | meta: PlayerMeta.delete_temp(character.meta, key)}
        Records.save(character)
        put_character(conn, character)

      _ ->
        conn
    end
  end

  def call(conn, _event), do: conn
end
