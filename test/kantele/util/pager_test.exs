defmodule Kantele.Util.PagerTest do
  @moduledoc """
  `Kantele.Pager` 纯逻辑测试（more_file 翻页解析）。

  迁入自 test/kantele/batch8_test.exs。
  """

  use ExUnit.Case, async: true

  alias Kantele.Pager

  describe "resolve (more_file 翻页解析)" do
    test "默认下页" do
      assert Pager.resolve("", 1, 100) == {:page, 1, 30}
    end

    test "q 离开" do
      assert Pager.resolve("q", 1, 100) == :quit
    end

    test "b 前两页 / t 回顶" do
      assert Pager.resolve("b", 100, 200) == {:page, 40, 30}
      assert Pager.resolve("t", 100, 200) == {:page, 1, 30}
    end

    test "数字跳行 / n 数字页长" do
      assert Pager.resolve("50", 1, 200) == {:page, 50, 30}
      assert Pager.resolve("n10", 1, 200) == {:page, 1, 10}
    end

    test "区间 a,b" do
      assert Pager.resolve("3,8", 1, 100) == {:page, 3, 6}
      # a>b 自动交换
      assert Pager.resolve("8,3", 1, 100) == {:page, 3, 6}
    end

    test "负行号从末尾倒数" do
      assert Pager.resolve("-5", 1, 200) == {:page, 195, 30}
    end

    test ">300 行钳制报错" do
      assert Pager.resolve("n302", 1, 500) == {:error, "连续显示的行数必须小于等于300。\n"}
    end

    test "at_end / progress" do
      assert Pager.at_end?(95, 30, 100)
      refute Pager.at_end?(1, 30, 100)
      assert Pager.progress_percent(1, 100) == 1
      assert Pager.progress_percent(50, 100) == 50
    end
  end
end
