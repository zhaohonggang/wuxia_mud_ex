defmodule Kantele.Quest.GeneratorTest do
  use ExUnit.Case, async: true

  alias Kantele.Quest.Generator
  alias Kantele.Quest.Reward

  @kinds [
    "deliver",
    "supply",
    "search",
    "explore",
    "capture",
    "judge",
    "shen",
    "trace"
  ]

  test "8 种已知类型均不返回 :unknown_type（有候选则 :ok，无候选则 :no_candidates）" do
    Enum.each(@kinds, fn kind ->
      result = Generator.generate(kind)
      assert match?({:ok, _}, result) or match?({:error, :no_candidates}, result)

      case result do
        {:ok, quest} ->
          assert is_binary(quest.id)
          assert quest.type == kind
          assert quest.level in 1..3
          assert is_integer(quest.limit) and quest.limit > 0
          assert is_binary(quest.officer_npc)
          assert is_binary(quest.target_room)
          assert is_map(quest.rewards)
          assert is_binary(quest.prompt)

        {:error, :no_candidates} ->
          :ok
      end
    end)
  end

  test "未知类型返回 {:error, :unknown_type}" do
    assert Generator.generate(:nonexistent, []) == {:error, :unknown_type}
    assert Generator.generate("unknown", []) == {:error, :unknown_type}
  end

  test "gen_id/1 返回 qd-<kind>-<ts>-<rand> 格式" do
    Enum.each(@kinds, fn kind ->
      id = Generator.gen_id(kind)
      assert id =~ ~r/^qd-#{kind}-\d+-\d+$/
    end)
  end

  test "default_level/0 在 1..3 之间" do
    assert Generator.default_level() in 1..3
  end

  test "default_limit/0 为 1800 秒" do
    assert Generator.default_limit() == 1800
  end

  test "rand_between/2 边界：min==max 返回该值" do
    assert Generator.rand_between(1, 1) == 1
    assert Generator.rand_between(5, 5) == 5
    assert Generator.rand_between(0, 100) >= 0
    assert Generator.rand_between(0, 100) <= 100
  end

  test "ok_or_error/2：nil 转错误，非 nil 转 ok" do
    assert Generator.ok_or_error(nil) == {:error, :no_candidates}
    assert Generator.ok_or_error(nil, :custom) == {:error, :custom}
    assert Generator.ok_or_error(:foo) == {:ok, :foo}
    assert Generator.ok_or_error(%{a: 1}) == {:ok, %{a: 1}}
  end

  test "Reward.base/1 对 4 种新类型均返回非空 map" do
    Enum.each(["capture", "judge", "shen", "trace"], fn kind ->
      rewards = Reward.base(kind)
      assert is_map(rewards)
      assert map_size(rewards) > 0
    end)
  end

  test "Reward.base/1 现有类型不受影响" do
    assert Reward.base("kill").exp == 300
    assert Reward.base("letter").exp == 60
    assert Reward.base("other").exp == 100
  end
end
