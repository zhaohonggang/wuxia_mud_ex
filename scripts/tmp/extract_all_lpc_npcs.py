#!/usr/bin/env python3
"""批量提取所有 LPC 区域的 NPC 属性。
用法: python scripts/tmp/extract_all_lpc_npcs.py
"""
import os
import glob
import json
import sys

sys.path.insert(0, 'scripts/tmp')
from extract_lpc_npc_attrs import extract_npc_attrs

LPC_MUD_DIR = r'C:\files\git\mud\d'
OUT_DIR = r'C:\files\git\wuxia_mud_ex\scripts\tmp'

areas = sorted([
    d for d in os.listdir(LPC_MUD_DIR)
    if os.path.isdir(os.path.join(LPC_MUD_DIR, d))
])

all_results = {}
total_npcs = 0

for area in areas:
    npc_dir = os.path.join(LPC_MUD_DIR, area, 'npc')
    if not os.path.isdir(npc_dir):
        continue

    all_c = glob.glob(os.path.join(npc_dir, '**', '*.c'), recursive=True)
    npcs = []
    for f in sorted(all_c):
        rel = os.path.relpath(f, npc_dir)
        parts = rel.replace('\\', '/').split('/')
        if len(parts) > 1:
            continue  # 跳过 dan/, obj/ 子目录
        result = extract_npc_attrs(f)
        if result:
            npcs.append(result)

    if npcs:
        all_results[area] = npcs
        total_npcs += len(npcs)
        print(f"{area}: {len(npcs)} NPCs")

out_path = os.path.join(OUT_DIR, 'lpc_all_npcs_attrs.json')
with open(out_path, 'w', encoding='utf-8') as f:
    json.dump(all_results, f, ensure_ascii=False, indent=2)

print(f"\n总计: {len(all_results)} 个区域，{total_npcs} 个 NPC")
print(f"输出: {out_path}")
