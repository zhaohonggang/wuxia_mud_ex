#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
把游戏代码 / 世界数据里的中文字符串抽出来，写进数据库表 `game_strings`。

目标库：宿主机 PostgreSQL 的**辅助库** `wuxia_strings`（非游戏库），默认连接串
  postgresql://postgres:postgres@localhost:5432/wuxia_strings
脚本会自己 `CREATE TABLE IF NOT EXISTS` 建表 / 建索引，无需先跑迁移。

扫描范围（默认）：`lib/**/*.ex` 与 `data/**/*.ucl`（自动跳过 `data/world_backup*`
等带 backup 的目录、`_build` / `deps` / `test` / `node_modules` 等）。

抽取规则：
  .ex  — 双引号字符串（kind=string）、三引号 heredoc（kind=heredoc，含 @moduledoc）、
         任意 sigil（~s / ~S / ~r ...，kind=sigil）、单引号 charlist（kind=charlist）。
  .ucl — 双引号字符串（kind=string）。
  **默认不抽 `#` 注释**（需要时加 `--include-comments`，此时 kind=comment）。
  只保留**含汉字**（U+4E00–9FFF / 3400–4DBF / F900–FAFF）的条目；
  content 存源文件里引号之间的**原始文本**（保留 `\\n` 转义、不还原、不加引号）。

表结构（与 `priv/repo/migrations/20261231000000_create_game_strings.exs` 一致）：
  game_strings(id, file_path, file_type, line_no, col_no, kind, content,
               inserted_at, updated_at)
  file_path 为仓库相对路径（POSIX 分隔符）；line_no / col_no 为字面量起始位置（1 基）。

写入方式：整表快照 —— 单事务里 `CREATE TABLE IF NOT EXISTS` + `TRUNCATE` + `COPY FROM STDIN`
（CSV），幂等，重复跑不会产生重复行。

用法（Windows / Linux 通用，纯标准库 + 本机 psql）：
  python scripts\\extract_chinese_strings.py                 # 抽取并写库
  python scripts\\extract_chinese_strings.py --dry-run       # 只统计，不写库
  python scripts\\extract_chinese_strings.py --include-comments
  python scripts\\extract_chinese_strings.py --dsn postgresql://postgres:postgres@localhost:5432/wuxia_strings

