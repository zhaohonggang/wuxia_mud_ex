#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
对比每次迁移中「file_counts 有变化的 content」的迁移前 / 迁移后 file_counts。

数据来源：辅助库 `wuxia_strings` 的 `game_string_migrations`（迁移日志）与
`game_string_counts`（初始基准），默认连接串
  postgresql://postgres:postgres@localhost:5432/wuxia_strings

"每次迁移" 的划分：`game_string_migrations` 中同一次写入（同一事务）的行共享
`migrated_at`（`DEFAULT now()` 是事务时间），按 `migrated_at` 分组即一次迁移。

"迁移前" 的取值：
  - 该 content 在日志中的**上一条**记录的 `file_counts`；
  - 若这是该 content 的第一条日志，则取 `game_string_counts` 中对应 content 的
    `file_counts`（即写入日志时的对比基准）；
  - 两边都没有 → 记为「新增 content」（迁移前为空）。
"迁移后" 即该日志行自己的 `file_counts`。
  `game_string_counts` 是固定初始基线（保持不改，不要重跑 `extract_string_counts.py`）；
  上一状态始终由「迁移日志最新行（无则 `game_string_counts`）」得到，历史只追加在日志里。

用法：
  python scripts\\compare_migration_file_counts.py                 # 文本报告
  python scripts\\compare_migration_file_counts.py --format md     # Markdown
  python scripts\\compare_migration_file_counts.py --format json   # JSON
  python scripts\\compare_migration_file_counts.py --latest        # 只看最近一次迁移
  python scripts\\compare_migration_file_counts.py --grep 男性      # 只看 content 含某子串
  python scripts\\compare_migration_file_counts.py --out report.md --format md
