#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
统计 .ex / .ucl 里每个中文字符串在多少个文件里出现过，写入辅助库表 `game_strings_counts`。

目标库：宿主机 PostgreSQL 的辅助库 `wuxia_strings`（非游戏库），默认连接串
  postgresql://postgres:postgres@localhost:5432/wuxia_strings
脚本自己 `CREATE TABLE IF NOT EXISTS`，无需迁移。

扫描/抽取规则完全复用 `extract_chinese_strings.py`（同一个扫描器）：
  - 扫描 `lib/**/*.ex` 与 `data/**/*.ucl`（跳过 backup / _build / deps / test 等）
  - 只收含汉字的字符串字面量（string / heredoc / sigil / charlist），**不含注释**
  - content 为引号之间的原始文本（保留 `\\n` 转义、不加引号）

表结构：
  game_string_counts(
    id               bigserial PRIMARY KEY,
    content          text NOT NULL,      -- 字符串原文（逻辑主键，唯一性见下）
    content_md5      char(32) NOT NULL,  -- md5(content)，唯一索引
    file_count       integer NOT NULL,   -- 出现在多少个不同的 file_path 里
    occurrence_count integer NOT NULL,   -- 总出现次数（同一文件内多次也重复计）
    file_counts      jsonb NOT NULL,     -- {"data/world/1.ucl": 2, "data/world/2.ucl": 5}
  )
  `file_counts` 是 content → 每个 file_path → 该文件内出现次数的精确映射（JSONB 对象），
  `file_count = jsonb_object_length(file_counts)`，`occurrence_count = sum(file_counts 的值)`。
  说明：PostgreSQL 的 btree 索引单条上限约 2704 字节，而少数 heredoc/moduledoc
  超过该长度（实测 52 条），无法直接 `PRIMARY KEY (content)`；因此用
  `UNIQUE (content_md5)` 保证「一个 content 一行」，content 仍是逻辑主键。
  file_count / occurrence_count 都带 DESC 索引，file_counts 带 GIN 索引（可按路径查
  `file_counts ? 'data/world/guanwai.ucl'`）。

写入方式：整表快照 —— 单事务里 `CREATE TABLE IF NOT EXISTS` + `TRUNCATE` + `COPY FROM STDIN`，
幂等，重复跑不会产生重复行。旧表若缺 `file_counts` 列会自动 `ALTER TABLE ... ADD COLUMN`。

用法（Windows / Linux 通用，纯标准库 + 本机 psql）：
  python scripts\\extract_string_counts.py              # 扫描并写库
  python scripts\\extract_string_counts.py --dry-run    # 只统计，不写库
  python scripts\\extract_string_counts.py --top 20
  python scripts\\extract_string_counts.py --dsn postgresql://postgres:postgres@localhost:5432/wuxia_strings
"""
import argparse
import csv
import hashlib
import io
import json
import os
import subprocess
import sys

import extract_chinese_strings as ex

TABLE_DDL = """
CREATE TABLE IF NOT EXISTS game_string_counts (
  id bigserial PRIMARY KEY,
  content text NOT NULL,
  content_md5 char(32) NOT NULL,
  file_count integer NOT NULL DEFAULT 0,
  occurrence_count integer NOT NULL DEFAULT 0,
  file_counts jsonb NOT NULL DEFAULT '{}'::jsonb
);
ALTER TABLE game_string_counts
  ADD COLUMN IF NOT EXISTS file_counts jsonb NOT NULL DEFAULT '{}'::jsonb;
CREATE UNIQUE INDEX IF NOT EXISTS game_string_counts_content_md5_uniq
  ON game_string_counts (content_md5);
CREATE INDEX IF NOT EXISTS game_string_counts_file_count_index
  ON game_string_counts (file_count DESC);
CREATE INDEX IF NOT EXISTS game_string_counts_occurrence_count_index
  ON game_string_counts (occurrence_count DESC);
CREATE INDEX IF NOT EXISTS game_string_counts_file_counts_gin
  ON game_string_counts USING gin (file_counts);
