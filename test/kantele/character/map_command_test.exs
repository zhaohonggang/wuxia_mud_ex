defmodule Kantele.Character.MapCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.MapCommand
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
        combat: combat,
        env: Keyword.get(opts, :env, %{})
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

  defp strip_ansi(text), do: Regex.replace(~r/\e\[[0-9;]*m/, text, "")

  describe "map 命令" do
    test "map <传闻> 输出地图册记载" do
      detail = "峨嵋佛光是峨嵋山独特的景观。\n"
      p = player(env: %{rumor: %{"峨嵋佛光" => detail}})

      conn = MapCommand.run(build_conn(p), %{"arg" => "峨嵋佛光"})
      text = strip_ansi(output_text(conn))

      assert text =~ "你翻到地图册的后面，仔细阅读有关『峨嵋佛光』的记载。"
      assert text =~ detail
      refute Enum.any?(conn.events, &(&1.topic == "zone-map/look"))
    end

    test "未记录的 topic 按 LPC 提示地图册无记载" do
      conn = MapCommand.run(build_conn(player(env: %{})), %{"arg" => "未知景观"})
      text = strip_ansi(output_text(conn))

      assert text == "你的地图册中并没有有关 未知景观 的信息啊！\n"
      refute Enum.any?(conn.events, &(&1.topic == "zone-map/look"))
    end

    test "发送zone-map/look事件" do
      p = player()
      conn = MapCommand.run(build_conn(p), %{})
      events = Enum.filter(conn.events, fn e -> e.topic == "zone-map/look" end)
      assert length(events) == 1
    end

    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("map")
      assert parsed.module == MapCommand
    end
  end
end