"""
import argparse
import csv
import io
import json
import os
import subprocess
import sys

import extract_chinese_strings as ex


def _run_psql(psql_bin, dsn, sql):
    env = os.environ.copy()
    env["PGCLIENTENCODING"] = "UTF8"
    proc = subprocess.run(
        [psql_bin, dsn, "-w", "-v", "ON_ERROR_STOP=1", "-c", sql],
        capture_output=True,
        env=env,
    )
    if proc.returncode != 0:
        sys.stderr.write(proc.stderr.decode("utf-8", "replace"))
        raise SystemExit("psql 执行失败（exit %d）" % proc.returncode)
    return proc.stdout.decode("utf-8", "replace")


def _copy_out(psql_bin, dsn, select_sql):
    out = _run_psql(
        psql_bin, dsn, "COPY (%s) TO STDOUT WITH (FORMAT csv)" % select_sql
    )
    return list(csv.reader(io.StringIO(out)))


def load_data(psql_bin, dsn):
    """返回 (log_rows, counts_map)。

    log_rows: [{id, content_md5, content, file_count, occurrence_count,
                file_counts, migrated_at, description}]，按 migrated_at, id 排序。
    counts_map: {content_md5: file_counts}（初始基准）。
    """
    log_rows = []
    for row in _copy_out(
        psql_bin,
        dsn,
        "SELECT id, content_md5, content, file_count, occurrence_count,"
        " file_counts, migrated_at, description"
        " FROM game_string_migrations ORDER BY migrated_at, id",
    ):
        (
            row_id,
            md5,
            content,
            file_count,
            occurrence_count,
            fc_json,
            migrated_at,
            description,
        ) = row
        log_rows.append(
            {
                "id": int(row_id),
                "content_md5": md5,
                "content": content,
                "file_count": int(file_count),
                "occurrence_count": int(occurrence_count),
                "file_counts": json.loads(fc_json),
                "migrated_at": migrated_at,
                "description": description,
            }
        )

    counts_map = {}
    for md5, fc_json in _copy_out(
        psql_bin, dsn, "SELECT content_md5, file_counts FROM game_string_counts"
    ):
        counts_map[md5] = json.loads(fc_json)
    return log_rows, counts_map


def build_file_diff(before, after):
    before = before or {}
    after = after or {}
    added = [
        {"file_path": p, "before": 0, "after": after[p]}
        for p in sorted(set(after) - set(before))
    ]
    removed = [
        {"file_path": p, "before": before[p], "after": 0}
        for p in sorted(set(before) - set(after))
    ]
    changed = [
        {"file_path": p, "before": before[p], "after": after[p]}
        for p in sorted(set(before) & set(after))
        if before[p] != after[p]
    ]
    return {"added": added, "removed": removed, "changed": changed}


def build_report(log_rows, counts_map, grep=None, latest=False):
    """把日志行按 migrated_at 分组，并计算每条的 before / after / 文件级 diff。"""
    # 按 content 维护历史，确定每条的「迁移前」
    history = {}
    batches = {}  # migrated_at -> batch dict（保持插入顺序）
    order = []

    for row in log_rows:
        md5 = row["content_md5"]
        prev_rows = history.get(md5, [])
        if prev_rows:
            before = prev_rows[-1]["file_counts"]
            before_source = "log"
        elif md5 in counts_map:
            before = counts_map[md5]
            before_source = "game_string_counts"
        else:
            before = None
            before_source = "none"
        after = row["file_counts"]
        history.setdefault(md5, []).append(row)

        if before == after:
            continue
        if grep and grep not in row["content"]:
            continue

        if before is None:
            kind = "new"
        elif not after and before:
            kind = "removed"
        else:
            kind = "changed"

        before_occ = sum(before.values()) if before else 0
        after_occ = sum(after.values()) if after else 0
        item = {
            "id": row["id"],
            "content": row["content"],
            "content_md5": md5,
            "kind": kind,
            "description": row["description"],
            "before": {
                "source": before_source,
                "file_count": len(before) if before else 0,
                "occurrence_count": before_occ,
                "file_counts": before,
            },
            "after": {
                "file_count": row["file_count"],
                "occurrence_count": row["occurrence_count"],
                "file_counts": after,
            },
            "diff": build_file_diff(before, after),
        }

        key = row["migrated_at"]
        if key not in batches:
            order.append(key)
            batches[key] = {
                "migrated_at": key,
                "ids": [],
                "items": [],
            }
        batches[key]["ids"].append(row["id"])
        batches[key]["items"].append(item)

    if latest and order:
        order = [order[-1]]

    result = []
    for key in order:
        b = batches[key]
        b["id_range"] = [min(b["ids"]), max(b["ids"])]
        result.append(b)
    return result


def _limit(items, limit):
    if limit and len(items) > limit:
        return items[:limit], len(items) - limit
    return items, 0


def render_text(report, limit):
    lines = []
    lines.append("迁移 file_counts 对比报告（批次数：%d）" % len(report))
    for idx, batch in enumerate(report, 1):
        items = batch["items"]
        kinds = {"new": 0, "changed": 0, "removed": 0}
        for it in items:
            kinds[it["kind"]] += 1
        lines.append("")
        lines.append(
            "==== 批次 %d | %s | %d 条 | id %d..%d | 新增 %d / 变更 %d / 删除 %d ===="
            % (
                idx,
                batch["migrated_at"],
                len(items),
                batch["id_range"][0],
                batch["id_range"][1],
                kinds["new"],
                kinds["changed"],
                kinds["removed"],
            )
        )
        for n, it in enumerate(items, 1):
            b, a = it["before"], it["after"]
            lines.append(
                "  %d. [%s] %s" % (n, it["kind"], it["content"].replace("\n", "\\n"))
            )
            if b["source"] == "none":
                lines.append(
                    "     迁移前: （无记录） file_count=0 occurrence_count=0"
                )
            else:
                lines.append(
                    "     迁移前: file_count=%d occurrence_count=%d（基准: %s）"
                    % (b["file_count"], b["occurrence_count"], b["source"])
                )
            lines.append(
                "     迁移后: file_count=%d occurrence_count=%d"
                % (a["file_count"], a["occurrence_count"])
            )
            lines.append("     描述: %s" % it["description"])

            d = it["diff"]
            for label, key, sign in (
                ("新增文件", "added", "+"),
                ("移除文件", "removed", "-"),
                ("次数变化", "changed", "~"),
            ):
                entries, more = _limit(d[key], limit)
                if not entries:
                    continue
                lines.append("     %s %d 个%s:" % (label, len(d[key]), ""))
                for e in entries:
                    if key == "changed":
                        lines.append(
                            "       %s %s: %d -> %d"
                            % (sign, e["file_path"], e["before"], e["after"])
                        )
                    elif key == "added":
                        lines.append(
                            "       %s %s: 0 -> %d" % (sign, e["file_path"], e["after"])
                        )
                    else:
                        lines.append(
                            "       %s %s: %d -> 0" % (sign, e["file_path"], e["before"])
                        )
                if more:
                    lines.append("       ... 其余 %d 个未显示（--limit 0 显示全部）" % more)
    return "\n".join(lines) + "\n"


def _md_cell(text):
    return text.replace("|", "\\|").replace("\n", "\\n")


def render_md(report, limit):
    lines = ["# 迁移 file_counts 对比报告", ""]
    lines.append("- 迁移批次数：%d" % len(report))
    for idx, batch in enumerate(report, 1):
        items = batch["items"]
        kinds = {"new": 0, "changed": 0, "removed": 0}
        for it in items:
            kinds[it["kind"]] += 1
        lines.append("")
        lines.append(
            "## 批次 %d · %s（%d 条，id %d–%d）"
            % (
                idx,
                batch["migrated_at"],
                len(items),
                batch["id_range"][0],
                batch["id_range"][1],
            )
        )
        lines.append("")
        lines.append(
            "新增 %d / 变更 %d / 删除 %d"
            % (kinds["new"], kinds["changed"], kinds["removed"])
        )
        for it in items:
            b, a = it["before"], it["after"]
            lines.append("")
            lines.append("### %s（%s）" % (_md_cell(it["content"]), it["kind"]))
            lines.append("")
            lines.append("> %s" % _md_cell(it["description"]))
            lines.append("")
            lines.append("| 指标 | 迁移前 | 迁移后 |")
            lines.append("|---|---:|---:|")
            lines.append(
                "| file_count | %d | %d |"
                % (b["file_count"], a["file_count"])
            )
            lines.append(
                "| occurrence_count | %d | %d |"
                % (b["occurrence_count"], a["occurrence_count"])
            )
            d = it["diff"]
            rows = []
            for e in d["added"]:
                rows.append(("新增", e["file_path"], e["before"], e["after"]))
            for e in d["removed"]:
                rows.append(("移除", e["file_path"], e["before"], e["after"]))
            for e in d["changed"]:
                rows.append(("变化", e["file_path"], e["before"], e["after"]))
            if rows:
                lines.append("")
                lines.append("| 变化 | file_path | 迁移前 | 迁移后 |")
                lines.append("|---|---|---:|---:|")
                for label, path, bv, av in (rows[:limit] if limit else rows):
                    lines.append("| %s | %s | %d | %d |" % (label, path, bv, av))
                if limit and len(rows) > limit:
                    lines.append("")
                    lines.append("... 其余 %d 个未显示（--limit 0 显示全部）" % (len(rows) - limit))
    return "\n".join(lines) + "\n"


def render_json(report):
    return json.dumps(report, ensure_ascii=False, indent=2) + "\n"


def main():
    parser = argparse.ArgumentParser(
        description="对比每次迁移中 file_counts 变化的 content 的迁移前/迁移后 file_counts"
    )
    parser.add_argument(
        "--dsn",
        default=os.environ.get("GAME_STRINGS_DSN", ex.DEFAULT_DSN),
        help="PostgreSQL 连接串，默认 %s" % ex.DEFAULT_DSN,
    )
    parser.add_argument("--psql", default=None, help="psql 可执行文件路径")
    parser.add_argument(
        "--format",
        choices=["text", "md", "json"],
        default="text",
        help="输出格式，默认 text",
    )
    parser.add_argument("--out", default=None, help="输出到文件（UTF-8）；默认打印到终端")
    parser.add_argument(
        "--limit",
        type=int,
        default=20,
        help="每条 content 最多显示多少个文件变化，默认 20；0 表示全部",
    )
    parser.add_argument("--latest", action="store_true", help="只看最近一次迁移")
    parser.add_argument("--grep", default=None, help="只显示 content 包含该子串的记录")
    args = parser.parse_args()

    psql_bin = ex.resolve_psql(args.psql)
    log_rows, counts_map = load_data(psql_bin, args.dsn)
    report = build_report(log_rows, counts_map, grep=args.grep, latest=args.latest)

    if args.format == "text":
        content = render_text(report, args.limit)
    elif args.format == "md":
        content = render_md(report, args.limit)
    else:
        content = render_json(report)

    if args.out:
        with open(args.out, "w", encoding="utf-8", newline="\n") as f:
            f.write(content)
        print("已写入 %s（%d 个批次）" % (args.out, len(report)))
    else:
        sys.stdout.write(content)


if __name__ == "__main__":
    main()
