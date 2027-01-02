defmodule Kantele.Character.EnterworldCommandTest do
  @moduledoc """
  `enterworld` 指令测试：验证路由解析、已在世界中门控、进入世界占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.EnterworldCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp in_world() do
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
      id: "inworld-1",
      name: "江湖人士",
      pid: self(),
      room_id: "city:kedian",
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

  defp not_in_world() do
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
      id: "void-1",
      name: "新手",
      pid: self(),
      room_id: nil,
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

  describe "enterworld 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("enterworld")
      assert parsed.module == EnterworldCommand
    end

    test "已在世界中返回已进入提示" do
      conn = EnterworldCommand.run(build_conn(in_world()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "你现在已经进入到世界中了。"
    end

    test "未进入世界使用默认入口房间" do
      conn = EnterworldCommand.run(build_conn(not_in_world()), %{"arg" => ""})
      # Teleport.teleport 会被调用，在测试环境中房间不存在也不会抛异常
      # 应该至少不会返回"已经在世界中"的错误
      text = output_text(conn)
      refute text =~ "你现在已经进入到世界中了。"
    end

    test "未进入世界指定无效房间回退默认入口" do
      conn = EnterworldCommand.run(build_conn(not_in_world()), %{"arg" => "/nonexistent/room"})
      text = output_text(conn)
      refute text =~ "你现在已经进入到世界中了。"
    end

    test "未进入世界且无参数不报错" do
      conn = EnterworldCommand.run(build_conn(not_in_world()), %{})
      text = output_text(conn)
      refute text =~ "你现在已经进入到世界中了。"
    end
  end
end
