defmodule Kantele.World.TestWorld do
  @moduledoc """
  为全量回归提供 `Loader.load()` 结果的进程内 ETS 缓存。

  各测试文件的 `setup_all` 原先各自独立调用 `Kantele.World.Loader.load()`
  （单次约 500 MB BEAM），同一批次内多个 `Loader.load()` 叠加会导致
  Docker 容器（31.35 GiB）OOM 退出（exit 137）。

  本模块通过 ETS 表 `:kantele_test_world` 缓存 world 数据，整个测试会话
  内仅加载一次，后续测试文件直接复用，避免重复加载导致的内存累积。

  Elixir 数据结构不可变，多进程并发读取 ETS 缓存的 world 是线程安全的，
  且这些测试文件均为只读断言（检查 NPC 定义、门控配置、inquiry 数据等），
  不会修改 world，故共享缓存不会导致测试间污染。
  """

  def load do
    case :ets.lookup(:kantele_test_world, :world) do
      [{:world, world}] ->
        world

      [] ->
        world = Kantele.World.Loader.load()
        :ets.insert(:kantele_test_world, {:world, world})
        world
    end
  end
end