"""


def aggregate(rows):
    """rows: [(file_path, file_type, line_no, col_no, kind, content), ...]

    返回 {content: (file_count, occurrence_count, file_counts)}，
    其中 file_counts 为 {file_path: 该文件内出现次数}（精确到每个文件）。
    """
    acc = {}
    for row in rows:
        file_path, content = row[0], row[5]
        entry = acc.get(content)
        if entry is None:
            # [总出现次数, {file_path: 次数}]
            acc[content] = [1, {file_path: 1}]
        else:
            entry[0] += 1
            per_file = entry[1]
            per_file[file_path] = per_file.get(file_path, 0) + 1
    return {
        content: (len(per_file), occ, per_file)
        for content, (occ, per_file) in acc.items()
    }


def load_counts(dsn, counts, psql_bin):
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n", quoting=csv.QUOTE_ALL)
    for content, (file_count, occurrence_count, file_counts) in counts.items():
        md5 = hashlib.md5(content.encode("utf-8")).hexdigest()
        # JSONB 对象：路径 -> 次数；ensure_ascii=False 保留中文路径（如有），
        # CSV 引号由 csv.writer 负责转义，COPY CSV 会原样还原。
        per_file_json = json.dumps(
            file_counts, ensure_ascii=False, sort_keys=True, separators=(",", ":")
        )
        writer.writerow(
            [content, md5, file_count, occurrence_count, per_file_json]
        )

    sql = (
        TABLE_DDL
        + "\nTRUNCATE TABLE game_string_counts RESTART IDENTITY;\n"
        + "COPY game_string_counts (content, content_md5, file_count, occurrence_count,"
        + " file_counts) FROM STDIN WITH (FORMAT csv);\n"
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
    return proc.stdout.decode("utf-8", "replace")


def main():
    parser = argparse.ArgumentParser(
        description="统计 .ex/.ucl 中文字符串出现在多少个文件里，写入 game_string_counts 表"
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
    parser.add_argument("--top", type=int, default=10, help="打印前 N 条，默认 10")
    parser.add_argument("--dry-run", action="store_true", help="只统计，不写数据库")
    args = parser.parse_args()

    rows, files_scanned, files_matched, by_kind, by_type = ex.collect(
        args.roots, include_comments=False
    )
    counts = aggregate(rows)

    total_occ = sum(occ for _fc, occ, _pf in counts.values())
    multi_file = sum(1 for fc, _occ, _pf in counts.values() if fc > 1)
    single_file = len(counts) - multi_file

    print("扫描文件数：%d（含中文的文件：%d）" % (files_scanned, files_matched))
    print(
        "字符串条目：%d（不含注释） → 去重后 %d 条，总出现 %d 次"
        % (len(rows), len(counts), total_occ)
    )
    print("按文件类型：%s" % ", ".join("%s=%d" % (k, v) for k, v in sorted(by_type.items())))
    print("按 kind：%s" % ", ".join("%s=%d" % (k, v) for k, v in sorted(by_kind.items())))
    print("跨文件分布：出现在 >1 个文件 %d 条，仅 1 个文件 %d 条" % (multi_file, single_file))

    top_files = sorted(
        counts.items(), key=lambda kv: (-kv[1][0], -kv[1][1], kv[0])
    )[: args.top]
    print("出现在最多文件里的字符串（file_count / occurrence_count）：")
    for content, (fc, occ, per_file) in top_files:
        snippet = content.replace("\n", "\\n")[:40]
        print("  %5d / %5d  %s" % (fc, occ, snippet))
        # 打印前 3 个文件的精确次数作为示例
        for path, n in sorted(per_file.items(), key=lambda kv: (-kv[1], kv[0]))[:3]:
            print("                %s x%d" % (path, n))
        if len(per_file) > 3:
            print("                ...（共 %d 个文件）" % len(per_file))

    if args.dry_run:
        print("[dry-run] 未写数据库。")
        return

    psql_bin = ex.resolve_psql(args.psql)
    load_counts(args.dsn, counts, psql_bin)
    print(
        "已写入 %s 的 game_string_counts：%d 行（TRUNCATE + COPY，单事务）"
        % (args.dsn, len(counts))
    )


if __name__ == "__main__":
    main()
