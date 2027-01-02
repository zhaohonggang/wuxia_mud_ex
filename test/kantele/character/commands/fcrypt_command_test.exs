defmodule Kantele.Character.FcryptCommandTest do
  @moduledoc """
  `fcrypt` 指令测试：验证路由解析、管理员权限门控、路径/文件类型校验。
  """
  use ExUnit.Case

  import Kalevala.ConnTest

  alias Kantele.Character.FcryptCommand
  alias Kantele.Character.Commands
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals

  @tmp_dir "/tmp/fcrypt_test_dir"
  @tmp_c_file "/tmp/fcrypt_test_dir/test.c"
  @tmp_h_file "/tmp/fcrypt_test_dir/test.h"
  @tmp_txt_file "/tmp/fcrypt_test_dir/test.txt"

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

  setup do
    :ok = File.mkdir_p(@tmp_dir)
    :ok = File.write(@tmp_c_file, "test content\n")
    :ok = File.write(@tmp_h_file, "header content\n")
    :ok = File.write(@tmp_txt_file, "text content\n")

    on_exit(fn ->
      File.rm_rf(@tmp_dir)
    end)

    :ok
  end

  describe "fcrypt 命令" do
    test "路由解析" do
      {:ok, parsed} = Commands.parse("fcrypt")
      assert parsed.module == FcryptCommand
    end

    test "无参数提示输入路径名和文件名" do
      conn = FcryptCommand.run(build_conn(arch()), %{"arg" => ""})
      text = output_text(conn)
      assert text =~ "请输入路径名和文件名"
    end

    test "巫师被拒绝" do
      conn = FcryptCommand.run(build_conn(wizard()), %{"arg" => @tmp_c_file})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "凡人被拒绝" do
      conn = FcryptCommand.run(build_conn(mortal()), %{"arg" => @tmp_c_file})
      text = output_text(conn)
      assert text =~ "你没有管理员的权限"
    end

    test "不存在的路径提示" do
      conn = FcryptCommand.run(build_conn(arch()), %{"arg" => "/nonexistent/path.c"})
      text = output_text(conn)
      assert text =~ "没有这个文件或是路径"
    end

    test "存在的目录输出增加了鉴别ID" do
      conn = FcryptCommand.run(build_conn(arch()), %{"arg" => @tmp_dir})
      text = output_text(conn)
      assert text =~ "增加了鉴别ID"
    end

    test "存在的 .c 文件输出成功的增加了鉴别ID" do
      conn = FcryptCommand.run(build_conn(arch()), %{"arg" => @tmp_c_file})
      text = output_text(conn)
      assert text =~ "成功的增加了鉴别ID"
    end

    test "存在的非 .c/.h 文件输出没有必要增加鉴别ID" do
      conn = FcryptCommand.run(build_conn(arch()), %{"arg" => @tmp_txt_file})
      text = output_text(conn)
      assert text =~ "这个文件没有必要增加鉴别ID"
    end
  end
end
