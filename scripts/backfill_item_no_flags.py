#!/usr/bin/env python
"""P0-5: backfill LPC `set("no_drop"/"no_get"/"no_put"/"no_sell", …)` into
`items` blocks' `meta` blocks (int-1 and custom-string forms both kept).

Why
---
* `no_drop` had no Item.Meta field and no loader parse at all — the 3 existing
  UCL `no_drop = 1` lines were dead data, and drop's consumer branch was dead.
* `no_get`/`no_put`/`no_sell` already have fields + loader parse, but UCL
  coverage is sparse vs LPC (e.g. no_sell: 73 lines in UCL vs 315 LPC sets).

Value fidelity
--------------
* int-form `1` → bare `1` (`no_drop = 1`).
* string-form → the original literal verbatim (incl. trailing `\n` escapes):
  string values are player-visible custom refusal texts in LPC
  (drop.c/give.c/dealer.c notify_fail(stringp ? text : default)).
  Normalising them to `true` would lose those texts — never do it.
* Only `create()`-segment assignments count. Function-level/runtime sets
  (e.g. giftbox's `set("no_drop", 0)` inside a function, muding's dynamic
  `name() + "…"` no_get) are skipped: they have no definition-side value.
* Strings containing characters UCL forbids (`; [ ]` or `\"`) are skipped
  and reported — nothing like that exists in the current corpus.
* Existing keys in a block are never touched (per-key idempotency).

Scope notes
-----------
* `no_steal` / `no_clone` / `no_get_from` / `no_store` are NOT backfilled
  here (see docs IMPLEMENTATION_GAP P0-5 follow-ups): no item-side consumer
  in EX for the first two; NPC no_get_from is tmp-state.
* `characters` blocks are skipped (room/NPC-side no_* are different axes).

Safety (same protocol as backfill_item_max_liquid.py)
-----------------------------------------------------
* dry-run default, `--apply` writes
* two-phase: plan all zones in memory, gate (insertion-only + validate_ucl
  regression check), THEN backup, THEN write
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

KEYS = ["no_drop", "no_get", "no_put", "no_sell"]

GEN = re.compile(r"^#\s*Generated from\s+(\S+)\s+by LPCConverter\s*$")
# clone_lib 与历次回填批次在块前写 `# Source: <path>`（相对或绝对均有）；
# 识别它，命中时优先于区级 Generated 头。
SOURCE = re.compile(r"^#\s*Source:\s*(\S+)\s*$")
LPC = re.compile(r"^#\s*LPC:\s*(\S+)")
OPEN = re.compile(r'^\s*(items|characters)\s+"([^"]+)"\s*\{\s*$')
META_OPEN = re.compile(r'^\s{6}meta\s*=\s*\{\s*$')

CREATE_SEG = re.compile(r"void\s+create\s*\(\s*\)\s*\{(.*?)\n\}", re.S)
SET_FLAG = re.compile(
    r'set\s*\(\s*"(' + "|".join(KEYS) + r')"\s*,\s*(.*?)\s*\)\s*;', re.S
)


def norm(path):
    p = path.replace("\\", "/").lower()
    # Attribute comments come in three shapes: absolute
    # (C:/files/git/mud/clone/...), corpus-relative (clone/...), and
    # mud-relative (/clone/...). Normalise all to corpus-relative.
    for pre in ("c:/files/git/mud/",):
        if p.startswith(pre):
            return p[len(pre):]
    return p.lstrip("/")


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
    """Yield (kind, key, source, open_idx, close_idx, mode) per top-level block.

    Attribution priority (P0-5): block-internal `# LPC:` > nearest preceding
    `# Source:` comment (clone_lib / prior backfill batches) > zone
    `# Generated from` header. The max_liquid precedent only handled the
    last two; clone_lib.ucl alone carries 401 `# LPC:` markers.

    `mode` is "lpc" / "source" / "header" / None — header-sourced blocks
    are only trustworthy when the source basename matches the block key
    (copy blocks after a header would otherwise inherit the header's file).
    """
    depth = 0
    pending = None
    header = None
    block_source = None
    # `# Source:` only counts when it immediately precedes the block
    # (blank/comment lines allowed in between). A stale Source comment from
    # a previous block must never leak into the next one — that misattributed
    # city.ucl's table.c onto 5 unrelated blocks in the first dry-run.
    for i, line in enumerate(lines):
        if depth == 0:
            stripped = line.strip()
            if stripped == "" or stripped.startswith("#"):
                m = GEN.match(stripped)
                if m:
                    header = norm(m.group(1))
                    block_source = None
                    continue
                sm = SOURCE.match(stripped)
                if sm:
                    block_source = norm(sm.group(1))
                continue
            om = OPEN.match(line)
            if om:
                if block_source:
                    pending = (om.group(1), om.group(2), block_source, i, "source")
                elif header:
                    pending = (om.group(1), om.group(2), header, i, "header")
                else:
                    pending = (om.group(1), om.group(2), None, i, None)
            # Any other code line at top level invalidates a pending Source.
            block_source = None
        nxt = depth + skeleton_delta(line)
        if pending is not None and depth != 0 and nxt == 0:
            kind, key, src, start, mode = pending
            resolved = src
            for j in range(start + 1, i):
                lm = LPC.match(lines[j].strip())
                if lm:
                    resolved = norm(lm.group(1))
                    mode = "lpc"
                    break
            yield kind, key, resolved, start, i, mode
            pending = None
        depth = nxt


def find_meta_block(lines, start, close):
    """Within items block [start+1, close-1], find `meta = { ... }` sub-block."""
    i = start + 1
    while i < close:
        if META_OPEN.match(lines[i]):
            depth = 1
            j = i + 1
            while j < close:
                depth += skeleton_delta(lines[j])
                if depth == 0:
                    return i, j
                j += 1
            return i, j - 1
        i += 1
    return None, None


def collect_sources():
    """Return ({norm_path: {key: ucl_value_text}}, skipped_list).

    ucl_value_text is `1` for int-form or the original quoted literal.
    """
    found = {}
    skipped = []
    for root, _dirs, files in os.walk(CORPUS):
        for fn in files:
            if not fn.endswith(".c"):
                continue
            path = os.path.join(root, fn)
            with open(path, encoding="utf-8", errors="replace") as fh:
                src = fh.read()
            if not any('"%s"' % k in src for k in KEYS):
                continue
            segm = CREATE_SEG.search(src)
            if not segm:
                continue
            seg = segm.group(1)
            vals = {}
            for m in SET_FLAG.finditer(seg):
                key, raw = m.group(1), m.group(2).strip()
                if raw == "1":
                    vals[key] = "1"
                elif raw.startswith('"') and raw.endswith('"') and len(raw) >= 2:
                    body = raw[1:-1]
                    # Reject multi-literal concatenations ("..." "...") and
                    # any UCL-illegal content: EX UCL has no string concat.
                    if '"' in body or any(c in body for c in ";[]") or '\\"' in body:
                        skipped.append((norm(path), key, raw[:60]))
                        continue
                    vals[key] = raw
                else:
                    skipped.append((norm(path), key, "expr:" + raw[:60]))
            if vals:
                found[norm(path)] = vals
    return found, skipped


def collect_cross_zone(sources):
    """Second attribution pass for copy blocks without source comments.

    Many UCL zones carry verbatim copies of another zone's items block
    (e.g. city.ucl's changjian, copied from changan.ucl, with no
    `# Source:` note). For such blocks we look the block key up across
    all zones: if some other zone's block with the same key is properly
    attributed to a source that carries no_* values, the copy inherits
    them. Keys whose copies disagree are skipped (reported).

    Returns {block_key: {no_key: ucl_text}}.
    """
    by_key = {}
    conflicts = set()
    for fn in sorted(os.listdir(WORLD)):
        if not fn.endswith(".ucl"):
            continue
        lines = open(os.path.join(WORLD, fn), encoding="utf-8").read().split("\n")
        for kind, key, src, _start, _close, mode in iter_blocks(lines):
            if kind != "items" or src is None or src not in sources:
                continue
            if mode in ("header", None):
                continue  # not trustworthy as a definition site
            # Only trust sources whose basename matches the block key
            # (a zone header leak has a mismatched basename).
            base = os.path.basename(src)
            if base != key + ".c" and base != key:
                continue
            vals = sources[src]
            if key in by_key and by_key[key] != vals:
                conflicts.add(key)
            else:
                by_key[key] = vals
    for k in conflicts:
        by_key.pop(k, None)
    return by_key, conflicts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true", help="write files (default: dry-run)")
    args = ap.parse_args()

    try:
        import validate_ucl as _vucl
    except Exception:
        _vucl = None

    sources, skipped = collect_sources()
    n_sets = sum(len(v) for v in sources.values())
    print("LPC files with create-time no_* sets: %d (%d assignments)"
          % (len(sources), n_sets))
    for s in skipped:
        print("  SKIP %s %s = %s" % s)
    cross, conflicts = collect_cross_zone(sources)
    print("cross-zone copy blocks resolvable: %d (conflicts: %s)"
          % (len(cross), ", ".join(sorted(conflicts)) or "none"))

    planned = []
    stats = {
        "zones": 0,
        "blocks_written": 0,
        "blocks_skipped": 0,
        "blocks_no_meta": 0,
        "blocks_no_source": 0,
        "inserted_lines": 0,
        "by_key": {k: 0 for k in KEYS},
    }
    for fn in sorted(os.listdir(WORLD)):
        if not fn.endswith(".ucl"):
            continue
        path = os.path.join(WORLD, fn)
        with open(path, encoding="utf-8") as fh:
            orig = fh.read()
        lines = orig.split("\n")

        insertions = []  # (meta_close_idx, [lines to insert])
        # Guard: one LPC source must never fan out to many blocks silently.
        # (First dry-run: a leaked `# Source:` note attributed table.c to
        # 5 unrelated city blocks.)
        src_block_count = {}
        blocks = list(iter_blocks(lines))
        for kind, key, src, _start, close, mode in blocks:
            if kind == "items" and src in sources:
                src_block_count[src] = src_block_count.get(src, 0) + 1
        poisoned = {s for s, n in src_block_count.items() if n > 3}
        for s in sorted(poisoned):
            print("  !! %s maps to %d items blocks -- skipped (misattribution?)"
                  % (s, src_block_count[s]))
        for kind, key, src, _start, close, mode in blocks:
            if kind != "items":
                continue
            if src in poisoned:
                continue
            vals = sources.get(src) if src else None
            if vals is not None and mode in ("header", None):
                # Zone-header attribution legitimately covers the converter's
                # own block(s) right under the header, but also any later
                # copy blocks in the same zone. Distinguish: header mode is
                # trusted only when this source is attributed to at most
                # `MAX_HEADER_BLOCKS` blocks in the zone (the poisoned guard
                # above already drops >3 fans); a same-named key match is
                # trusted unconditionally.
                base = os.path.basename(src)
                if base != key + ".c" and base != key and src_block_count.get(src, 0) > 1:
                    vals = None
            if vals is None:
                # No (or unusable) attribution: fall back to cross-zone copy.
                vals = cross.get(key)
            if vals is None:
                stats["blocks_no_source"] += 1
                continue
            body = "\n".join(lines[_start + 1:close])

            todo = []
            for k in KEYS:
                if k not in vals:
                    continue
                if re.search(r"^\s{8}%s\s*=" % k, body, re.M):
                    continue  # already present — idempotent skip
                todo.append("        %s = %s" % (k, vals[k]))

            if not todo:
                stats["blocks_skipped"] += 1
                continue

            meta_open, meta_close = find_meta_block(lines, _start, close)
            if meta_open is None:
                stats["blocks_no_meta"] += 1
                continue

            insertions.append((meta_close, todo))
            for ln in todo:
                stats["by_key"][ln.strip().split(" =")[0]] += 1

        if not insertions:
            continue

        new_lines = list(lines)
        for close_idx, block_lines in sorted(insertions, key=lambda x: -x[0]):
            for line_text in reversed(block_lines):
                new_lines.insert(close_idx, line_text)
        new = "\n".join(new_lines)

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
