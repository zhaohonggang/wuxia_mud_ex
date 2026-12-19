defmodule Kantele.Character.MakeloveCommandTest do
  @moduledoc """
  `makelove` 指令基础测试：验证路由解析与无参提示。
  跨角色双向确认与 do_loving 定时恢复由房间/角色事件侧处理，留待相关子系统补齐后补充集成测试。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.MakeloveCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player() do
    vitals = %Vitals{
      jing: 2000,
      qi: 5000,
      max_jing: 2000,
      max_qi: 5000,
      neili: 9000,
      max_neili: 10000
    }

    stats = %Stats{
      str: 20,
      dex: 20,
      con: 20,
      int: 20,
      skills: %{},
      mapped: %{},
      combat_exp: 0,
      score: 0,
      weiwang: 0
    }

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat
      }
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "makelove 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("makelove 张三")
      assert parsed.module == MakeloveCommand
    end

    test "无参数提示" do
      p = player()
      conn = MakeloveCommand.run(build_conn(p), %{})
      text = output_text(conn)
      assert text =~ "你想和谁做爱？"
    end
  end
end
