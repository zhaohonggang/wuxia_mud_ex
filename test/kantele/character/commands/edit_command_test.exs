defmodule Kantele.Character.EditCommandTest do
  @moduledoc """
  `edit` 指令测试：验证路由解析、巫师权限门控、在线编辑占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.EditCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  defp arch() do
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
      id: "arch-1",
      name: "大巫师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 5},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{}
      }
    }
  end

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

    %Kalevala.Character{
      id: "wiz-1",
      name: "巫师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 1},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{}
      }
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

  describe "edit 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("edit")
      assert parsed.module == EditCommand
    end

    test "无参数提示格式" do
      conn = EditCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：edit <档名>, edit here"
      assert text =~ "EX 暂无 edit 在线编辑机制"
    end

    test "巫师执行 edit 输出编辑占位" do
      conn = EditCommand.run(build_conn(wizard()), %{"arg" => "/feature/message.c"})
      text = output_text(conn)
      assert text =~ "开始编辑 /feature/message.c"
      assert text =~ "EX 占位，底层编辑器逻辑留待后续补齐"
    end

    test "凡人被拒绝" do
      conn = EditCommand.run(build_conn(mortal()), %{"arg" => "/feature/message.c"})
      text = output_text(conn)
      assert text =~ "你没有巫师的权限"
    end

    test "巫师 edit here" do
      conn = EditCommand.run(build_conn(wizard()), %{"arg" => "here"})
      text = output_text(conn)
      assert text =~ "开始编辑 here"
    end
  end
end
