#!/usr/bin/env python
"""§60 backpack meta: backfill `base_unit`/`combined`/`no_clone`/`no_store`/`money_id`
from LPC into `items` blocks' `meta` block.

LPC semantics
-------------
- `base_unit`: `inherit/item/combined.c` 基准量词（`query("base_unit")`）；货币在
  `clone/money/*.c` 各自 `set("base_unit", "两"/"文"/"张")`。
- `combined`: `inherit COMBINED_ITEM;` / `inherit MONEY;`（MONEY 继承 combined）
  — EX 侧仅取其存在性做 take ≥100 的 `can_combine_to` 门槛与随机忙跳过；
  单实例 amount 模型是二期，不在此回填 amount。
- `no_clone`: LPC `is_no_clone()` 对应的 `set("no_clone", 1)` / F_NOCLONE;
  `no_store`: `set("no_store", 1)`。store 时与 `no_put` 同段拦截
  （`user_storage.c` L304）。`no_put` 已有字段/回填，不重复写。

来源附件
----------
combined 的判据是源文件含 `inherit COMBINED_ITEM` 或 `inherit MONEY`；
其余按各自 `set("...")` 键扫描，值取字面量（字符串/整数）。

安全（同 backfill_item_max_liquid.py 协议）
----------------------
* dry-run 默认，`--apply` 写盘
* 两阶段：先把所有区的改动在内存里算完并过门禁（insertion-only +
  validate_ucl 完整 issue 集合比对、行号归一化），**全过**才备份、才写盘
* 备份写盘 **之前** 完成
* 幂等：key 已在 meta 的块跳过该 key
"""
import argparse
import datetime
import difflib
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

CORPUS = r"C:\files\git\mud"
WORLD = os.path.join(ROOT, "data", "world")
TMP = os.path.join(ROOT, "tmp")

KEYS = ("base_unit", "combined", "no_clone", "no_store", "money_id")

GEN = re.compile(r"^#\s*Generated from\s+(\S+)\s+by LPCConverter\s*$")
# clone_lib.ucl 用 `# Source: <path>` 头（convert_clone_lib.py 的增量追加块），
# max_liquid 模板的 GEN 不认这一形态 → clone_lib 全区漏扫（§60 实测：
# 金块 money_id 靠既有字段、full1.combined 未回填）。一并认领。
SOURCE = re.compile(r"^#\s*Source:\s*(\S+)")
LPC = re.compile(r"^#\s*LPC:\s*(\S+)")
OPEN = re.compile(r'^\s*(items|characters)\s+"([^"]+)"\s*\{\s*$')

# `meta = {` 行（6 空缩进，与 name/description 同级）
META_OPEN = re.compile(r'^\s{6}meta\s*=\s*\{\s*$')

INHERIT_COMBINED = re.compile(r'inherit\s+(COMBINED_ITEM|MONEY)\s*;')
SET_STR = {k: re.compile(r'set\s*\(\s*"%s"\s*,\s*"((?:[^"\\]|\\.)*)"' % k)
           for k in ("base_unit", "money_id")}
SET_INT = {k: re.compile(r'set\s*\(\s*"%s"\s*,\s*(-?\d+)' % k)
           for k in ("no_clone", "no_store")}


def _unquote(s):
    return s.replace('\\"', '"').replace("\\\\", "\\")


def _parse_sources(src_text):
    """Return {key: ucl_literal} for one LPC source, or None if nothing to add."""
    out = {}
    if INHERIT_COMBINED.search(src_text):
        out["combined"] = "1"
    for k, rx in SET_STR.items():
        m = rx.search(src_text)
        if m:
            v = _unquote(m.group(1)).strip()
            if v:
                out[k] = '"%s"' % v.replace('"', '\\"')
    for k, rx in SET_INT.items():
        m = rx.search(src_text)
        if m and int(m.group(1)) != 0:
            out[k] = "1"
    return out or None


def norm(path):
    return path.replace("\\", "/").lower()


def skeleton_delta(line):
    """Net brace count for one line, ignoring comments and string bodies."""
    out = []
    in_str = False
    i = 0
    while i < len(line):
        ch = line[i]
        if not in_str and ch == "#":
            break
        if in_str:
            if ch == "\\":
                i += 2
                continue
            if ch == '"':
                in_str = False
            out.append(" ")
        else:
            if ch == '"':
                in_str = True
                out.append(" ")
            else:
                out.append(ch)
        i += 1
    s = "".join(out)
    return s.count("{") - s.count("}")


def iter_blocks(lines):
    """Yield (kind, key, source, open_idx, close_idx) per block.

    Source attribution: block-internal `# LPC: <path>` wins over the
    nearest `# Generated from` header.
    """
    depth = 0
    pending = None
    header = None
    for i, line in enumerate(lines):
        m = GEN.match(line.strip()) or SOURCE.match(line.strip())
        if m and depth == 0:
            header = norm(m.group(1))
        if depth == 0:
            om = OPEN.match(line)
            if om:
                pending = (om.group(1), om.group(2), header, i)
        nxt = depth + skeleton_delta(line)
        if pending is not None and depth != 0 and nxt == 0:
            kind, key, src, start = pending
            resolved = src
            for j in range(start + 1, i):
                lm = LPC.match(lines[j].strip())
                if lm and resolved in (None, header):
                    resolved = norm(lm.group(1))
            yield kind, key, resolved, start, i
            pending = None
        depth = nxt


