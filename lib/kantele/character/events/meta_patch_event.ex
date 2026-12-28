defmodule Kantele.Character.MetaPatchEvent do
  @moduledoc """
  在玩家宿主进程内更新 `meta.temp` / `meta.title`（对应 LPC 跨对象 `ob->set_temp()` /
  `ob->set("title", ...)` / `ob->delete_temp()`）。

  NPC 侧 `call_out("checking", ...)` 回调运行在 NPC 进程，不能直接改玩家进程内存里的
  `character`；故投递 `%Event{topic: "character/meta_patch", data: ...}` 到玩家 `pid`，
  由本事件在原进程应用补丁并 `Records.save/1`。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records

  def call(conn, %{data: data}) when is_map(data) do
    character = conn.character
    meta = character.meta || %{}
    temp = Map.get(meta, :temp) || %{}

    temp =
      Enum.reduce(Map.get(data, :temp_delete, []) || [], temp, fn key, acc ->
        Map.delete(acc, key)
        |> Map.delete(String.to_atom(key))
      end)

    temp = Map.merge(temp, Map.get(data, :temp_set, %{}) || %{})
    meta = %{meta | temp: temp}

    meta =
      case Map.get(data, :title) do
        title when is_binary(title) -> %{meta | title: title}
        _ -> meta
      end

    character = %{character | meta: meta}
    Records.save(character)
    put_character(conn, character)
  end

  def call(conn, _event), do: conn
end