Windows 下 psql 自动在 PATH、`C:\\Program Files\\PostgreSQL\\*\\bin` 里查找；也可用
`--psql "C:\\Program Files\\PostgreSQL\\18\\bin\\psql.exe"` 指定。
"""
import argparse
import bisect
import csv
import glob
import io
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime

def _configure_output():
    """Windows 控制台编码适配（中文 Windows 默认 GBK/cp936）：

    - 任何平台都只放宽错误处理（无法编码的字符替换，不崩）；
    - 原生 Windows 下若 stdout 被重定向 / 管道（PowerShell、cmd 重定向），按控制台
      代码页（`GetConsoleOutputCP`）编码输出，避免 PowerShell 按 GBK 解码 UTF-8 乱码；
    - Git Bash / MSYS（`MSYSTEM` / `TERM` 存在）保持 UTF-8 不动。
    """
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")
        except (AttributeError, ValueError, OSError):
            pass
    if os.name != "nt" or os.environ.get("MSYSTEM"):
        return
    try:
        import ctypes

        cp = ctypes.windll.kernel32.GetConsoleOutputCP()
    except Exception:
        return
    if not cp:
        return
    enc = "utf-8" if cp == 65001 else "cp%d" % cp
    for stream in (sys.stdout, sys.stderr):
        try:
            if not stream.isatty():
                stream.reconfigure(encoding=enc, errors="replace")
        except (AttributeError, ValueError, OSError):
            pass


_configure_output()

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

DEFAULT_ROOTS = ["lib", "data"]
DEFAULT_DSN = "postgresql://postgres:postgres@localhost:5432/wuxia_strings"
EXTS = (".ex", ".ucl")
EXCLUDE_DIR_NAMES = {"_build", "deps", "test", "node_modules", ".git", "assets", "tmp", "rel"}

CJK_RE = re.compile(r"[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]")
SIGIL_PAIRS = {"(": ")", "[": "]", "{": "}", "<": ">"}


def has_cjk(text):
    return bool(CJK_RE.search(text))


def _excluded_dir(name):
    return name in EXCLUDE_DIR_NAMES or "backup" in name.lower()


# ---------------------------------------------------------------------------
# 扫描器：返回 [(起始下标, kind, content)]，下标指向字面量起点（引号 / `#` / `~`）
# ---------------------------------------------------------------------------
def _skip_interp(text, j):
    """j 指向 `#{` 的 `#`；返回匹配的 `}` 之后的下标（跳过嵌套字符串）。"""
    n = len(text)
    depth = 0
    k = j + 1
    while k < n:
        ch = text[k]
        if ch == "{":
            depth += 1
            k += 1
        elif ch == "}":
            depth -= 1
            k += 1
            if depth == 0:
                return k
        elif ch == '"':
            _, k = _scan_dq(text, k, interp=True)
        elif ch == "'":
            k = _scan_sq(text, k)
        else:
            k += 1
    return n


def _scan_dq(text, i, interp=True):
    """i 指向开头的 `"`；返回 (内容结束下标, 闭合引号之后的下标)。"""
    n = len(text)
    j = i + 1
    while j < n:
        ch = text[j]
        if ch == "\\":
            j += 2
            continue
        if interp and ch == "#" and j + 1 < n and text[j + 1] == "{":
            j = _skip_interp(text, j)
            continue
        if ch == '"':
            return j, j + 1
        j += 1
    return n, n


def _scan_sq(text, i):
    n = len(text)
    j = i + 1
    while j < n:
        ch = text[j]
        if ch == "\\":
            j += 2
            continue
        if ch == "'":
            return j + 1
        j += 1
    return n


def _scan_sigil(text, i):
    """i 指向 `~s` / `~S` 的 `~`；返回 (内容结束下标, 闭合之后的下标)。"""
    n = len(text)
    j = i + 2
    if j >= n:
        return n, n
    opener = text[j]
    closer = SIGIL_PAIRS.get(opener, opener)
    paired = opener in SIGIL_PAIRS
    depth = 1 if paired else 0
    j += 1
    while j < n:
        ch = text[j]
        if ch == "\\":
            j += 2
            continue
        if paired:
            if ch == opener:
                depth += 1
            elif ch == closer:
                depth -= 1
                if depth == 0:
                    return j, j + 1
        elif ch == closer:
            return j, j + 1
        j += 1
    return n, n


def scan_ex(text):
    out = []
    n = len(text)
    i = 0
    while i < n:
        ch = text[i]
        if ch == "#":
            j = text.find("\n", i)
            if j == -1:
                j = n
            out.append((i, "comment", text[i + 1:j].strip()))
            i = j
            continue
        if ch == '"':
            if text.startswith('"""', i):
                # 跳过 @moduledoc """...""" 和 @doc """..."""，不把文档字符串里的大段混合文本当作文案提取
                k = i - 1
                while k >= 0 and text[k] in ' \t\r\n':
                    k -= 1
                if k >= 0:
                    start = k
                    while start >= 0 and text[start] not in ' \t\r\n':
                        start -= 1
                    word = text[start + 1:k + 1]
                    if word in ('@moduledoc', '@doc'):
                        j = text.find('"""', i + 3)
                        if j == -1:
                            j = n
                        i = j + 3
                        continue
                j = text.find('"""', i + 3)
                if j == -1:
                    j = n
                out.append((i, "heredoc", text[i + 3:j]))
                i = j + 3
            else:
                end, nxt = _scan_dq(text, i)
                out.append((i, "string", text[i + 1:end]))
                i = nxt
            continue
        if ch == "~" and i + 2 < n and text[i + 1].isalpha() and text[i + 2] in "([{<\"'|/":
            # 任意 sigil（~s / ~S / ~r / ~w ...）：先按 sigil 整体跳过，
            # 避免把 ~r/...'/ 里的单引号误当成 charlist 起点。
            if text.startswith('"""', i + 2):
                j = text.find('"""', i + 5)
                if j == -1:
                    j = n
                out.append((i, "sigil", text[i + 5:j]))
                i = j + 3
            else:
                end, nxt = _scan_sigil(text, i)
                out.append((i, "sigil", text[i + 3:end]))
                i = nxt
            continue
        if ch == "'":
            end = _scan_sq(text, i)
            out.append((i, "charlist", text[i + 1:max(i + 1, end - 1)]))
            i = end
            continue
        i += 1
    return out


