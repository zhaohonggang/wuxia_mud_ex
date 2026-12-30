defmodule Kantele.Util.ShadowTest do
  @moduledoc """
  `Kantele.Util.Shadow` 纯逻辑测试（shadow.c 遮影系统）。

  迁入自 test/kantele/batch6_test.exs。
  """

  use ExUnit.Case, async: true

  alias Kantele.Util.Shadow

  test "do_shadow/query_shadow_now" do
    {s, _} = Shadow.do_shadow(%{}, :target)
    assert Shadow.query_shadow_now(s) == :target
  end

  test "remove_shadow 同目标清空/异目标保留" do
    {s, _} = Shadow.do_shadow(%{}, :target)
    {s2, r} = Shadow.remove_shadow(s, :target)
    assert r == :removed
    assert Shadow.query_shadow_now(s2) == nil

    {s, _} = Shadow.do_shadow(%{}, :target)
    {_s3, r2} = Shadow.remove_shadow(s, :other)
    assert r2 == :keep
  end
end
