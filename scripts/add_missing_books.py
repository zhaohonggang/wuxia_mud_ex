#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Task #1412：把 LPC `clone/book/*.c` 与 `clone/lonely/book/*.c` 中 ex 缺失的秘籍
补进 `data/world/clone_lib.ucl`（clone_lib 的既定职责就是收容 /clone 下的物件）。

数据逐字取自 LPC：name / long / set_weight / unit / value / material / set("skill")。
随机标题类（lbook5）用 `book.skills` 候选列表表达（与 wuji1-4 同机制）。

用法：
    python scripts/add_missing_books.py            # dry-run（打印将追加的块）
    python scripts/add_missing_books.py --apply    # 追加到 clone_lib.ucl
"""
import argparse
import importlib.util
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UCL = os.path.join(ROOT, "data", "world", "clone_lib.ucl")

LONELY = r"C:\files\git\mud\clone\lonely\book"
BOOK = r"C:\files\git\mud\clone\book"

# 本次补齐的 20 本（文件名 → 无 .c 后缀）
KEYS = [
    "18muou", "duoluoyezhi", "emeijy-book", "hujia1", "jinshe", "lbook5",
    "lianhuazhi", "qilian", "qixingzhi", "tianlongzhi", "tianzhuzhi", "wudang",
    "xiuluozhi", "youmingzhi", "zhaobook", "zhenjing3", "zhongping",
    "zhujian1", "zhujian2", "zhujian3",
]

# set_name 里带 NOR + 颜色前缀导致解析残留的，人工校正
MANUAL_NAME = {"18muou": "十八木偶", "youmingzhi": "「幽冥指」"}

FIELD_ORDER = ["exp_required", "jing_cost", "difficulty", "max_skill", "min_skill"]

# lbook5：LPC titles[] 四选一，全部授 literate
LBOOK5_TITLES = ["「子张心得」", "「子路心得」", "「子贡心得」", "「子夏心得」"]


def load_helper():
    spec = importlib.util.spec_from_file_location(
        "fbs", os.path.join(ROOT, "scripts", "fix_book_skills.py")
    )
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def find_src(key):
    for d in (LONELY, BOOK):
        p = os.path.join(d, key + ".c")
        if os.path.exists(p):
            return p
    return None


def q(text):
    flat = re.sub(r"\s+", " ", text).strip().replace('"', '\\"')
    return '"%s"' % flat


def build_block(key, helper):
    path = find_src(key)
    if not path:
        raise SystemExit("缺少 LPC 源文件: %s" % key)

    text = open(path, encoding="utf-8", errors="ignore").read()
    item_key = key.replace("-", "_")

    name = MANUAL_NAME.get(key)
    if not name:
        m = re.search(r'set_name\s*\((.*?),\s*\(', text, re.S)
        name = helper.clean_lpc_name(m.group(1)) if m else key
        name = name.lstrip("+ ").strip()

    m = re.search(r'set_name\s*\(.*?,\s*\(\{(.*?)\}\s*\)', text, re.S)
    aliases = re.findall(r'"([^"]*)"', m.group(1)) if m else []

    m = re.search(r'set\("long",\s*(.*?)\)\s*;', text, re.S)
    desc = ""
    if m:
        desc = helper.COLOR_RE.sub("", "".join(re.findall(r'"([^"]*)"', m.group(1))))
        desc = desc.replace("\\n", " ")

    m = re.search(r"set_weight\((\d+)\)", text)
    weight = m.group(1) if m else "500"
    m = re.search(r'set\("unit",\s*"([^"]*)"', text)
    unit = m.group(1) if m else "本"
    m = re.search(r'set\("value",\s*(-?\d+)', text)
    value = m.group(1) if m else "1"
    m = re.search(r'set\("material",\s*"([^"]*)"', text)
    material = m.group(1) if m else "paper"

    _, skill = helper.parse_lpc(path)
    if not skill:
        raise SystemExit("LPC 未解析出 skill: %s" % key)

    src_rel = "clone/lonely/book/" if path.startswith(LONELY) else "clone/book/"
    out = []
    out.append("# Source: C:/files/git/mud/%s%s.c" % (src_rel, key))
    out.append('    items "%s" {' % item_key)
    out.append("      name = %s" % q(name))
    if aliases:
        out.append("      aliases = [%s]" % ", ".join(q(a) for a in aliases))
    out.append("      description = %s" % q(desc))
    out.append("  verbs = [")
    out.append('    "get",')
    out.append('    "drop"')
    out.append("  ]")
    out.append("")
    out.append("      meta = {")
    out.append("        value = %s" % value)
    out.append("        weight = %s" % weight)
    out.append("        unit = %s" % q(unit))
    out.append("        material = %s" % q(material))
    out.append("        book = {")
    if key == "lbook5":
        out.append("          # LPC lbook5.c: titles[random(4)]，四选一，均授 literate")
        out.append("          skills = [")
        rows = ['            { name = %s skill = "literate" }' % q(t) for t in LBOOK5_TITLES]
        out.append(",\n".join(rows))
        out.append("          ]")
    else:
        out.append('          skill = "%s"' % skill["name"])
    for f in FIELD_ORDER:
        if skill.get(f) is not None:
            out.append("          %s = %d" % (f, skill[f]))
    out.append("        }")
    out.append("      }")
    out.append("    }")
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apply", action="store_true")
    args = ap.parse_args()

    helper = load_helper()
    body = open(UCL, encoding="utf-8").read()

    blocks = []
    for key in KEYS:
        item_key = key.replace("-", "_")
        if re.search(r'^\s*items\s+"%s"\s*\{' % re.escape(item_key), body, re.M):
            print("跳过（已存在）:", item_key)
            continue
        blocks.append(build_block(key, helper))

    banner = (
        "# ---------------------------------------------------------------------------\n"
        "# Task #1412：LPC clone/book 与 clone/lonely/book 中此前 ex 缺失的秘籍\n"
        '# （逐字取自 LPC 原文：name/long/weight/unit/value/material + set("skill")）\n'
        "# ---------------------------------------------------------------------------\n"
    )

    fragment = banner + "\n" + "\n\n".join(blocks) + "\n"

    if not args.apply:
        print(fragment)
        print("\n[dry-run] 将追加 %d 个 items 块" % len(blocks))
        return 0

    with open(UCL, "a", encoding="utf-8", newline="\n") as fh:
        fh.write("\n" + fragment)
    print("已追加 %d 个 items 块到 %s" % (len(blocks), UCL))
    return 0


if __name__ == "__main__":
    sys.exit(main())
