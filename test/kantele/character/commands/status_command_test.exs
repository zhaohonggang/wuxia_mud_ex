defmodule Kantele.Character.StatusCommandTest do
  @moduledoc """
  `status` 指令测试：验证路由解析、巫师权限门控、状态输出。
  """
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.StatusCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp wizard() do
    vitals = %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000}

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
      id: "wiz-1",
      name: "巫师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 1},
      meta: %PlayerMeta{vitals: vitals, stats: stats, combat: combat}
    }
  end

  defp mortal() do
    vitals = %Vitals{jing: 2000, qi: 5000, max_jing: 2000, max_qi: 5000}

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
      id: "mortal-1",
      name: "凡人",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{vitals: vitals, stats: stats, combat: combat}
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

  describe "status 命令" do
    test "路由解析" do
      {:ok, parsed} = Kantele.Character.Commands.parse("status")
      assert parsed.module == StatusCommand
    end

    test "巫师查看状态" do
      conn = StatusCommand.run(build_conn(wizard()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ ~r/\d{4}\/\d+\/\d+\s+\d+:\d+:\d+/
      assert text =~ "Online players:"
    end

    test "detail 参数" do
      conn = StatusCommand.run(build_conn(wizard()), %{"arg" => "detail"})
      text = output_text(conn)
      assert text =~ "Object with heart beating:"
    end

    test "object 参数" do
      conn = StatusCommand.run(build_conn(wizard()), %{"arg" => "object"})
      text = output_text(conn)
      assert text =~ "Online players:"
    end

    test "凡人被拒绝" do
      conn = StatusCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你没有巫师的权限"
    end
  end
end
