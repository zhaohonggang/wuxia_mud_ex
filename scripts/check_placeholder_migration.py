#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
自动核对 game_string_migrations 中的占位符替换改动（$N <-> {npc}）。

对比同一次迁移（相同 migrated_at）中的 removed content 和 new content：
- 若 removed content 把 $N 替换为 {npc} 后，与 new content 完全一致，
  则判定为「占位符替换」，无需人工核对。
- 无法匹配的 removed/new 记录，输出给人工核对。

用法：
  python scripts/check_placeholder_migration.py
  python scripts/check_placeholder_migration.py --name "open 数据驱动重构"
  python scripts/check_placeholder_migration.py --migrated-at "2026-12-31 03:49:16.771487-05"
"""
import argparse
import csv
import io
import os
import subprocess
import sys

DEFAULT_DSN = "postgresql://postgres:postgres@localhost:5432/wuxia_strings"


def _run_psql(psql_bin, dsn, sql, want_stdout=False):
    env = os.environ.copy()
    env["PGCLIENTENCODING"] = "UTF8"
    proc = subprocess.run(
        [psql_bin, dsn, "-w", "-v", "ON_ERROR_STOP=1", "-c", sql],
        capture_output=True, env=env,
    )
    if proc.returncode != 0:
        sys.stderr.write(proc.stderr.decode("utf-8", "replace"))
        raise SystemExit("psql 执行失败（exit %d）" % proc.returncode)
    if want_stdout:
        return proc.stdout.decode("utf-8", "replace")
    return ""


def _copy_out(psql_bin, dsn, select_sql):
    out = _run_psql(
        psql_bin, dsn,
        "COPY (%s) TO STDOUT WITH (FORMAT csv)" % select_sql,
        want_stdout=True,
    )
    return list(csv.reader(io.StringIO(out)))


def fetch_rows(psql_bin, dsn, name=None, migrated_at=None):
    where = []
    if name:
        where.append("name = '%s'" % name.replace("'", "''"))
    if migrated_at:
        where.append("migrated_at = '%s'::timestamptz" % migrated_at)
    where_sql = " AND ".join(where) if where else "1=1"

    sql = (
        "SELECT id, migrated_at, content, occurrence_count, description, name"
        " FROM game_string_migrations"
        " WHERE %s ORDER BY migrated_at, id"
    ) % where_sql

    rows = _copy_out(psql_bin, dsn, sql)
    result = []
    for r in rows:
        result.append({
            "id": int(r[0]),
            "migrated_at": r[1],
            "content": r[2],
            "occurrence_count": int(r[3]) if r[3] else 0,
            "description": r[4],
            "name": r[5],
        })
    return result


def normalize_placeholder(content):
    """把 $N 替换为 {npc}，用于比对占位符替换。"""
    return content.replace("$N", "{npc}")


def main():
    parser = argparse.ArgumentParser(
        description="自动核对 game_string_migrations 中的 $N <-> {npc} 占位符替换"
    )
    parser.add_argument("--dsn", default=os.environ.get("GAME_STRINGS_DSN", DEFAULT_DSN))
    parser.add_argument("--psql", default=None, help="psql 可执行文件路径")
    parser.add_argument("--name", default=None, help="只核对指定 name 的迁移批次")
    parser.add_argument("--migrated-at", default=None, help="只核对指定 migrated_at 的迁移批次")
    args = parser.parse_args()

    psql_bin = args.psql or subprocess.run(["which", "psql"], capture_output=True, text=True).stdout.strip()

    rows = fetch_rows(psql_bin, args.dsn, name=args.name, migrated_at=args.migrated_at)

    if not rows:
        print("未找到匹配的迁移记录。")
        return

    # 按 migrated_at 分组
    batches = {}
    for r in rows:
        batches.setdefault(r["migrated_at"], []).append(r)

    total_matched = 0
    total_manual = 0

    for ts, batch in batches.items():
        removed = [r for r in batch if r["occurrence_count"] == 0 and "删除 content" in (r["description"] or "")]
        new = [r for r in batch if r["occurrence_count"] > 0 and "新增 content" in (r["description"] or "")]

        print("=" * 70)
        print("迁移批次: %s | %s | %d 条记录" % (ts, batch[0]["name"] or "(无 name)", len(batch)))
        print("=" * 70)

        matched_pairs = []
        unmatched_removed = list(removed)
        unmatched_new = list(new)

        for rem in removed:
            normalized = normalize_placeholder(rem["content"])
            for nw in new:
                if nw["content"] == normalized:
                    matched_pairs.append((rem, nw))
                    unmatched_removed.remove(rem)
                    unmatched_new.remove(nw)
                    break

        if matched_pairs:
            print("\n[自动匹配 - 占位符替换，无需人工核对]")
            for rem, nw in matched_pairs:
                total_matched += 1
                print("  removed (id %d): %s" % (rem["id"], rem["content"].replace("\n", "\\n")))
                print("  new     (id %d): %s" % (nw["id"], nw["content"].replace("\n", "\\n")))
                print("  置换: $N -> {npc}")
                print()

        if unmatched_removed or unmatched_new:
            print("\n[需要人工核对 - 无法自动匹配]")
            for rem in unmatched_removed:
                total_manual += 1
                print("  removed (id %d): %s" % (rem["id"], rem["content"].replace("\n", "\\n")))
                print("         描述: %s" % rem["description"])
            for nw in unmatched_new:
                total_manual += 1
                print("  new     (id %d): %s" % (nw["id"], nw["content"].replace("\n", "\\n")))
                print("         描述: %s" % nw["description"])
            print()

    print("=" * 70)
    print("结论：%d 对占位符替换已自动确认，%d 条记录需要人工核对。" % (total_matched, total_manual))
    print("=" * 70)


if __name__ == "__main__":
    main()
