#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
对比「当前 .ex/.ucl 里的中文字符串」与「上一次记录的状态」，把有变化的内容写入迁移日志表
`game_string_migrations`。

目标库：宿主机 PostgreSQL 辅助库 `wuxia_strings`
  postgresql://postgres:postgres@localhost:5432/wuxia_strings
脚本自己 `CREATE TABLE IF NOT EXISTS`，无需迁移。

扫描/抽取规则与 `extract_chinese_strings.py` / `extract_string_counts.py` 完全一致：
  - 扫描 `lib/**/*.ex` 与 `data/**/*.ucl`（跳过 backup / _build / deps / test 等）
  - 只收含汉字的字符串字面量（string / heredoc / sigil / charlist），**不含注释**
  - 按 content 聚合出 file_count / occurrence_count / file_counts（逐文件精确次数）

对比基准（"以前"）：
  1. 迁移日志表里该 content 的**最新一行**（按 migrated_at DESC, id DESC）；
  2. 日志里没有该 content，则取 `game_string_counts` 里的同名 content；
  3. 两边都没有 → 视为新增 content。
  只有「content 不存在于基准」或「file_counts 与基准不同」才写入日志；
  当前扫描中已消失的 content（基准里有、现在没有）也记一条删除记录（file_counts 置空）。
  约定：`game_string_counts` 是固定初始基线，保持不改（不重跑 extract_string_counts.py）；
  每轮迁移只追加日志，历史全在日志里。

表结构：
  game_string_migrations(
    id               bigserial PRIMARY KEY,
    content          text NOT NULL,
    content_md5      char(32) NOT NULL,   -- md5(content)
    file_count       integer NOT NULL,    -- 出现在多少个文件
    occurrence_count integer NOT NULL,    -- 总出现次数
    file_counts      jsonb NOT NULL,      -- {"file_path": 次数, ...}
    migrated_at      timestamptz NOT NULL DEFAULT now(),  -- 迁移时间
    description      text NOT NULL,       -- 迁移描述
    name             text NOT NULL DEFAULT '',  -- 迁移名称，同一次运行共享同一个 name
  )
  索引：(content_md5, migrated_at DESC, id DESC) 用于取最新行，migrated_at DESC 用于按时间查。

写入方式：仅 INSERT（追加日志，不改 `game_string_counts`），单事务 `COPY FROM STDIN`。
幂等：同一份源码重复运行，第二次会以刚写入的最新日志行为基准，结果为 0 条新日志。

用法（Windows / Linux 通用，纯标准库 + 本机 psql）：
  python scripts\\log_string_migrations.py              # 扫描、对比并写日志
  python scripts\\log_string_migrations.py --dry-run    # 只看差异，不写库
  python scripts\\log_string_migrations.py --description "重构 close 后文案调整"
  python scripts\\log_string_migrations.py --top 20
