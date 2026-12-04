#!/usr/bin/env python3
# -*- coding: utf-8 -*-
r"""Task #1587 / #1582: extract LPC teaching data for undocumented F_MASTER NPCs.

For each NPC in tools/undocumented_masters.json, parse its LPC source under
C:\files\git\mud\kungfu\class/ and extract:
  - create_family (family/gen/title)
  - set_skill("skill", level) list
  - set("no_teach", ([...])) blocked skills
  - attempt_apprentice(object ob) body (+ permit_recruit position, raw conditions)
  - MASTER_D->teach_pfm(...) absolute-skill grants (perform/name/sk1/lv1/force/neili/gongxian/shen)
  - inquiry / accept_ask topics

Output: tools/master_skills_raw.json  (one entry per NPC)
"""

import json
import re
from pathlib import Path

CLASS_DIR = Path(r"C:\files\git\mud\kungfu\class")
UNDOC_PATH = Path("tools/undocumented_masters.json")
OUT_PATH = Path("tools/master_skills_raw.json")

SET_SKILL_RE = re.compile(r'set_skill\(\s*"([^"]+)"\s*,\s*([0-9]+)\s*\)')
LINE_COMMENT_RE = re.compile(r'//.*$')
CREATE_FAMILY_RE = re.compile(r'create_family\(\s*"([^"]+)"\s*,\s*([0-9]+)\s*,\s*"([^"]*)"\s*\)')
SET_CLASS_RE = re.compile(r'set\(\s*"class"\s*,\s*"([^"]+)"\s*\)')
SET_GENDER_RE = re.compile(r'set\(\s*"gender"\s*,\s*"([^"]+)"\s*\)')
INQUIRY_RE = re.compile(r'"([^"]+)"\s*:\s*\(:\s*ask_(\w+)\s*:\)')
ASK_DEF_RE = re.compile(r'mixed\s+ask_(\w+)\s*\(')
ACCEPT_ASK_RE = re.compile(r'int\s+accept_ask\s*\([^)]*\)\s*\{')
TEACH_PFM_RE = re.compile(r'MASTER_D->teach_pfm\(')
PERMIT_RECRUIT_RE = re.compile(r'permit_recruit\s*\(')


def find_close(s, open_idx, open_ch, close_ch):
    """Return index of matching close_ch for open_ch at open_idx (strings/comments aware)."""
    depth = 0
    i = open_idx
    in_str = False
    str_ch = ''
    line_c = False
    block_c = False
    n = len(s)
    while i < n:
        c = s[i]
        if line_c:
            if c == '\n':
                line_c = False
            i += 1
            continue
        if block_c:
            if c == '*' and i + 1 < n and s[i + 1] == '/':
                block_c = False
                i += 2
                continue
            i += 1
            continue
        if in_str:
            if c == '\\':
                i += 2
                continue
            if c == str_ch:
                in_str = False
            i += 1
            continue
        if c == '"' or c == "'":
            in_str = True
            str_ch = c
            i += 1
            continue
        if c == '/' and i + 1 < n and s[i + 1] == '/':
            line_c = True
            i += 2
            continue
        if c == '/' and i + 1 < n and s[i + 1] == '*':
            block_c = True
            i += 2
            continue
        if c == open_ch:
            depth += 1
        elif c == close_ch:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def extract_mapping_kv(s, start_idx):
    """Parse LPC mapping ([ "k": v, ... ]) starting at '[' idx. Returns dict of str->str."""
    end = find_close(s, start_idx, '[', ']')
    if end < 0:
        return {}
    body = s[start_idx + 1:end]
    kv = {}
    for m in re.finditer(r'"([^"]+)"\s*:\s*("([^"]*)"|([0-9]+)|([a-zA-Z_][a-zA-Z0-9_]*))', body):
        key = m.group(1)
        val = m.group(2)
        kv[key] = val.strip('"') if val.startswith('"') else val
    return kv