def scan_ucl(text):
    out = []
    n = len(text)
    i = 0
    while i < n:
        ch = text[i]
        if ch == "#":
            j = text.find("\n", i)
            if j == -1:
                j = n
            out.append((i, "comment", text[i + 1:j].strip()))
            i = j
            continue
        if ch == '"':
            end, nxt = _scan_dq(text, i, interp=False)
            out.append((i, "string", text[i + 1:end]))
            i = nxt
            continue
        i += 1
    return out


def _line_starts(text):
    starts = [0]
    for m in re.finditer("\n", text):
        starts.append(m.end())
    return starts


def _line_col(starts, idx):
    line_no = bisect.bisect_right(starts, idx)
    return line_no, idx - starts[line_no - 1] + 1


# ---------------------------------------------------------------------------
# 收集
# ---------------------------------------------------------------------------
def collect(roots, include_comments):
    rows = []
    files_scanned = 0
    files_matched = 0
    by_kind = {}
    by_type = {}

    for root in roots:
        abs_root = root if os.path.isabs(root) else os.path.join(REPO_ROOT, root)
        if not os.path.exists(abs_root):
            print("[warn] 跳过不存在的路径：%s" % root, file=sys.stderr)
            continue
        for dirpath, dirnames, filenames in os.walk(abs_root):
            dirnames[:] = sorted(d for d in dirnames if not _excluded_dir(d))
            for fn in sorted(filenames):
                ext = os.path.splitext(fn)[1].lower()
                if ext not in EXTS:
                    continue
                path = os.path.join(dirpath, fn)
                rel = os.path.relpath(path, REPO_ROOT).replace(os.sep, "/")
                files_scanned += 1
                try:
                    with open(path, "r", encoding="utf-8", errors="replace") as f:
                        text = f.read()
                except OSError as exc:
                    print("[warn] 读取失败 %s: %s" % (rel, exc), file=sys.stderr)
                    continue

                entries = scan_ex(text) if ext == ".ex" else scan_ucl(text)
                starts = _line_starts(text)
                matched = 0
                for idx, kind, content in entries:
                    if kind == "comment" and not include_comments:
                        continue
                    if not has_cjk(content):
                        continue
                    line_no, col_no = _line_col(starts, idx)
                    rows.append((rel, ext[1:], line_no, col_no, kind, content))
                    matched += 1
                    by_kind[kind] = by_kind.get(kind, 0) + 1
                    by_type[ext[1:]] = by_type.get(ext[1:], 0) + 1
                if matched:
                    files_matched += 1

    return rows, files_scanned, files_matched, by_kind, by_type


# ---------------------------------------------------------------------------
# 写库
# ---------------------------------------------------------------------------
def resolve_psql(cli):
    if cli:
        return cli
    found = shutil.which("psql")
    if found:
        return found
    if os.environ.get("PSQL"):
        return os.environ["PSQL"]
    patterns = [
        r"C:\Program Files\PostgreSQL\*\bin\psql.exe",
        r"C:\Program Files (x86)\PostgreSQL\*\bin\psql.exe",
        r"C:\PostgreSQL\*\bin\psql.exe",
    ]
    for pattern in patterns:
        hits = sorted(glob.glob(pattern), reverse=True)
        if hits:
            return hits[0]
    for cand in ("/usr/bin/psql", "/usr/local/bin/psql"):
        if os.path.exists(cand):
            return cand
    raise SystemExit(
        "找不到 psql：请确认已安装 PostgreSQL 客户端，或用 --psql 指定 psql.exe 的完整路径"
    )


