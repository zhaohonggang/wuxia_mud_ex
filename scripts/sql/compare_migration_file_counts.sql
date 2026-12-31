-- =============================================================================
-- 比较每次迁移中「file_counts 有变化的 content」的迁移前 / 迁移后 file_counts
--
-- 目标库：辅助库 wuxia_strings（表 game_string_migrations、game_string_counts）
-- 用法（psql，参数二选一或都不传；都不传则输出全部迁移）：
--   psql "$DSN" -f scripts/sql/compare_migration_file_counts.sql
--   psql "$DSN" -v migrated_at="2026-12-31 02:38:51.250384-05" -f scripts/sql/compare_migration_file_counts.sql
--   psql "$DSN" -v description="重构 close 后文案调整" -f scripts/sql/compare_migration_file_counts.sql
--
--   - migrated_at：精确匹配某次迁移的事务时间（同一次迁移的所有日志行共享 migrated_at）
--   - description：模糊匹配（LIKE '%值%'），可传自定义描述前缀或自动描述片段
--   同时传两个参数时取交集（AND）。
--
-- 说明：
--   * 同一次迁移 = 同一事务写入的行，共享 migrated_at（DEFAULT now()）。
--   * 「迁移前」= 该 content 在日志中的上一条记录；若没有上一条，取
--     game_string_counts 中的 file_counts；两边都没有则视为新增（before 为空）。
--   * 「迁移后」= 当前日志行自己的 file_counts。
--   * `game_string_counts` 是固定初始基线（保持不改，不重跑 extract_string_counts.py）；
--     上一状态始终由「迁移日志最新行（无则 game_string_counts）」得到。
-- =============================================================================

\if :{?migrated_at}
\else
\set migrated_at ''
\endif
\if :{?description}
\else
\set description ''
\endif

\pset pager off
\pset null '(none)'

-- -----------------------------------------------------------------------------
-- 1) 汇总：每个变化的 content 一行，列出迁移前 / 迁移后的 file_counts 与汇总数
-- -----------------------------------------------------------------------------
WITH params AS (
  SELECT NULLIF(:'migrated_at', '')::timestamptz AS migrated_at,
         NULLIF(:'description', '')               AS description
),
log_rows AS (
  SELECT m.*,
         LAG(m.file_counts) OVER (
           PARTITION BY m.content_md5 ORDER BY m.migrated_at, m.id
         ) AS prev_log_file_counts
  FROM game_string_migrations m
),
with_before AS (
  SELECT l.*,
         COALESCE(l.prev_log_file_counts, c.file_counts) AS before_file_counts,
         CASE
           WHEN l.prev_log_file_counts IS NOT NULL THEN 'log'
           WHEN c.content_md5 IS NOT NULL         THEN 'game_string_counts'
           ELSE 'none'
         END AS before_source
  FROM log_rows l
  LEFT JOIN game_string_counts c ON c.content_md5 = l.content_md5
),
filtered AS (
  SELECT wb.*
  FROM with_before wb
  CROSS JOIN params p
  WHERE (p.migrated_at IS NULL OR wb.migrated_at = p.migrated_at)
    AND (p.description IS NULL OR wb.description LIKE '%' || p.description || '%')
    AND COALESCE(wb.before_file_counts, '{}'::jsonb) IS DISTINCT FROM wb.file_counts
)
SELECT
  f.migrated_at,
  f.id,
  f.content,
  f.before_source,
  COALESCE((SELECT count(*) FROM jsonb_object_keys(COALESCE(f.before_file_counts, '{}'::jsonb))), 0) AS before_file_count,
  COALESCE((SELECT sum(value::bigint) FROM jsonb_each_text(COALESCE(f.before_file_counts, '{}'::jsonb))), 0) AS before_occurrence_count,
  f.file_count AS after_file_count,
  f.occurrence_count AS after_occurrence_count,
  f.before_file_counts,
  f.file_counts AS after_file_counts,
  f.description
FROM filtered f
ORDER BY f.migrated_at, f.id, f.content;

-- -----------------------------------------------------------------------------
-- 2) 明细：把前后 file_counts 展开，逐文件列出新增 / 移除 / 次数变化
-- -----------------------------------------------------------------------------
WITH params AS (
  SELECT NULLIF(:'migrated_at', '')::timestamptz AS migrated_at,
         NULLIF(:'description', '')               AS description
),
log_rows AS (
  SELECT m.*,
         LAG(m.file_counts) OVER (
           PARTITION BY m.content_md5 ORDER BY m.migrated_at, m.id
         ) AS prev_log_file_counts
  FROM game_string_migrations m
),
with_before AS (
  SELECT l.*,
         COALESCE(l.prev_log_file_counts, c.file_counts) AS before_file_counts
  FROM log_rows l
  LEFT JOIN game_string_counts c ON c.content_md5 = l.content_md5
),
filtered AS (
  SELECT wb.*
  FROM with_before wb
  CROSS JOIN params p
  WHERE (p.migrated_at IS NULL OR wb.migrated_at = p.migrated_at)
    AND (p.description IS NULL OR wb.description LIKE '%' || p.description || '%')
    AND COALESCE(wb.before_file_counts, '{}'::jsonb) IS DISTINCT FROM wb.file_counts
),
before_files AS (
  SELECT f.id, f.content_md5, f.content, f.migrated_at, f.description,
         t.key AS file_path,
         t.value::int AS before_count
  FROM filtered f
  CROSS JOIN LATERAL jsonb_each_text(COALESCE(f.before_file_counts, '{}'::jsonb)) AS t(key, value)
),
after_files AS (
  SELECT f.id, f.content_md5, f.content, f.migrated_at, f.description,
         t.key AS file_path,
         t.value::int AS after_count
  FROM filtered f
  CROSS JOIN LATERAL jsonb_each_text(f.file_counts) AS t(key, value)
)
SELECT
  COALESCE(b.migrated_at, a.migrated_at) AS migrated_at,
  COALESCE(b.content, a.content)         AS content,
  COALESCE(b.file_path, a.file_path)     AS file_path,
  COALESCE(b.before_count, 0)            AS before_count,
  COALESCE(a.after_count, 0)             AS after_count,
  CASE
    WHEN b.file_path IS NULL THEN 'added'
    WHEN a.file_path IS NULL THEN 'removed'
    ELSE 'changed'
  END AS change_type,
  COALESCE(a.after_count, 0) - COALESCE(b.before_count, 0) AS count_delta
FROM before_files b
FULL OUTER JOIN after_files a
  ON a.id = b.id
 AND a.content_md5 = b.content_md5
 AND a.file_path = b.file_path
WHERE COALESCE(b.before_count, 0) <> COALESCE(a.after_count, 0)
ORDER BY migrated_at, content, file_path;
