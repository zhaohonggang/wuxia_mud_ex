defmodule Kantele.Character.AttackCommandTest do
  @moduledoc """
  LPC `cmds/std/attack.c` 当前实现第一行即 `write("该指令暂时关闭！\n"); return 1;`，
  后面的驯兽攻击逻辑不可达。EX 保留同文案占位，并要求命令表能解析到它。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.AttackCommand
  alias Kantele.Character.Combat
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  test "attack 路由解析（带参与裸命令）" do
    {:ok, with_arg} = Commands.parse("attack 狼")
    assert with_arg.module == AttackCommand
    assert with_arg.function == :run

    {:ok, bare} = Commands.parse("attack")
    assert bare.module == AttackCommand
    assert bare.function == :run_bare
  end

  test "attack 输出 LPC 原文关闭提示" do
    character = %Kalevala.Character{
      id: "attack-test",
      name: "测试者",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      meta: %PlayerMeta{
        vitals: Vitals.new(),
        stats: Stats.new(),
        combat: Combat.new()
      }
    }

    conn = AttackCommand.run(build_conn(character), %{"arg" => "狼"})

    assert conn.output != []

    assert Enum.join(
             for(
               %Kalevala.Character.Conn.Text{data: data} <- conn.output,
               do: IO.iodata_to_binary(data)
             )
           ) =~
             "该指令暂时关闭！"
  end
end
