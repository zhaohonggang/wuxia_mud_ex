# 每次运行前清空数据库：上游 ExVenture 套件会写入固定用户名/邮箱，
# 上一次运行残留的行会触发 users_lower_username_index 唯一约束冲突。
#
# 保险丝：TRUNCATE 前先确认当前连的确实是测试库（*_test）。
# 一旦 misconfig/误设 MIX_ENV 连到 dev/生产库会直接报错，绝不误删角色存档。
#
# inquiry_* tests assert against Loader.load() world data
# (pure in-memory) and do not write to the database.
#
# DB 清理由每个需要 DB 的测试文件在 setup 中通过 Ecto Sandbox 自行管理，
# test_helper 仅负责启动应用（确保 ExVenture.Repo / Shop 等 GenServer 可用）
# 并设置 Ecto Sandbox 模式。

# 强制覆盖 Repo 配置：pool 为 SQL Sandbox、url 为 TEST_DATABASE_URL，
# 避免 config/test.exs 中 System.get_env 在编译时求值未读到，或
# Config.database()/Vapor 读取了错误的 DATABASE_URL 导致 Repo 连接失败。
if System.get_env("TEST_DATABASE_URL") do
  Application.put_env(:ex_venture, ExVenture.Repo, pool: Ecto.Adapters.SQL.Sandbox)
  Application.put_env(:ex_venture, ExVenture.Repo, url: System.get_env("TEST_DATABASE_URL"))
end

# 直接启动 ExVenture.Repo（不启动整个 ExVenture.Application，避免
# Kantele.World 等重量级子进程加载 ~500 MB 世界数据导致 OOM）。
# start_permanent 仅在 prod 为 true，mix test 直接运行时 Repo 未自动启动。
db_available =
  case ExVenture.Repo.start_link([]) do
    {:ok, _} -> true
    {:error, {:already_started, _}} -> true
    {:error, reason} ->
      IO.puts("[test_helper] Failed to start ExVenture.Repo: #{inspect(reason)}, running pure-function tests only.")
      false
  end

# 创建全局 world 缓存表（仅在测试会话内有效），避免各测试文件重复
# 调用 Kantele.World.TestWorld.load()（单次 ~500 MB BEAM）导致容器 OOM。
:ets.new(:kantele_test_world, [:named_table, :public])

ExUnit.start()

if db_available do
  Ecto.Adapters.SQL.Sandbox.mode(ExVenture.Repo, :manual)
else
  IO.puts("[test_helper] Database unavailable, skipping Ecto sandbox mode.")
end
