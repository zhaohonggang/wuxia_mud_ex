defmodule Kantele.Character.PoqiEndEventTest do
  @moduledoc """
  独孤九剑「破气式」no_exert 恢复事件处理器（LPC `poqi_end`）。

  - 角色带 no_exert 时，poqi_end/2 清除 no_exert
  - 角色无 no_exert 时，静默不做
  - target_id 不匹配时，静默不做
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.PoqiEndEvent

  defp player_conn(opts \\ []) do
    meta =
      %PlayerMeta{
        temp: Keyword.get(opts, :temp, %{}),
        vitals: Keyword.get(opts, :vitals, %Vitals{}),
        stats: %Stats{}
      }
      |> maybe_put_no_exert(Keyword.get(opts, :no_exert, false))

    %Conn{
      character: %Character{
        id: "player:test",
        name: "测试者",
        pid: self(),
        room_id: "city:wumiao",
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp maybe_put_no_exert(meta, false), do: meta
  defp maybe_put_no_exert(meta, true), do: Map.put(meta, :no_exert, true)

  defp character(conn), do: conn.private.update_character || conn.character

  defp no_exert?(conn), do: Map.get(character(conn).meta, :no_exert)

  describe "poqi_end/2" do
    test "带 no_exert 的角色：清除 no_exert" do
      conn0 = player_conn(no_exert: true)
      assert no_exert?(conn0) == true

      event = %Kalevala.Event{
        from_pid: self(),
        topic: "poqi/end",
        data: %{target_id: "player:test"}
      }

      conn1 = PoqiEndEvent.poqi_end(conn0, event)

      assert no_exert?(conn1) == nil
    end

    test "无 no_exert 的角色：不做任何更改" do
      conn0 = player_conn()
      assert no_exert?(conn0) == nil

      event = %Kalevala.Event{
        from_pid: self(),
        topic: "poqi/end",
        data: %{target_id: "player:test"}
      }

      conn1 = PoqiEndEvent.poqi_end(conn0, event)

      assert no_exert?(conn1) == nil
    end

    test "target_id 不匹配：不做任何更改" do
      conn0 = player_conn(no_exert: true)
      assert no_exert?(conn0) == true

      event = %Kalevala.Event{
        from_pid: self(),
        topic: "poqi/end",
        data: %{target_id: "player:other"}
      }

      conn1 = PoqiEndEvent.poqi_end(conn0, event)

      assert no_exert?(conn1) == true
    end
  end
end
