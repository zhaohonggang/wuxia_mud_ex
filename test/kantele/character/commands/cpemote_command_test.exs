defmodule Kantele.Character.CpemoteCommandTest do
  @moduledoc """
  `cpemote` 指令测试：验证路由解析、巫师权限门控、占位输出。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.CpemoteCommand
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
      id: "wizard-1",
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

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  describe "cpemote 命令" do
    test "路由解析" do
      # LPC cmds/imm/cpemote.c 的真实实现在聚合模块 Kantele.Character.WizardOperationsCommand（先注册先匹配）；
      # 本目录的 CpemoteCommand 是 P2c 占位 stub，不参与实际路由（保留作备用入口）。
      {:ok, parsed} = Commands.parse("cpemote")
      assert parsed.module == Kantele.Character.WizardOperationsCommand
    end

    test "无参数返回格式提示" do
      conn = CpemoteCommand.run(build_conn(wizard()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "指令格式：cpemote <from> <to>"
    end

    test "无参数（%{}）不报错" do
      conn = CpemoteCommand.run(build_conn(wizard()), %{})
      text = output_text(conn)
      assert text =~ "指令格式：cpemote <from> <to>"
    end

    test "非巫师无权限被拒绝" do
      conn = CpemoteCommand.run(build_conn(mortal()), %{"arg" => "smile laugh"})
      text = output_text(conn)
      assert text =~ "你没有巫师的权限"
    end

    test "巫师单参数返回格式提示" do
      conn = CpemoteCommand.run(build_conn(wizard()), %{"arg" => "smile"})
      text = output_text(conn)
      assert text =~ "指令格式：cpemote <from> <to>"
    end

    test "巫师双参数返回占位提示" do
      conn = CpemoteCommand.run(build_conn(wizard()), %{"arg" => "smile laugh"})
      text = output_text(conn)
      assert text =~ "EX 暂无 cpemote 表情复制机制"
    end
  end
end
