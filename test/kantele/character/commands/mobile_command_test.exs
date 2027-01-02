defmodule Kantele.Character.MobileCommandTest do
  @moduledoc """
  `mobile` 指令测试：验证路由解析、未绑定提示、格式校验、验证码发送与验证、绑定成功。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.MobileCommand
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

  defp bound_mortal() do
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
      id: "mortal-2",
      name: "已绑定",
      pid: self(),
      room_id: "test:room",
      inventory: [],
      attributes: %{},
      meta: %PlayerMeta{
        vitals: vitals,
        stats: stats,
        combat: Kantele.Character.Combat.new(),
        env: %{mobile: "13800138000"}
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

  defp env_of(conn) do
    char = conn.private.update_character || conn.character
    Map.get(char.meta, :env, %{})
  end

  defp temp_of(conn) do
    char = conn.private.update_character || conn.character
    Map.get(char.meta, :temp, %{})
  end

  describe "mobile 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("mobile")
      assert parsed.module == MobileCommand
    end

    test "无参且未绑定提示未绑定" do
      conn = MobileCommand.run(build_conn(mortal()), %{})
      text = output_text(conn)
      assert text =~ "你还没有绑定安全手机"
    end

    test "无参且已绑定提示当前号码" do
      conn = MobileCommand.run(build_conn(bound_mortal()), %{})
      text = output_text(conn)
      assert text =~ "你当前绑定的手机号码是：13800138000"
    end

    test "手机号格式错误" do
      conn = MobileCommand.run(build_conn(mortal()), %{"arg" => "abc"})
      text = output_text(conn)
      assert text =~ "手机号码格式不正确"
    end

    test "格式正确且无验证码：生成验证码并保存到 temp" do
      conn = MobileCommand.run(build_conn(mortal()), %{"arg" => "13800138000"})
      text = output_text(conn)
      assert text =~ "收到验证码后请输入"
      temp = temp_of(conn)
      assert temp[:mobile] == "13800138000"
      assert is_binary(temp[:verify_code])
      assert String.length(temp[:verify_code]) == 4
    end

    test "验证码正确：绑定成功并清除 temp" do
      conn = build_conn(mortal())
      conn = MobileCommand.run(conn, %{"arg" => "13800138000"})
      code = temp_of(conn)[:verify_code]
      refute is_nil(code)

      conn = MobileCommand.run(conn, %{"arg" => code})
      text = output_text(conn)
      assert text =~ "手机号码绑定成功"
      assert env_of(conn)[:mobile] == "13800138000"
      assert Map.get(temp_of(conn), :verify_code) == nil
      assert Map.get(temp_of(conn), :mobile) == nil
    end

    test "验证码错误：不绑定" do
      conn = build_conn(mortal())
      conn = MobileCommand.run(conn, %{"arg" => "13800138000"})
      code = temp_of(conn)[:verify_code]
      refute is_nil(code)

      conn = MobileCommand.run(conn, %{"arg" => "abcd"})
      text = output_text(conn)
      assert text =~ "验证码错误"
      assert env_of(conn)[:mobile] == nil
      assert temp_of(conn)[:verify_code] == code
    end
  end
end