def extract_file_data(text):
    data = {
        # Commented-out set_skill lines are not active LPC configuration.
        # Filtering here keeps generated docs aligned with ex/UCL runtime data.
        "set_skill": [
            {"skill": m.group(1), "level": int(m.group(2))}
            for line in text.splitlines()
            for m in SET_SKILL_RE.finditer(LINE_COMMENT_RE.sub("", line))
        ],
        "no_teach": [],
        "create_family": None,
        "class": None,
        "gender": None,
        "attempt_apprentice": None,
        "attempt_body": None,
        "permit_recruit_first": None,
        "permit_recruit_called": False,
        "teach_pfm": [],
        "inquiry_topics": [],
        "ask_functions": [],
        "accept_ask_body": None,
    }

    m = CREATE_FAMILY_RE.search(text)
    if m:
        data["create_family"] = {"family": m.group(1), "gen": m.group(2), "title": m.group(3)}

    m = SET_CLASS_RE.search(text)
    if m:
        data["class"] = m.group(1)
    m = SET_GENDER_RE.search(text)
    if m:
        data["gender"] = m.group(1)

    # no_teach: set("no_teach", ([ ... ]))
    m = re.search(r'set\(\s*"no_teach"\s*,\s*\(\s*\[', text)
    if m:
        data["no_teach"] = list(extract_mapping_kv(text, m.end() - 1).keys())

    # inquiry map: "topic" : (: ask_xxx :)
    data["inquiry_topics"] = [(t, f) for t, f in INQUIRY_RE.findall(text)]
    data["ask_functions"] = ASK_DEF_RE.findall(text)

    # attempt_apprentice
    m = re.search(r'void\s+attempt_apprentice\s*\(\s*object\s+ob\s*\)\s*\{', text)
    if m:
        brace_open = text.find('{', m.end() - 1)
        close = find_close(text, brace_open, '{', '}')
        if close >= 0:
            body = text[m.start():close + 1]
            data["attempt_apprentice"] = body
            data["attempt_body"] = text[brace_open + 1:close]
            data["permit_recruit_called"] = bool(PERMIT_RECRUIT_RE.search(body))
            first = PERMIT_RECRUIT_RE.search(body)
            data["permit_recruit_first"] = first is not None and first.start() < 200

    # accept_ask body + teach_pfm calls
    m = ACCEPT_ASK_RE.search(text)
    if m:
        brace_open = text.find('{', m.end() - 1)
        close = find_close(text, brace_open, '{', '}')
        if close >= 0:
            data["accept_ask_body"] = text[m.start():close + 1]

    for m in TEACH_PFM_RE.finditer(text):
        open_paren = m.end() - 1
        close = find_close(text, open_paren, '(', ')')
        if close < 0:
            continue
        call = text[m.start():close + 1]
        args = call[call.find('(') + 1:close].split(',', 2)
        if len(args) < 3:
            continue
        map_start = text.find('[', open_paren + 1)
        if map_start < 0 or map_start > close:
            continue
        kv = extract_mapping_kv(text, map_start)
        # re-locate mapping start relative to call string
        data["teach_pfm"].append(kv)

    return data


def main():
    undoc = json.load(open(UNDOC_PATH, encoding="utf-8"))
    results = []
    for r in undoc:
        fpath = CLASS_DIR / r["file"]
        text = fpath.read_text(encoding="utf-8", errors="replace")
        data = extract_file_data(text)
        entry = {
            "file": r["file"],
            "name": r["name"],
            "family": r["family"],
            "gen": r["gen"],
            "class_ucl": r["class"],
            "require_class_ucl": r["require_class"],
        }
        entry.update(data)
        results.append(entry)
        print(f"OK  {r['file']:42s} skills={len(data['set_skill'])} "
              f"no_teach={len(data['no_teach'])} attempt={'Y' if data['attempt_apprentice'] else 'N'}"
              f" pfm={len(data['teach_pfm'])} family_lpc={data['create_family']}")

    OUT_PATH.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"\nWrote {len(results)} entries -> {OUT_PATH}")


if __name__ == "__main__":
    main()
