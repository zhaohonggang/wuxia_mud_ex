#!/usr/bin/env python3
# -*- coding: utf-8 -*-
import re
from pathlib import Path

txt_path = Path("data/world_backup_2/death.comments.txt")
text = txt_path.read_text(encoding="utf-8", errors="replace")

GEN_RE = re.compile(r"# Generated from C:/files/git/mud/d/[^/]+/(?P<file>[^ ]+)\.c by LPCConverter")
UH_FUNC_RE = re.compile(rb"#\s*UNHANDLED FUNCTION:\s*(\S+)")

blocks = []
current = None
lines = text.splitlines()

for line in lines:
    m = GEN_RE.search(line)
    if m:
        if current:
            blocks.append(current)
        full = m.group("file") + ".c"
        current = {
            "source_file": full,
            "source_basename": Path(full).name,
            "unhandled_functions": [],
        }
        continue
    if current is None:
        continue
    line_bytes = line.encode("utf-8", errors="replace")
    m2 = UH_FUNC_RE.search(line_bytes)
    if m2:
        func_name = m2.group(1).decode("utf-8", errors="replace")
        current["unhandled_functions"].append(func_name)

if current:
    blocks.append(current)

print(f"Total blocks: {len(blocks)}")
total_funcs = sum(len(b["unhandled_functions"]) for b in blocks)
print(f"Total UNHANDLED_FUNC: {total_funcs}")
print()

# Show blocks with functions
for b in blocks:
    if b["unhandled_functions"]:
        funcs_str = ", ".join(b["unhandled_functions"])
        print(f"{b['source_file']}: {funcs_str}")

print()
print("=== Blocks without functions ===")
no_func = [b for b in blocks if not b["unhandled_functions"]]
print(f"Count: {len(no_func)}")
for b in no_func:
    print(f"  {b['source_file']}")
