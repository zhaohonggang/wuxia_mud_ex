defmodule Kantele.ShellTest do
  @moduledoc """
  `Kantele.Shell` 纯逻辑测试（shell.c 变量与插值）。

  迁入自 test/kantele/batch8_test.exs。
  """

  use ExUnit.Case, async: true

  alias Kantele.Shell

  describe "变量存取 (shell.c vars)" do
    test "set/query/delete/count" do
      vars = Shell.set_var(%{}, "a", 1)
      vars = Shell.set_var(vars, "b", "x")
      assert Shell.query_var(vars, "a") == 1
      assert Shell.query_var_count(vars) == 2
      {vars, true} = Shell.delete_var(vars, "a")
      assert Shell.query_var(vars, "a") == nil
      assert Shell.query_var_count(vars) == 1
    end
  end

  describe "interpolate (shell.c parse_shell)" do
    test "替换 $...$ 对" do
      eval = fn inner -> "[" <> inner <> "]" end
      assert Shell.interpolate("a $x$ b $y$ c", eval) == "a [x] b [y] c"
    end

    test "无配对则原样" do
      assert Shell.interpolate("普通文本 $没有闭合", fn i -> i end) == "普通文本 $没有闭合"
    end
  end
end
