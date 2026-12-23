#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Backfill room descriptions into UCL files for N4.

Reads descriptions from scripts/tmp/n4_descriptions.json and inserts them
into the corresponding rooms that currently have description = "".

Also handles 2 manual rooms (changan:huiwenge, changan:jiulou2) whose LPC
descriptions were not extracted by the original regex due to multi-line
string concatenation.

Usage:
    python scripts/backfill_room_descriptions.py        # dry-run
    python scripts/backfill_room_descriptions.py --apply  # write changes
"""

import json
import os
import re
import shutil
import sys
import uuid
from datetime import datetime

BASE_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
JSON_PATH = os.path.join(BASE_DIR, "scripts", "tmp", "n4_descriptions.json")
WORLD_DIR = os.path.join(BASE_DIR, "data", "world")
BACKUP_ROOT = os.path.join(BASE_DIR, "tmp")

# Manual descriptions for rooms whose LPC source was not captured by the
# original extraction (multi-line string concatenation pattern).
MANUAL_DESCRIPTIONS = {
    "changan:huiwenge": (
        "这是一家书局。大堂里摆了一排排的书柜，书架上整整齐齐地放着一些卷轴，"
        "堂内还悬挂着几盆花花草草，红绿相间，疏密有致，令人赏心悦目。"
        "进来就可以看到一额横匾:\n"
        "         书山有径勤为路\n"
        "         学海无涯苦做舟\n\n"
    ),
    "changan:jiulou2": (
        "二楼是酒楼的雅座。在这里的客人们都低言慢语，不象楼下的客人那般"
        "狂呼豪饮。二楼卖的酒菜也是望星楼掌厨最拿手的。两旁挂着长联\n"
        "直贯屋角：\n"
        "       君即饮此觞，对酒高歌，人醉楼头，待刘伶同乐；\n"
        "       余亦醺一梦，临风把盏，云横江上，与王粲销愁。\n\n"
    ),
}

# Rooms confirmed to have NO description in LPC source (nothing to backfill).
NO_DESCRIPTION_ROOMS = {
    "beijing:liandan_lin",
    "city:underlt",
}

# Corrected descriptions for rooms whose JSON entries were contaminated with
# item_desc / exits / objects data from the LPC source.
CORRECTED_DESCRIPTIONS = {
    "huashan:jinshedong": (
        "这里是华山悬崖上的一个山洞，洞口有一根青藤摇晃着，洞内被修成\n"
        "一个简陋的石室，石室中空无一物，只是在石壁上刻有一些小字，凑过去\n"
        "一看，是十六个字：“重宝秘术  付与有缘  入我门来  遇祸莫怨”。"
    ),
    "lingxiao:dadian": (
        "这里就是凌霄城的根本之地--凌霄殿。向来，不管凌霄城有\n"
        "何大事，掌门都会在此召集门人，发号施令。大厅北墙上，挂着\n"
        "一个老人的肖像，是当年凌霄城创派祖师的遗像。两边柱子上刻\n"
        "着一幅对联(duilian)。旁边的兵器架上放满了寒光闪闪的长剑。\n"
        "堂额挂着一张匾，上书四个大字。\n\n"
        "                  梅    雪    凌    霄\n"
    ),
}


def escape_ucl_string(text: str) -> str:
    """Escape a string for use as a UCL double-quoted string value."""
    text = text.replace("\\", "\\\\")
    text = text.replace('"', '\\"')
    text = text.replace("\n", "\\n")
    return text


def parse_room_blocks(content: str):
    """
    Parse UCL content and yield (room_key, start_line, end_line, block_text)
    for each `rooms "key" { ... }` block.

    We track brace depth to find the matching closing brace.
    """
    lines = content.split("\n")
    i = 0
    while i < len(lines):
        line = lines[i]
        m = re.match(r'\s*rooms\s+"([^"]+)"\s*\{', line)
        if m:
            room_key = m.group(1)
            start = i
            depth = line.count("{") - line.count("}")
            j = i + 1
            while j < len(lines) and depth > 0:
                depth += lines[j].count("{") - lines[j].count("}")
                j += 1
            end = j - 1  # line with closing brace
            block_lines = lines[start:end + 1]
            block_text = "\n".join(block_lines)
            yield room_key, start, end, block_text, block_lines
            i = end + 1
        else:
            i += 1


def find_description_line(block_lines, block_start_idx):
    """
    Find the index (relative to block_lines) of the `description = ""` line
    within a room block. Returns None if not found.
    """
    for idx, line in enumerate(block_lines):
        if re.match(r'\s*description\s*=\s*""\s*', line):
            return idx
    return None


def backup_file(filepath: str) -> str:
    """Create a timestamped backup of filepath and return the backup path."""
    timestamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    backup_dir = os.path.join(BACKUP_ROOT, f"backup-{timestamp}-{uuid.uuid4().hex[:8]}")
    os.makedirs(backup_dir, exist_ok=True)
    rel = os.path.relpath(filepath, BASE_DIR)
    dest = os.path.join(backup_dir, rel)
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    shutil.copy2(filepath, dest)
    return backup_dir


def process_file(zone: str, replacements: dict, apply: bool):
    """
    Process a single UCL file. `replacements` maps room_key -> new_description.
    Returns list of (room_key, old_desc, new_desc) tuples for changed rooms.
    """
    ucl_path = os.path.join(WORLD_DIR, f"{zone}.ucl")
    if not os.path.exists(ucl_path):
        print(f"  [SKIP] File not found: {ucl_path}")
        return []

    with open(ucl_path, "rb") as f:
        raw = f.read()
    # Normalize CRLF -> LF (and standalone CR -> LF) to satisfy the LF-only
    # encoding check in validate_ucl.py.
    content = raw.decode("utf-8").replace("\r\n", "\n").replace("\r", "\n")

    lines = content.split("\n")
    changes = []
    target_keys = set(replacements.keys())

    for room_key, start, end, block_text, block_lines in parse_room_blocks(content):
        if room_key not in target_keys:
            continue

        desc_idx = find_description_line(block_lines, start)
        if desc_idx is None:
            print(f"  [SKIP] {zone}:{room_key} - no description = '' line found")
            continue

        desc_line = block_lines[desc_idx]
        if 'description = ""' not in desc_line:
            print(f"  [SKIP] {zone}:{room_key} - description not empty")
            continue

        new_desc = replacements[room_key]
        escaped = escape_ucl_string(new_desc)
        indent = desc_line[: desc_line.index("description")]
        new_line = f'{indent}description = "{escaped}"'

        if apply:
            abs_line_idx = start + desc_idx
            lines[abs_line_idx] = new_line

        changes.append((room_key, '""', new_desc))
        print(f"  {'[APPLY]' if apply else '[DRY]'} {zone}:{room_key} <- {new_desc[:60]}...")

    if apply and changes:
        backup_dir = backup_file(ucl_path)
        # Write with explicit LF-only line endings (binary mode avoids Windows
        # CRLF translation in text mode).
        with open(ucl_path, "wb") as f:
            f.write("\n".join(lines).encode("utf-8"))
        print(f"  [BACKUP] {ucl_path} -> {backup_dir}")

    return changes


def main():
    apply = "--apply" in sys.argv

    if not os.path.exists(JSON_PATH):
        print(f"ERROR: JSON file not found: {JSON_PATH}")
        sys.exit(1)

    with open(JSON_PATH, "r", encoding="utf-8") as f:
        json_descs = json.load(f)

    # Merge JSON descriptions with manual and corrected ones, skipping
    # contaminated entries that have corrections.
    all_descs = {}
    for key, desc in json_descs.items():
        if key in CORRECTED_DESCRIPTIONS:
            continue  # use corrected version instead
        all_descs[key] = desc
    all_descs.update(CORRECTED_DESCRIPTIONS)
    all_descs.update(MANUAL_DESCRIPTIONS)

    # Remove no-description rooms from consideration
    for key in NO_DESCRIPTION_ROOMS:
        all_descs.pop(key, None)

    # Group by zone
    by_zone = {}
    for key, desc in all_descs.items():
        zone, room_key = key.split(":", 1)
        by_zone.setdefault(zone, {})[room_key] = desc

    total = 0
    for zone in sorted(by_zone):
        print(f"\n=== Zone: {zone} ===")
        changes = process_file(zone, by_zone[zone], apply)
        total += len(changes)

    print(f"\n=== Summary: {total} room(s) {'would be' if not apply else ''} updated ===")

    if not apply:
        print("\nRun with --apply to write changes.")


if __name__ == "__main__":
    main()
