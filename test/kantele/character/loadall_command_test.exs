defmodule Kantele.Character.LoadallCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.LoadallCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp player(opts \\ []) do
    vitals = %Vitals{
      jing: Keyword.get(opts, :jing, 2000),
      jingli: Keyword.get(opts, :jingli, 2000),
      neili: Keyword.get(opts, :neili, 9000),
      max_neili: Keyword.get(opts, :max_neili, 10000),
      max_jingli: Keyword.get(opts, :max_jingli, 2000),
      qi: Keyword.get(opts, :qi, 5000),
      max_qi: Keyword.get(opts, :max_qi, 5000)
    }

    stats = %Stats{
      str: Keyword.get(opts, :str, 20),
      dex: Keyword.get(opts, :dex, 20),
      con: Keyword.get(opts, :con, 20),
      int: Keyword.get(opts, :int, 20),
      skills: Keyword.get(opts, :skills, %{}),
      combat_exp: Keyword.get(opts, :combat_exp, 0),
      score: Keyword.get(opts, :score, 0),
      weiwang: Keyword.get(opts, :weiwang, 0)
    }

    combat = Kantele.Character.Combat.new()

    %Kalevala.Character{
      id: Keyword.get(opts, :id, "player-1"),
      name: Keyword.get(opts, :name, "张三"),
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: Keyword.get(opts, :attributes, %{}),
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat
      }
    }
  end

  defp mortal_player, do: player(attributes: %{"wiz_level" => 0})
  defp arch_player, do: player(attributes: %{"wiz_level" => 2})

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: d} -> [IO.iodata_to_binary(d)]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "loadall 命令" do
    test "非巫师被拒绝" do
      p = mortal_player()
      conn = LoadallCommand.run(build_conn(p), %{})
      assert String.contains?(output_text(conn), "你没有巫师的权限")
    end

    test "arch 可执行并产出目录遍历结果" do
      p = arch_player()
      conn = LoadallCommand.run(build_conn(p), %{"rest" => "lib/kantele/character/commands/"})
      assert String.contains?(output_text(conn), "check dir")
      assert String.contains?(output_text(conn), "is ok ^_^")
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("loadall")
      assert parsed.module == LoadallCommand
    end
  end
end
