defmodule Kantele.Character.GoCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.MoveCommand
  alias Kantele.Character.Commands

  defp player do
    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %Kantele.Character.PlayerMeta{
        vitals: Kantele.Character.Vitals.new(),
        stats: Kantele.Character.Stats.new(),
        combat: Kantele.Character.Combat.new()
      }
    }
  end

  defp movement_events(conn) do
    Enum.filter(conn.events, fn event ->
      event.topic == Kalevala.Event.Movement.Request
    end)
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  test "go 带参通过同一移动引擎请求方向" do
    {:ok, parsed} = Commands.parse("go north")
    assert parsed.module == MoveCommand
    assert parsed.function == :go
    assert parsed.params["direction"] == "north"

    conn = MoveCommand.go(build_conn(player()), parsed.params)
    events = movement_events(conn)

    assert length(events) == 1
    assert hd(events).data.exit_name == "north"
  end

  test "go 支持 LPC 自定义方向名原样透传" do
    conn = MoveCommand.go(build_conn(player()), %{"direction" => "leitai"})
    assert hd(movement_events(conn)).data.exit_name == "leitai"
  end

  test "go 中文方向原样透传" do
    conn = MoveCommand.go(build_conn(player()), %{"direction" => "乾"})
    assert hd(movement_events(conn)).data.exit_name == "乾"
  end

  test "裸 go 输出 LPC 提示" do
    {:ok, parsed} = Commands.parse("go")
    assert parsed.module == MoveCommand
    assert parsed.function == :go_bare

    conn = MoveCommand.go_bare(build_conn(player()), %{})
    assert output_text(conn) =~ "你要往哪个方向走？"
    assert movement_events(conn) == []
  end
end
