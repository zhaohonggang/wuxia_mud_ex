defmodule Kantele.Character.InputCommandTest do
  @moduledoc """
  `input` 指令测试：验证路由解析、输入模式门控、非输入模式静默忽略。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.InputCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp in_input_mode() do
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
      id: "input-1",
      name: "输入者",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{},
        temp: %{input_handler: :some_handler}
      }
    }
  end

  defp not_in_input_mode() do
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
      id: "noinput-1",
      name: "普通玩家",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{},
        temp: %{}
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

  describe "input 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("input")
      assert parsed.module == InputCommand
    end

    test "非输入模式时静默忽略（无输出）" do
      conn = InputCommand.run(build_conn(not_in_input_mode()), %{"arg" => "hello"})
      text = output_text(conn)
      assert text == ""
    end

    test "输入模式时接收输入文本" do
      conn = InputCommand.run(build_conn(in_input_mode()), %{"arg" => "hello world"})
      text = output_text(conn)
      assert text =~ "输入已接收：hello world"
    end

    test "无参数时不报错" do
      conn = InputCommand.run(build_conn(not_in_input_mode()), %{})
      text = output_text(conn)
      assert text == ""
    end
  end
end
