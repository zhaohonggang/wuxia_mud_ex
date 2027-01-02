defmodule Kantele.Character.SkipCommandTest do
  @moduledoc """
  `skip` / `skip all` / `.` 命令逐条对齐 LPC cmds/usr/skip.c。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Commands
  alias Kantele.Character.SkipCommand
  alias Kantele.Character.InteractionFixtures, as: F

  defp tell_entry(name, id, text), do: %{"name" => name, "id" => id, "text" => text}

  defp build_character(tell_list) do
    player = F.player()

    # 只有非空时才设 tell_list key，模拟"从未收到过 tell"的情形（key 不存在）
    temp = if tell_list == [], do: %{}, else: Map.put(%{}, "tell_list", tell_list)
    meta = %{player.meta | temp: temp}
    %{player | meta: meta}
  end

  defp conn(tell_list) do
    F.build(build_character(tell_list))
  end

  defp run(arg, tell_list \\ []) do
    SkipCommand.run(conn(tell_list), %{"arg" => arg})
  end

  defp char_of(conn) do
    conn.private.update_character || conn.character
  end

  defp reply_to(conn) do
    Map.get(char_of(conn).meta, :reply_to)
  end

  defp temp_of(conn) do
    Map.get(char_of(conn).meta.temp, "tell_list", [])
  end

  # 重置 conn.output，便于在同一 conn 上连续多次 run 并各自断言输出
  defp reset_output(conn), do: %{conn | output: []}

  describe "裸 skip" do
    test "空缓冲提示" do
      assert F.output_text(run("")) == "你现在并收到没有任何消息。\n"
    end

    test "单条消息：显示并设置 reply" do
      entry = tell_entry("张三", "player-1", "hello\n")
      conn = run("", [entry])
      assert F.output_text(conn) == "hello\n"
      assert reply_to(conn) == "张三"
    end

    test "再次 skip 空缓冲提示已无历史并清空 reply" do
      entry = tell_entry("张三", "player-1", "hello\n")
      c1 = SkipCommand.run(reset_output(conn([entry])), %{"arg" => ""})
      assert F.output_text(c1) == "hello\n"
      assert reply_to(c1) == "张三"

      c2 = SkipCommand.run(reset_output(c1), %{"arg" => ""})
      assert F.output_text(c2) == "现在没有任何历史消息了。\n"
      assert reply_to(c2) == nil
    end

    test "多条消息逐条 drain" do
      entries = [
        tell_entry("张三", "p1", "first\n"),
        tell_entry("李四", "p2", "second\n"),
        tell_entry("王五", "p3", "third\n")
      ]

      c1 = SkipCommand.run(reset_output(conn(entries)), %{"arg" => ""})
      assert F.output_text(c1) == "first\n"
      assert reply_to(c1) == "张三"

      c2 = SkipCommand.run(reset_output(c1), %{"arg" => ""})
      assert F.output_text(c2) == "second\n"
      assert reply_to(c2) == "李四"

      c3 = SkipCommand.run(reset_output(c2), %{"arg" => ""})
      assert F.output_text(c3) == "third\n"
      assert reply_to(c3) == "王五"

      c4 = SkipCommand.run(reset_output(c3), %{"arg" => ""})
      assert F.output_text(c4) == "现在没有任何历史消息了。\n"
      assert reply_to(c4) == nil
    end

    test "非法条目被剔除，取下一条合法的" do
      entries = [
        # 缺 text，非法
        %{"name" => "张三"},
        # 非法
        "not a map",
        tell_entry("李四", "p2", "valid\n")
      ]

      conn = run("", entries)
      assert F.output_text(conn) == "valid\n"
      assert reply_to(conn) == "李四"
    end

    test "全部条目非法则 drain 后提示无历史并清空" do
      entries = [
        # 非法
        %{"name" => "张三"},
        # 非法
        "not a map"
      ]

      conn = run("", entries)
      assert F.output_text(conn) == "现在没有任何历史消息了。\n"
      assert reply_to(conn) == nil
      assert temp_of(conn) == []
    end
  end

  describe "skip all" do
    test "空缓冲提示" do
      assert F.output_text(run("all")) == "你现在并收到没有任何消息。\n"
    end

    test "显示全部并清空缓冲与 reply" do
      entries = [
        tell_entry("张三", "p1", "first\n"),
        tell_entry("李四", "p2", "second\n")
      ]

      conn = run("all", entries)
      assert F.output_text(conn) == "以下是你收到的所有信息：\nfirst\nsecond\n"
      assert reply_to(conn) == nil
      assert temp_of(conn) == []
    end
  end

  describe "`.` 别名" do
    test "等价于 skip" do
      entry = tell_entry("张三", "p1", "hello\n")
      conn = run(".", [entry])
      assert F.output_text(conn) == "hello\n"
      assert reply_to(conn) == "张三"
    end

    test ". all 等价于 skip all" do
      entries = [tell_entry("张三", "p1", "hi\n")]
      # 路由器会把 "." 命令和 "all" 参数分开，run/2 收到的 arg 就是 "all"
      conn = run("all", entries)
      assert F.output_text(conn) == "以下是你收到的所有信息：\nhi\n"
      assert reply_to(conn) == nil
    end
  end

  describe "命令路由" do
    test "skip" do
      {:ok, parsed} = Commands.parse("skip")
      assert parsed.module == SkipCommand
      assert Map.get(parsed.params, "arg", "") == ""
    end

    test "skip all" do
      {:ok, parsed} = Commands.parse("skip all")
      assert parsed.module == SkipCommand
      assert Map.get(parsed.params, "arg") == "all"
    end

    test "." do
      {:ok, parsed} = Commands.parse(".")
      assert parsed.module == SkipCommand
      assert Map.get(parsed.params, "arg", "") == ""
    end

    test ". all" do
      {:ok, parsed} = Commands.parse(". all")
      assert parsed.module == SkipCommand
      assert Map.get(parsed.params, "arg") == "all"
    end
  end
end