TABLE_DDL = """
CREATE TABLE IF NOT EXISTS game_strings (
  id bigserial PRIMARY KEY,
  file_path varchar(255) NOT NULL,
  file_type varchar(255) NOT NULL,
  line_no integer NOT NULL,
  col_no integer NOT NULL,
  kind varchar(255) NOT NULL,
  content text NOT NULL,
  inserted_at timestamp(0) without time zone NOT NULL,
  updated_at timestamp(0) without time zone NOT NULL
);
CREATE INDEX IF NOT EXISTS game_strings_file_path_index ON game_strings (file_path);
CREATE INDEX IF NOT EXISTS game_strings_kind_index ON game_strings (kind);
CREATE UNIQUE INDEX IF NOT EXISTS game_strings_location_uniq
  ON game_strings (file_path, line_no, col_no, kind);
"""


def load_rows(dsn, rows, psql_bin, now_str):
    buf = io.StringIO()
    writer = csv.writer(buf, lineterminator="\n", quoting=csv.QUOTE_ALL)
    for file_path, file_type, line_no, col_no, kind, content in rows:
        writer.writerow(
            [file_path, file_type, line_no, col_no, kind, content, now_str, now_str]
        )

    sql = (
        TABLE_DDL
        + "\nTRUNCATE TABLE game_strings RESTART IDENTITY;\n"
        + "COPY game_strings (file_path, file_type, line_no, col_no, kind, content,"
        + " inserted_at, updated_at) FROM STDIN WITH (FORMAT csv);\n"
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


# ---------------------------------------------------------------------------
def main():
    parser = argparse.ArgumentParser(
        description="抽取 .ex/.ucl 中的中文字符串并写入 game_strings 表"
    )
    parser.add_argument(
        "--roots",
        nargs="+",
        default=DEFAULT_ROOTS,
        help="扫描根目录（相对仓库根或绝对路径），默认：lib data",
    )
    parser.add_argument(
        "--dsn",
        default=os.environ.get("GAME_STRINGS_DSN", DEFAULT_DSN),
        help="PostgreSQL 连接串，默认 %s" % DEFAULT_DSN,
    )
    parser.add_argument("--psql", default=None, help="psql 可执行文件路径")
    parser.add_argument(
        "--include-comments",
        action="store_true",
        help="同时抽取 # 注释里的中文（默认不抽，只抽字符串字面量）",
    )
    parser.add_argument("--no-comments", action="store_true", help=argparse.SUPPRESS)
    parser.add_argument("--dry-run", action="store_true", help="只统计，不写数据库")
    args = parser.parse_args()

    include_comments = args.include_comments and not args.no_comments
    rows, files_scanned, files_matched, by_kind, by_type = collect(
        args.roots, include_comments=include_comments
    )

    print("扫描文件数：%d（含中文的文件：%d）" % (files_scanned, files_matched))
    print("中文字符串条目：%d（注释：%s）" % (len(rows), "包含" if include_comments else "不含"))
    print("按文件类型：%s" % ", ".join("%s=%d" % (k, v) for k, v in sorted(by_type.items())))
    print("按 kind：%s" % ", ".join("%s=%d" % (k, v) for k, v in sorted(by_kind.items())))

    counts = {}
    for row in rows:
        counts[row[0]] = counts.get(row[0], 0) + 1
    top = sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))[:10]
    print("条目最多的文件：")
    for path, n in top:
        print("  %6d  %s" % (n, path))

    if args.dry_run:
        print("[dry-run] 未写数据库。")
        return

    psql_bin = resolve_psql(args.psql)
    now_str = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    load_rows(args.dsn, rows, psql_bin, now_str)
    print("已写入 %s 的 game_strings：%d 行（TRUNCATE + COPY，单事务）" % (args.dsn, len(rows)))


if __name__ == "__main__":
    main()
