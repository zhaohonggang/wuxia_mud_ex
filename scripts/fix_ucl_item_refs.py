#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Fix item references in UCL world data files.

Handles:
  - Simple:  items.<key>.id  ->  <zone>.items.<key>.id
  - Array:   [items.a.id,items.b.id] -> [<zone>.items.a.id,<zone>.items.b.id]
    (the simple regex matches items.<key>.id inside brackets too)

Prefix rules:
  - If key defined in current zone      -> <zone>.items.<key>.id
  - If key defined in clone_lib only    -> clone_lib.items.<key>.id
  - If key ambiguous (multiple zones)   -> current zone prefix (if current zone is one of them)
  - If key not found anywhere           -> leave as-is (manual review)
  - If current zone IS clone_lib        -> no prefix (self-referential)
"""

import re
import os
import glob

WORLD_DIR = "data/world"
CLONE_LIB = "clone_lib"

# Pattern: items.<key>.id as a bare value.
# Negative lookbehind (?<![\w.]) ensures we don't match inside an already-prefixed
# reference like `clone_lib.items.<key>.id` (where `.` precedes `items`).
# Dot after "items" won't match `items "key"` definitions.
ITEM_REF_RE = re.compile(r'(?<![\w.])items\.([a-zA-Z0-9_]+)\.id')


def parse_item_keys(ucl_content):
    """Extract item keys defined in `items "key" { ... }` blocks."""
    keys = set()
    for m in re.finditer(r'^\s*items\s+"([a-zA-Z0-9_]+)"\s*\{', ucl_content, re.MULTILINE):
        keys.add(m.group(1))
    return keys


def get_prefix(key, zone_id, key_to_zones, clone_items):
    """Determine the zone prefix for an item reference.

    Returns the prefix string (e.g. "emei", "clone_lib") or None if not found.
    """
    # References within clone_lib.ucl are self-referential; no prefix needed.
    if zone_id == CLONE_LIB:
        return None

    zones = key_to_zones.get(key, set())
    if not zones:
        return None  # not found anywhere -> leave for manual review

    if len(zones) == 1:
        return list(zones)[0]

    # Ambiguous: current zone defines the key -> use current zone (prefer local over clone_lib)
    if zone_id in zones:
        return zone_id

    # Current zone doesn't define it but clone_lib does -> fall back to clone_lib
    if key in clone_items:
        return CLONE_LIB

    # Ambiguous but current zone doesn't define it -> first zone alphabetically
    return sorted(zones)[0]


def main():
    # ---- First pass: collect all item definitions from every UCL file ----
    zone_items = {}  # zone_id -> set of item keys
    ucl_files = sorted(glob.glob(os.path.join(WORLD_DIR, "*.ucl")))

    for fpath in ucl_files:
        zone_id = os.path.splitext(os.path.basename(fpath))[0]
        with open(fpath, "r", encoding="utf-8") as f:
            content = f.read()
        zone_items[zone_id] = parse_item_keys(content)

    # Build reverse map: item_key -> set of zones that define it
    key_to_zones = {}
    for zone_id, keys in zone_items.items():
        for key in keys:
            key_to_zones.setdefault(key, set()).add(zone_id)

    clone_items = zone_items.get(CLONE_LIB, set())

    # ---- Second pass: fix references in every UCL file ----
    total_files_modified = 0
    total_fixes = 0
    total_skipped = 0

    for fpath in ucl_files:
        zone_id = os.path.splitext(os.path.basename(fpath))[0]
        with open(fpath, "r", encoding="utf-8") as f:
            content = f.read()

        original = content

        def replace_simple(match):
            nonlocal total_fixes, total_skipped
            key = match.group(1)
            prefix = get_prefix(key, zone_id, key_to_zones, clone_items)
            if prefix:
                total_fixes += 1
                return f"{prefix}.items.{key}.id"
            total_skipped += 1
            return match.group(0)

        content = ITEM_REF_RE.sub(replace_simple, content)

        if content != original:
            with open(fpath, "w", encoding="utf-8") as f:
                f.write(content)
            total_files_modified += 1

    print(f"Files modified: {total_files_modified}")
    print(f"References fixed: {total_fixes}")
    print(f"Skipped (not found anywhere): {total_skipped}")


if __name__ == "__main__":
    main()
