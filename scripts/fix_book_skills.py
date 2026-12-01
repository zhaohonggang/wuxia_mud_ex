#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
为 data/world/*.ucl 中缺失 `book` 块的书籍 item 补齐 skill 元数据（按 LPC 原版）。

关键约束：
1. loader 只读 `meta.book`（lib/kantele/world/loader.ex: parse_item_meta →
   parse_book(Map.get(meta, :book))），`book = {}` **必须嵌套在 `meta = {}` 内**。
2. UCL 字段名是 `skill`，LPC 里叫 `name`（set("skill", ([ "name": "medical" ...]))）。
3. 匹配策略：先按文件名→item key（连字符/下划线两种写法）匹配，并用中文名做
   一致性校验；失败时退回「中文名唯一匹配」。重名书（药王神篇两本）只走 key 匹配。

用法：
    python scripts/fix_book_skills.py            # dry-run
    python scripts/fix_book_skills.py --apply
    python scripts/fix_book_skills.py --only clone_lib.ucl --apply
"""
import argparse
import os
import re
import sys

LPC_DIRS = [
    r"C:\files\git\mud\clone\book",
    r"C:\files\git\mud\clone\lonely\book",
]
UCL_DIR = os.path.join("data", "world")
FIELD_ORDER = ["skill", "exp_required", "jing_cost", "difficulty", "max_skill", "min_skill"]

COLOR_RE = re.compile(r'\b(?:HIR|HIG|HIY|HIB|HIM|HIC|HIW|HIK|RED|GRN|YEL|BLU|MAG|CYN|WHT|NOR|BLK|HI[RGBYMCWK])\b')


def clean_lpc_name(raw):
    s = COLOR_RE.sub("", raw)
    s = s.replace('"', "").replace("\n", "").strip()
    return s


def norm_name(s):
    """归一化中文名：去空白与书名号，用于匹配（LPC 与 UCL 的书名写法常有出入）。"""
    if not s:
        return ""
    return re.sub(r"[\s「」『』“”\"]", "", s)


def parse_lpc(path):
    txt = open(path, encoding="utf-8", errors="ignore").read()
    mname = re.search(r'set_name\s*\(\s*(.+?)\s*,', txt, re.S)
    name = clean_lpc_name(mname.group(1)) if mname else None
    m = re.search(r'"skill"\s*,\s*\(\[(.*?)\]\s*\)', txt, re.S) or \
        re.search(r'"skill"\s*:\s*\(\[(.*?)\]\s*\)', txt, re.S)
    if not m:
        return name, None
    skill = {}
    for key, val in re.findall(r'"([A-Za-z_]+)"\s*:\s*([A-Za-z0-9_\-"]+)', m.group(1)):
        v = val.strip().strip('"')
        skill[key] = int(v) if re.fullmatch(r"-?\d+", v) else v
    return name, (skill if skill.get("name") else None)


def collect_books():
    out = {}
    for d in LPC_DIRS:
        if not os.path.isdir(d):
            continue
        for fn in sorted(os.listdir(d)):
            if not fn.endswith(".c"):
                continue
            name, skill = parse_lpc(os.path.join(d, fn))
            if skill:
                out[fn[:-2]] = {"name": name, "skill": skill}
    return out


def match_brace(text, open_idx):
    depth = 0
    for j in range(open_idx, len(text)):
        c = text[j]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return j
    return -1


def iter_items(text):
    """yield (key, start, end_inclusive) for each items block."""
    for m in re.finditer(r'^[ \t]*items\s+"([^"]+)"\s*\{', text, re.M):
        ob = text.index("{", m.start())
        cb = match_brace(text, ob)
        if cb < 0:
            continue
        yield m.group(1), m.start(), cb


def item_name(block):
    m = re.search(r'^\s*name\s*=\s*"([^"]*)"', block, re.M)
    return m.group(1) if m else None


def has_nested_book(block):
    m = re.search(r'^([ ]+)meta\s*=\s*\{', block, re.M)
    if not m:
        return False
    ob = block.index("{", m.end() - 1)
    cb = match_brace(block, ob)
    if cb < 0:
        return False
    return re.search(r'^\s*book\s*=\s*\{', block[ob:cb], re.M) is not None


def strip_top_level_book(block):
    """删除不在 meta 内的顶层 book 块。"""
    m = re.search(r'^([ ]+)book\s*=\s*\{', block, re.M)
    if not m:
        return block, False
    ob = block.index("{", m.end() - 1)
    cb = match_brace(block, ob)
    if cb < 0:
        return block, False
    # 确认它不在 meta 内
    mm = re.search(r'^([ ]+)meta\s*=\s*\{', block, re.M)
    if mm:
        mob = block.index("{", mm.end() - 1)
        mcb = match_brace(block, mob)
        if mob < m.start() < mcb:
            return block, False
    start = m.start()
    end = cb + 1
    while end < len(block) and block[end] in "\r\n":
        end += 1
    return block[:start] + block[end:], True


def render_book(skill, pad):
    p = " " * pad
    lines = [p + "book = {"]
    for f in FIELD_ORDER:
        v = skill.get("name" if f == "skill" else f)
        if v is None:
            continue
        if f == "skill":
            lines.append('%s  skill = "%s"' % (p, v))
        else:
            lines.append("%s  %s = %d" % (p, f, v))
    lines.append(p + "}")
    return "\n".join(lines) + "\n"


def patch(block, skill):
    """返回 (new_block, action)。"""
    if has_nested_book(block):
        return block, "ok"
    block, _ = strip_top_level_book(block)

    items_indent = len(block) - len(block.lstrip(" "))
    field_indent = items_indent + 2

    m = re.search(r'^([ ]+)meta\s*=\s*\{', block, re.M)
    if m:
        meta_indent = len(m.group(1))
        ob = block.index("{", m.end() - 1)
        cb = match_brace(block, ob)
        if cb < 0:
            return block, None
        ins = render_book(skill, meta_indent + 2)
        return block[:cb] + ins + block[cb:], "inserted"

    pad = " " * field_indent
    meta = pad + "meta = {\n" + render_book(skill, field_indent + 2) + pad + "}\n"
    cb = match_brace(block, block.index("{"))
    line_start = block.rfind("\n", 0, cb) + 1
    return block[:line_start] + meta + block[line_start:], "meta-created"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--only", default=None, help="只处理指定 ucl 文件")
    args = ap.parse_args()

    books = collect_books()
    print("LPC 书籍（含 skill）：%d" % len(books))

    totals = {"inserted": 0, "meta-created": 0, "ok": 0}
    unmatched = []

    files = [args.only] if args.only else sorted(f for f in os.listdir(UCL_DIR) if f.endswith(".ucl"))

    for fn in files:
        path = os.path.join(UCL_DIR, fn)
        if not os.path.isfile(path):
            continue
        text = open(path, encoding="utf-8").read()
        # 建立 key→block 与 name→keys 索引（每次修改后重建，索引基于最新 text）
        changes = 0
        for key, meta in books.items():
            # 重新扫描（text 可能已变）
            blocks = {}
            for k, s, e in iter_items(text):
                blocks.setdefault(k, (s, e))
            target = None
            for cand in (key.replace("-", "_"), key):
                if cand in blocks:
                    s, e = blocks[cand]
                    nm = item_name(text[s:e])
                    if nm and meta["name"] and norm_name(nm) != norm_name(meta["name"]):
                        continue  # 同名校验失败，跳过该 key
                    target = (s, e)
                    break
            if target is None:
                # 退回中文名唯一匹配
                want = norm_name(meta["name"])
                hits = [(s, e) for k, (s, e) in blocks.items() if norm_name(item_name(text[s:e])) == want]
                if len(hits) == 1:
                    target = hits[0]
            if target is None:
                continue
            s, e = target
            block = text[s:e]
            new_block, action = patch(block, meta["skill"])
            if action == "ok":
                totals["ok"] += 1
                continue
            if action and new_block != block:
                text = text[:s] + new_block + text[e:]
                totals[action] += 1
                changes += 1
        if changes and args.apply:
            open(path, "w", encoding="utf-8", newline="").write(text)
        if changes:
            print("%-22s %s %d" % (fn, "写入" if args.apply else "预计", changes))

    # 未匹配的 LPC 书
    allkeys = set()
    for fn in sorted(f for f in os.listdir(UCL_DIR) if f.endswith(".ucl")):
        text = open(os.path.join(UCL_DIR, fn), encoding="utf-8").read()
        allkeys |= {k for k, _, _ in iter_items(text)}
    for key, meta in books.items():
        if key.replace("-", "_") not in allkeys and key not in allkeys:
            unmatched.append((key, meta["name"]))

    print("\n%s：meta 内插入 %d，新建 meta %d，已正确 %d"
          % ("已写入" if args.apply else "预计",
             totals["inserted"], totals["meta-created"], totals["ok"]))
    print("ex 中找不到对应 item 的 LPC 书：%d" % len(unmatched))
    for k, n in unmatched:
        print("   ", k, "/", n)


if __name__ == "__main__":
    sys.exit(main())
