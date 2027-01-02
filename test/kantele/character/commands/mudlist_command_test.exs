defmodule Kantele.Character.MudlistCommandTest do
  @moduledoc """
  `mudlist` 指令测试：验证路由解析、占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.MudlistCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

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

    %Kalevala.Character{
      id: "mortal-1",
      name: "凡人",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{}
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

  describe "mudlist 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("mudlist")
      assert parsed.module == MudlistCommand
    end

    test "无参返回网络占位提示" do
      conn = MudlistCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "EX 暂无 mudlist 网络查询机制"
      assert text =~ "指令格式：mudlist | sites | all | <MUD名>"
    end

    test "sites 参数返回占位提示" do
      conn = MudlistCommand.run(build_conn(mortal()), %{"arg" => "sites"})
      text = output_text(conn)
      assert text =~ "EX 暂无 mudlist 网络查询机制"
    end

    test "all 参数返回占位提示" do
      conn = MudlistCommand.run(build_conn(mortal()), %{"arg" => "all"})
      text = output_text(conn)
      assert text =~ "EX 暂无 mudlist 网络查询机制"
    end

    test "MUD 名前缀参数返回占位提示" do
      conn = MudlistCommand.run(build_conn(mortal()), %{"arg" => "炎黄"})
      text = output_text(conn)
      assert text =~ "EX 暂无 mudlist 网络查询机制"
    end

    test "无参数（%{}）不报错" do
      conn = MudlistCommand.run(build_conn(mortal()), %{})
      text = output_text(conn)
      assert text =~ "EX 暂无 mudlist 网络查询机制"
    end
  end
end