"""
import argparse
import csv
import hashlib
import io
import json
import os
import subprocess
import sys
import tempfile

import extract_chinese_strings as ex
import extract_string_counts as esc

TABLE_DDL = """
CREATE TABLE IF NOT EXISTS game_string_migrations (
  id bigserial PRIMARY KEY,
  content text NOT NULL,
  content_md5 char(32) NOT NULL,
  file_count integer NOT NULL DEFAULT 0,
  occurrence_count integer NOT NULL DEFAULT 0,
  file_counts jsonb NOT NULL DEFAULT '{}'::jsonb,
  migrated_at timestamptz NOT NULL DEFAULT now(),
  description text NOT NULL,
  name text NOT NULL DEFAULT ''
);
CREATE INDEX IF NOT EXISTS game_string_migrations_md5_time_idx
  ON game_string_migrations (content_md5, migrated_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS game_string_migrations_migrated_at_idx
  ON game_string_migrations (migrated_at DESC);
CREATE INDEX IF NOT EXISTS game_string_migrations_name_idx
  ON game_string_migrations (name);
"""


def _run_psql(psql_bin, dsn, sql, want_stdout=False):
    env = os.environ.copy()
    env["PGCLIENTENCODING"] = "UTF8"
    proc = subprocess.run(
        [psql_bin, dsn, "-w", "-v", "ON_ERROR_STOP=1", "-c", sql],
        input=None,
        capture_output=True,
        env=env,
    )
    if proc.returncode != 0:
        sys.stderr.write(proc.stderr.decode("utf-8", "replace"))
        raise SystemExit("psql 执行失败（exit %d）" % proc.returncode)
    if want_stdout:
        return proc.stdout.decode("utf-8", "replace")
    return ""


def _copy_out(psql_bin, dsn, select_sql):
    """执行 `COPY (select_sql) TO STDOUT WITH (FORMAT csv)`，返回解析后的行列表。"""
    out = _run_psql(
        psql_bin,
        dsn,
        "COPY (%s) TO STDOUT WITH (FORMAT csv)" % select_sql,
        want_stdout=True,
    )
    return list(csv.reader(io.StringIO(out)))


def fetch_baseline(psql_bin, dsn):
    """返回 {content_md5: {"content": str, "file_counts": dict, "source": str}}。

    优先级：迁移日志最新行 > game_string_counts 行。
    """
    baseline = {}
    counts_rows = _copy_out(
        psql_bin,
        dsn,
        "SELECT content_md5, content, file_counts FROM game_string_counts",
    )
    for md5, content, fc_json in counts_rows:
        baseline[md5] = {
            "content": content,
            "file_counts": json.loads(fc_json),
            "source": "game_string_counts",
        }

    log_rows = _copy_out(
        psql_bin,
        dsn,
        "SELECT DISTINCT ON (content_md5) content_md5, content, file_counts"
        " FROM game_string_migrations"
        " ORDER BY content_md5, migrated_at DESC, id DESC",
    )
    for md5, content, fc_json in log_rows:
        baseline[md5] = {
            "content": content,
            "file_counts": json.loads(fc_json),
            "source": "game_string_migrations",
        }
    return baseline


def _examples(items, limit=2):
    if not items:
        return ""
    shown = "、".join(items[:limit])
    more = " 等 %d 个" % len(items) if len(items) > limit else ""
    return "（%s%s）" % (shown, more)


def describe_file_counts_diff(old, new, base_label):
    added = sorted(set(new) - set(old))
    removed = sorted(set(old) - set(new))
    modified = sorted(k for k in set(old) & set(new) if old[k] != new[k])
    parts = []
    if added:
        parts.append("新增 %d 个文件%s" % (len(added), _examples(added)))
    if removed:
        parts.append("移除 %d 个文件%s" % (len(removed), _examples(removed)))
    if modified:
        parts.append("次数变化 %d 个文件%s" % (len(modified), _examples(modified)))
    return "%s file_counts 变化：%s" % (base_label, "；".join(parts) or "值不同")


def diff(current, baseline):
    """current: {content_md5: (content, file_count, occurrence_count, file_counts)}"""
    changes = []
    for md5, (content, file_count, occurrence_count, file_counts) in current.items():
        base = baseline.get(md5)
        if base is None:
            changes.append(
                {
                    "kind": "new",
                    "content": content,
                    "content_md5": md5,
                    "file_count": file_count,
                    "occurrence_count": occurrence_count,
                    "file_counts": file_counts,
                    "description": "新增 content：迁移日志与 game_string_counts 中均无记录",
                }
            )
            continue
        if base["file_counts"] != file_counts:
            label = (
                "对比最近一次日志"
                if base["source"] == "game_string_migrations"
                else "对比 game_string_counts"
            )
            changes.append(
                {
                    "kind": "changed",
                    "content": content,
                    "content_md5": md5,
                    "file_count": file_count,
                    "occurrence_count": occurrence_count,
                    "file_counts": file_counts,
                    "description": describe_file_counts_diff(
                        base["file_counts"], file_counts, label
                    ),
                }
            )

    for md5, base in baseline.items():
        if md5 in current:
            continue
        if not base["file_counts"]:
            continue  # 之前已记录为删除（file_counts 为空），不重复记
        changes.append(
            {
                "kind": "removed",
                "content": base["content"],
                "content_md5": md5,
                "file_count": 0,
                "occurrence_count": 0,
                "file_counts": {},
                "description": "删除 content：当前扫描中不再出现（原 file_count=%d，occurrence_count=%d）"
                % (len(base["file_counts"]), sum(base["file_counts"].values())),
            }
        )
    return changes


def _resolve_unique_name(psql_bin, dsn, name):
    """如果 name 在 game_string_migrations 中已存在，生成一个不重复的名字（name_1, name_2, ...）。"""
    if not name:
        return name
    env = os.environ.copy()
    env["PGCLIENTENCODING"] = "UTF8"

    def name_count(candidate):
        # 将 name 写入临时 SQL 文件，避免中文直接嵌入命令行导致编码错误
        sql = "SELECT count(*) FROM game_string_migrations WHERE name = E'%s';" % candidate.replace("'", "''").replace("\\", "\\\\")
        with tempfile.NamedTemporaryFile(mode="w", suffix=".sql", delete=False, encoding="utf-8") as f:
            f.write(sql)
            tmp_path = f.name
        try:
            proc = subprocess.run(
                [psql_bin, dsn, "-w", "-t", "-A", "-f", tmp_path],
                capture_output=True, env=env,
            )
            return int(proc.stdout.decode("utf-8", "replace").strip() or "0")
        finally:
            os.unlink(tmp_path)

    cnt = name_count(name)
    if cnt == 0:
        return name
    suffix = 1
    while True:
        candidate = "%s_%d" % (name, suffix)
        if name_count(candidate) == 0:
            return candidate
        suffix += 1


def load_changes(dsn, changes, psql_bin, name=None):
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n", quoting=csv.QUOTE_ALL)
    for c in changes:
        # description 只保留脚本自动生成的严格差异描述，
        # 不再拼接人工传入的 --description 前缀。人工标注应改用
        # game_string_migrations_log 归档表或其它方式记录。
        desc = c["description"]
        per_file_json = json.dumps(
            c["file_counts"], ensure_ascii=False, sort_keys=True, separators=(",", ":")
        )
        writer.writerow(
            [
                c["content"],
                c["content_md5"],
                c["file_count"],
                c["occurrence_count"],
                per_file_json,
                desc,
                name or "",
            ]
        )

    # migrated_at 不写，走 DEFAULT now()（同一事务内所有行时间一致）
    sql = (
        "COPY game_string_migrations"
        " (content, content_md5, file_count, occurrence_count, file_counts, description, name)"
        " FROM STDIN WITH (FORMAT csv);\n"
        + buf.getvalue()
        + "\\.\n"
    )
    env = os.environ.copy()
    env["PGCLIENTENCODING"] = "UTF8"
    proc = subprocess.run(
        [psql_bin, dsn, "-w", "-v", "ON_ERROR_STOP=1", "--single-transaction"],
        input=sql.encode("utf-8"),
        capture_output=True,
        env=env,
    )
    if proc.returncode != 0:
        sys.stderr.write(proc.stderr.decode("utf-8", "replace"))
        raise SystemExit("psql 写入失败（exit %d）" % proc.returncode)


def main():
    parser = argparse.ArgumentParser(
        description="扫描 .ex/.ucl 中文字符串，与 game_string_counts / 迁移日志对比，变化写入 game_string_migrations"
    )
    parser.add_argument(
        "--roots",
        nargs="+",
        default=ex.DEFAULT_ROOTS,
        help="扫描根目录（相对仓库根或绝对路径），默认：lib data",
    )
    parser.add_argument(
        "--dsn",
        default=os.environ.get("GAME_STRINGS_DSN", ex.DEFAULT_DSN),
        help="PostgreSQL 连接串，默认 %s" % ex.DEFAULT_DSN,
    )
    parser.add_argument("--psql", default=None, help="psql 可执行文件路径")
    parser.add_argument(
        "--description",
        default=None,
        help="迁移描述前缀（可选）；不传则使用自动生成的差异描述",
    )
    parser.add_argument(
        "--name",
        default=None,
        help="迁移名称（可选）；同一次运行的所有行将共享此 name，便于按 name 过滤/归档。不传则写入空字符串",
    )
    parser.add_argument("--top", type=int, default=10, help="打印前 N 条差异，默认 10")
    parser.add_argument("--dry-run", action="store_true", help="只对比，不写日志")
    args = parser.parse_args()

    psql_bin = ex.resolve_psql(args.psql)
    # 确保日志表存在（dry-run 也只建空表，不写数据）
    _run_psql(psql_bin, args.dsn, TABLE_DDL)

    rows, files_scanned, files_matched, by_kind, by_type = ex.collect(
        args.roots, include_comments=False
    )
    agg = esc.aggregate(rows)  # {content: (file_count, occurrence_count, file_counts)}
    current = {}
    for content, (file_count, occurrence_count, file_counts) in agg.items():
        md5 = hashlib.md5(content.encode("utf-8")).hexdigest()
        current[md5] = (content, file_count, occurrence_count, file_counts)

    baseline = fetch_baseline(psql_bin, args.dsn)
    changes = diff(current, baseline)

    by_change_kind = {}
    for c in changes:
        by_change_kind[c["kind"]] = by_change_kind.get(c["kind"], 0) + 1

    print("扫描文件数：%d（含中文的文件：%d）" % (files_scanned, files_matched))
    print(
        "当前 content 数：%d；基准（日志最新 / game_string_counts）content 数：%d"
        % (len(current), len(baseline))
    )
    print(
        "差异：%d 条（新增 %d / 变更 %d / 删除 %d）"
        % (
            len(changes),
            by_change_kind.get("new", 0),
            by_change_kind.get("changed", 0),
            by_change_kind.get("removed", 0),
        )
    )

    if changes:
        print("差异样例：")
        for c in changes[: args.top]:
            snippet = c["content"].replace("\n", "\\n")[:36]
            print(
                "  [%s] %s | files=%d occ=%d | %s"
                % (
                    c["kind"],
                    snippet,
                    c["file_count"],
                    c["occurrence_count"],
                    c["description"][:120],
                )
            )

    if args.dry_run:
        print("[dry-run] 未写入迁移日志。")
        return

    if not changes:
        print("无差异，未写入迁移日志。")
        return

    resolved_name = _resolve_unique_name(psql_bin, args.dsn, args.name)
    load_changes(args.dsn, changes, psql_bin, name=resolved_name)
    print(
        "已写入 %s 的 game_string_migrations：%d 行（追加日志，单事务；description 仅含脚本自动生成的严格差异描述；name=%s）"
        % (args.dsn, len(changes), resolved_name or "")
    )


if __name__ == "__main__":
    main()