def find_meta_block(lines, start, close):
    """Within items block [start+1, close-1], find `meta = { ... }` sub-block.

    Returns (meta_open_idx, meta_close_idx) or (None, None) if absent.
    """
    i = start + 1
    while i < close:
        if META_OPEN.match(lines[i]):
            # brace-count to find matching close
            depth = 1
            j = i + 1
            while j < close:
                d = skeleton_delta(lines[j])
                depth += d
                if depth == 0:
                    return i, j
                j += 1
            return i, j - 1  # unmatched; treat rest of items block as meta
        i += 1
    return None, None


def collect_sources():
    """Return dict: source_path -> {key: ucl_literal}."""
    found = {}
    for root, _dirs, files in os.walk(CORPUS):
        for fn in files:
            if not fn.endswith((".c", ".h")):
                continue
            path = os.path.join(root, fn)
            with open(path, encoding="utf-8", errors="replace") as fh:
                src = fh.read()
            vals = _parse_sources(src)
            if vals:
                found[norm(path)] = vals
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true", help="write files (default: dry-run)")
    args = ap.parse_args()

    try:
        import validate_ucl as _vucl
    except Exception:
        _vucl = None

    sources = collect_sources()
    print("source files with backpack meta: %d" % len(sources))

    planned = []
    stats = {
        "zones": 0,
        "blocks_written": 0,
        "blocks_skipped": 0,
        "blocks_no_meta": 0,
        "inserted_lines": 0,
    }
    for fn in sorted(os.listdir(WORLD)):
        if not fn.endswith(".ucl"):
            continue
        path = os.path.join(WORLD, fn)
        with open(path, encoding="utf-8") as fh:
            orig = fh.read()
        lines = orig.split("\n")

        insertions = []  # (meta_close_idx, [lines to insert])
        for kind, key, src, _start, close in iter_blocks(lines):
            if kind != "items" or src not in sources:
                continue
            body = "\n".join(lines[_start + 1:close])
            pending = {k: v for k, v in sources[src].items()
                       if not re.search(r"^\s{8}%s\s*=" % re.escape(k), body, re.M)}
            if not pending:
                stats["blocks_skipped"] += 1
                continue

            meta_open, meta_close = find_meta_block(lines, _start, close)
            if meta_open is None:
                stats["blocks_no_meta"] += 1
                continue

            block_lines = ["        %s = %s" % (k, pending[k]) for k in KEYS if k in pending]
            insertions.append((meta_close, block_lines))

        if not insertions:
            continue

        # build new text (insert bottom-up so indices stay valid)
        new_lines = list(lines)
        for close_idx, block_lines in sorted(insertions, key=lambda x: -x[0]):
            for line_text in reversed(block_lines):
                new_lines.insert(close_idx, line_text)
        new = "\n".join(new_lines)

        # gate: no new validation issues
        if _vucl is not None:
            regressions = sorted(
                _norm_issues(_vucl._run_checks(new.encode("utf-8")))
                - _norm_issues(_vucl._run_checks(orig.encode("utf-8")))
            )
            if regressions:
                print("  !! %s self-gate blocked: %s" % (fn, regressions[:3]))
                return 2

        ok, why = _is_insertion_only(orig, new)
        if not ok:
            print("  !! %s is not insertion-only (%s) -- aborting" % (fn, why))
            return 2

        delta = len(new.split("\n")) - len(orig.split("\n"))
        stats["zones"] += 1
        stats["blocks_written"] += len(insertions)
        stats["inserted_lines"] += delta
        planned.append((path, new))
        print("  %-18s +%-4d lines  (%d blocks)"
              % (fn, delta, len(insertions)))

    print(__import__("json").dumps(stats, ensure_ascii=False))

    if not args.apply:
        print("dry-run only; re-run with --apply to write")
        return 0
    if not planned:
        print("nothing to write")
        return 0

    # Phase 2: backup BEFORE the first write.
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    backup = os.path.join(TMP, "backup-%s" % stamp)
    os.makedirs(backup, exist_ok=True)
    for path, _ in planned:
        rel = os.path.relpath(path, WORLD)
        dst = os.path.join(backup, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(path, dst)
    print("backed up %d files to %s" % (len(planned), backup))

    for path, new in planned:
        with open(path, "w", encoding="utf-8", newline="") as fh:
            fh.write(new)
    print("wrote %d files (+%d lines)" % (len(planned), stats["inserted_lines"]))
    return 0


def _norm_issues(issues):
    return {(n, re.sub(r"line \d+", "line N", m or "")) for n, m in issues}


def _is_insertion_only(orig_text, new_text):
    a = orig_text.split("\n")
    b = new_text.split("\n")
    if len(b) <= len(a):
        return False, "line count did not grow"
    sm = difflib.SequenceMatcher(None, a, b, autojunk=False)
    for tag, i1, _i2, _j1, _j2 in sm.get_opcodes():
        if tag in ("delete", "replace"):
            return False, "%s at orig line %d" % (tag, i1 + 1)
    return True, ""


if __name__ == "__main__":
    sys.exit(main())
