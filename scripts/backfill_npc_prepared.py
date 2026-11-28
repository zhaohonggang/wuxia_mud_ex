#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""UG-05 #899：LPC prepare_skill 初始技能准备 → UCL `prepared` 回填。

LPC `prepare_skill("<usage>", "<skill>")`（339 个 class 真身文件）是 NPC 出生时
的技能准备状态；ex 侧 Stats.prepared 恒空导致绝招判定
`Stats.prepared_perform(stats, "cuff")` 永远为 nil（相关绝招对 NPC 不可用）。

按 NPC 中文名定位所有 UCL characters 块，块内无 `prepared` 时插入
`prepared = { usage = "skill" ... }`（usage 键下划线原样）。
"""
import re
import sys
from pathlib import Path

NAME_RE = re.compile(r'set_name\((?:\w+\s+)?"([^"]+?)"\s*(?:NOR)?\s*(?:,\s*\(\{)?')
PREP_RE = re.compile(r'prepare_skill\(\s*"([\w-]+)"\s*,\s*"([\w-]+)"\s*\)')
CHAR_RE = re.compile(r'characters "([\w]+)" \{')


def lpc_prepared(path: Path):
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = [l for l in text.split("\n") if not l.lstrip().startswith("//")]
    body = "\n".join(lines)
    pairs = PREP_RE.findall(body)
    nm = NAME_RE.search(body)
    name = nm.group(1).strip() if nm else None
    # 同一 usage 多次 prepare_skill：LPC 后者覆盖前者
    merged = {}
    for usage, skill in pairs:
        merged[usage] = skill
    return name, merged


def block_close(blk):
    """返回 characters 块闭合 `}` 的索引（引号感知的深度扫描）。

    不能用 rfind("\n    }")：块内 meta/guarder 的内层闭合也可能是 4 空格缩进，
    会把 prepared 插进 meta 里（shen_type 回填时踩过同类坑）。
    """
    depth = 1
    in_str = False
    i = 0
    while i < len(blk):
        c = blk[i]
        if in_str:
            if c == "\\":
                i += 2
                continue
            if c == '"':
                in_str = False
        else:
            if c == '"':
                in_str = True
            elif c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
                if depth == 0:
                    return i
        i += 1
    return -1


def process(apply=False):
    ucls = {u: u.read_text(encoding='utf-8') for u in sorted(Path("data/world").glob("*.ucl"))}
    total_blocks = 0
    total_npcs = 0
    report = []

    root = Path(r"C:/files/git/mud/kungfu/class")
    for f in sorted(root.rglob("*.c")):
        try:
            name, prepared = lpc_prepared(f)
        except OSError:
            continue
        if not name or not prepared:
            continue
        rows = ",\n".join(f'    {usage} = "{skill}"' for usage, skill in sorted(prepared.items()))
        block_txt = "  prepared = {\n" + rows + "\n  }\n"
        rel = str(f).replace("\\", "/").replace("C:/files/git/mud/", "")
        hits = 0
        for u, t in list(ucls.items()):
            changed = False
            for cm in list(re.finditer(r'characters "([\w]+)" \{', t))[::-1]:
                nxt_m = re.search(r'\n    characters "', t[cm.end():])
                nxt = cm.end() + nxt_m.start() if nxt_m else len(t)
                blk = t[cm.end():nxt]
                if f'name = "{name}"' in blk[:500] and not re.search(r'^\s*prepared = ', blk, re.M):
                    close = block_close(blk)
                    if close == -1:
                        continue
                    line_start = blk.rfind("\n", 0, close)
                    new_blk = blk[:line_start] + "\n" + block_txt + blk[line_start:]
                    t = t[:cm.end()] + new_blk + t[nxt:]
                    changed = True
                    hits += 1
            if changed:
                ucls[u] = t
                if apply:
                    u.write_text(t, encoding='utf-8', newline='\n')
        if hits:
            total_blocks += hits
            total_npcs += 1
            print(f"{rel}: {name} prepared={prepared} -> {hits} block(s)")
        else:
            report.append(("NO_BLOCK_OR_ALREADY", rel, name))

    print(f"\nTOTAL: {total_npcs} NPCs / {total_blocks} blocks" + ("" if apply else "  (DRY RUN)"))
    if report:
        print(f"-- 无块/已有 {len(report)} 项（前 15）--")
        for row in report[:15]:
            print(" | ".join(str(x) for x in row))


if __name__ == "__main__":
    process("--apply" in sys.argv)
