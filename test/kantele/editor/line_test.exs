defmodule Kantele.Editor.LineTest do
  @moduledoc """
  `Kantele.Editor.Line` 纯逻辑测试（edit.c input_line 逐行累积）。

  迁入自 test/kantele/batch8_test.exs。
  """

  use ExUnit.Case, async: true

  alias Kantele.Editor.Line

  describe "accumulate (edit.c input_line)" do
    test "逐行累积" do
      s = Line.new(["第一行"])
      s = Line.accumulate(s, "第二行") |> elem(0)
      assert Line.accumulate(s, "第三行") == {%{lines: ["第一行", "第二行", "第三行"]}, :continue}
    end

    test "点结束并 join 文本" do
      s = Line.new(["a", "b"])
      assert Line.accumulate(s, ".") == {%{lines: ["a", "b"]}, {:done, "a\nb"}}
    end

    test "~q 取消" do
      assert Line.accumulate(Line.new(["a"]), "~q") == {%{lines: ["a"]}, :cancel}
    end

    test "~e 转 vi" do
      assert Line.accumulate(Line.new(), "~e") == {%{lines: []}, :use_vi}
    end
  end
end
