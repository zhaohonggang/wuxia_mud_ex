defmodule Kantele.Character.ChineseCommandTest do
  @moduledoc """
  `chinese` 指令测试：验证路由解析、架构师权限门控、占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.ChineseCommand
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
      name: "架构师",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{"wiz_level" => 2},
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

  describe "chinese 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("chinese")
      assert parsed.module == ChineseCommand
    end

    test "无参数返回帮助" do
      conn = ChineseCommand.run(build_conn(mortal()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "查询、设置武功中文名称"
      assert text =~ "指令格式：chinese <英文>"
    end

    test "无参数（%{}）不报错" do
      conn = ChineseCommand.run(build_conn(mortal()), %{})
      text = output_text(conn)
      assert text =~ "查询、设置武功中文名称"
    end

    test "非架构师无权限被拒绝" do
      conn = ChineseCommand.run(build_conn(mortal()), %{"arg" => "literate"})
      text = output_text(conn)
      assert text =~ "你没有架构师的权限"
    end

    test "架构师 -dump 返回占位提示" do
      conn = ChineseCommand.run(build_conn(arch()), %{"arg" => "-dump"})
      text = output_text(conn)
      assert text =~ "EX 暂无 chinese 转储翻译机制"
    end

    test "架构师 -d 返回占位提示" do
      conn = ChineseCommand.run(build_conn(arch()), %{"arg" => "-d literate"})
      text = output_text(conn)
      assert text =~ "EX 暂无 chinese 删除翻译机制"
    end

    test "架构师 to 参数返回占位提示" do
      conn = ChineseCommand.run(build_conn(arch()), %{"arg" => "literate to 读书写字"})
      text = output_text(conn)
      assert text =~ "EX 暂无 chinese 添加翻译机制"
    end

    test "架构师普通查询返回占位提示" do
      conn = ChineseCommand.run(build_conn(arch()), %{"arg" => "literate"})
      text = output_text(conn)
      assert text =~ "EX 暂无 chinese 查询翻译机制"
    end
  end
end
