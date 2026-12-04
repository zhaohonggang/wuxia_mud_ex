#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Extract F_MASTER NPC data from LPC source for fidelity gap analysis."""
import os, re, sys, json

CLASS_DIR = r"C:\files\git\mud\kungfu\class"

# Matches create_family("门派", gen, "title")   (gen may be number or expression)
CREATE_FAMILY_RE = re.compile(r'create_family\(\s*"([^"]+)"\s*,\s*([^,)]+)\s*,\s*"([^"]*)"\s*\)')
# Matches set_name("名字") or set_name("名字", "id1", "id2", ...)
SET_NAME_RE = re.compile(r'set_name\(\s*"([^"]+)"(?:\s*,\s*"([^"]*)")?')
# Matches inherit F_MASTER
INHERIT_RE = re.compile(r'inherit\s+F_MASTER')
# Matches class = "..."
CLASS_RE = re.compile(r'class\s*=\s*"([^"]+)"')
# Matches require_class = "..."
REQUIRE_CLASS_RE = re.compile(r'require_class\s*=\s*"([^"]+)"')
# Matches family = "..." set in create or via set_family
FAMILY_SET_RE = re.compile(r'set_family\(\s*"([^"]+)"\s*\)')

def extract_file(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            content = f.read()
    except Exception as e:
        return None
    if not INHERIT_RE.search(content):
        return None
    cf = CREATE_FAMILY_RE.search(content)
    sn = SET_NAME_RE.search(content)
    cl = CLASS_RE.search(content)
    rc = REQUIRE_CLASS_RE.search(content)
    fs = FAMILY_SET_RE.search(content)
    rec = {
        "file": os.path.relpath(path, CLASS_DIR).replace("\\", "/"),
        "family": cf.group(1) if cf else None,
        "gen": cf.group(2).strip() if cf else None,
        "title": cf.group(3) if cf else None,
        "name": sn.group(1) if sn else None,
        "name_id": sn.group(2) if sn else None,
        "class": cl.group(1) if cl else None,
        "require_class": rc.group(1) if rc else None,
        "family_set": fs.group(1) if fs else None,
    }
    return rec

def main():
    results = []
    for root, dirs, files in os.walk(CLASS_DIR):
        for fn in files:
            if fn.endswith(".c"):
                rec = extract_file(os.path.join(root, fn))
                if rec:
                    results.append(rec)
    results.sort(key=lambda r: (r["family"] or "", r["file"]))
    out = {
        "count": len(results),
        "npcs": results,
    }
    print(json.dumps(out, ensure_ascii=False, indent=2))

if __name__ == "__main__":
    main()
