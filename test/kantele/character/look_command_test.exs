defmodule Kantele.Character.LookCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.LookCommand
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
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: combat
      }
    }
  end

  # P0-4：带参 look 不再只发 room/item_desc 事件，改为 LPC look.c 目标查看
  # （present → look_room_item）。深度用例见 look_target_test.exs。
  describe "look 命令" do
    test "发送room/look事件" do
      p = player()
      conn = LookCommand.run(build_conn(p), %{})
      events = Enum.filter(conn.events, fn e -> e.topic == "room/look" end)
      assert length(events) == 1
    end

    test "带参 look <关键词> 无目标命中时回「你要看什么？」" do
      p = player()
      conn = LookCommand.run(build_conn(p), %{"target" => "paizi"})

      text =
        conn.output
        |> Enum.flat_map(fn
          %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
          _ -> []
        end)
        |> Enum.join("")

      assert text =~ "你要看什么？"
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("look")
      assert parsed.module == LookCommand
      assert parsed.function == :run_bare
    end

    test "路由解析 look <关键词> 绑定 rest（整串，含两字目标）" do
      {:ok, parsed} = Kantele.Character.Commands.parse("look paizi")
      assert parsed.module == LookCommand
      assert parsed.function == :run
      assert parsed.params["rest"] == "paizi"
    end

    test "路由解析 look <物品> of me 绑定 rest 整串" do
      {:ok, parsed} = Kantele.Character.Commands.parse("look 剑 of me")
      assert parsed.module == LookCommand
      assert parsed.function == :run
      assert parsed.params["rest"] == "剑 of me"
    end
  end
end
