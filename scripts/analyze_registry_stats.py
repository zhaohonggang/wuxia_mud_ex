#!/usr/bin/env python3
"""
Analyze lib/kantele/world/room_action_handlers.ex @registry block.

Parses the Elixir @registry map (and @pig_actions/@qiyuan_actions sub-attributes)
to determine which handler modules are shared across multiple rooms vs unique
to a single room.

Output:
  Total registered rooms
  Total unique handler modules
  Shared modules (used by 2+ rooms) with room list
  Unique modules (used by 1 room) with room
"""

import sys
from collections import defaultdict

FILEPATH = r"C:\files\git\wuxia_mud_ex\lib\kantele\world\room_action_handlers.ex"


def extract_block(content, attr_name):
    """
    Extract the full %{...} block following "@attr_name %{" in the source.
    Handles nested %{...} maps and {..} tuples, strings, and # comments.
    Returns the complete block string including %{ ... }.
    """
    marker = "@" + attr_name + " %{"  # e.g. "@registry %{"
    # Use rfind to skip any occurrence inside @moduledoc documentation
    # (e.g. the "## 注册示例" example shows @registry %{ with baituo:neishi)
    idx = content.rfind(marker)
    if idx == -1:
        raise ValueError("Could not find @%s %{{" % attr_name)

    # Position of the "%" character (marker ends with " %{" -> % is 2 chars before end)
    start = idx + len(marker) - 2
    depth = 0
    in_string = False
    string_char = None
    escape_next = False
    i = start
    n = len(content)

    while i < n:
        ch = content[i]

        if escape_next:
            escape_next = False
            i += 1
            continue

        if in_string:
            if ch == "\\":
                escape_next = True
            elif ch == string_char:
                in_string = False
            i += 1
            continue

        # # comment: skip to end of line
        if ch == "#":
            while i < n and content[i] != "\n":
                i += 1
            continue

        if ch == '"' or ch == "'":
            in_string = True
            string_char = ch
            i += 1
            continue

        # %{ opens a map
        if ch == "%" and i + 1 < n and content[i + 1] == "{":
            depth += 1
            i += 2
            continue

        # { opens a tuple (or anything brace-delimited)
        if ch == "{":
            depth += 1
            i += 1
            continue

        if ch == "}":
            depth -= 1
            if depth == 0:
                return content[start:i + 1]
            i += 1
            continue

        i += 1

    raise ValueError("Could not find matching closing brace for @%s" % attr_name)


def strip_attr_prefix(block_text):
    """
    Given "%{ ... }" (possibly preceded by "@attr_name "), strip everything
    up to and including the first "%{" so we can eval the map in Elixir.
    """
    pct = block_text.find("%{")
    if pct == -1:
        raise ValueError("No %{ found in block")
    return block_text[pct:]


def parse_map_entries(map_text):
    """
    Parse the contents of an Elixir map %{ ... } into a list of (key, value_raw)
    tuples where:
      - key is either a Python str (from "...") or None (for @atom refs)
      - value_raw is the raw text of the value (could be "%{...}", "{...}", etc.)
    Handles nesting, strings, comments.
    """
    # Remove the outer %{ and matching %}
    inner = map_text[2:-1]  # strip "%{" and "}"
    entries = []
    i = 0
    n = len(inner)

    def skip_ws_and_comments(pos):
        while pos < n:
            ch = inner[pos]
            if ch == " " or ch == "\t" or ch == "\n" or ch == "\r":
                pos += 1
                continue
            if ch == "#":
                while pos < n and inner[pos] != "\n":
                    pos += 1
                continue
            break
        return pos

    def parse_string(pos):
        # inner[pos] is the opening quote
        q = inner[pos]
        pos += 1
        buf = []
        while pos < n:
            ch = inner[pos]
            if ch == "\\":
                buf.append(inner[pos + 1])
                pos += 2
                continue
            if ch == q:
                pos += 1
                break
            buf.append(ch)
            pos += 1
        return "".join(buf), pos

    def parse_brace_block(pos):
        # pos points at "%" of "%{" or "{" of "{...}"
        depth = 0
        start = pos
        in_string = False
        string_char = None
        escape_next = False
        while pos < n:
            ch = inner[pos]
            if escape_next:
                escape_next = False
                pos += 1
                continue
            if in_string:
                if ch == "\\":
                    escape_next = True
                elif ch == string_char:
                    in_string = False
                pos += 1
                continue
            if ch == "#":
                while pos < n and inner[pos] != "\n":
                    pos += 1
                continue
            if ch == '"' or ch == "'":
                in_string = True
                string_char = ch
                pos += 1
                continue
            if ch == "%" and pos + 1 < n and inner[pos + 1] == "{":
                depth += 1
                pos += 2
                continue
            if ch == "{":
                depth += 1
                pos += 1
                continue
            if ch == "}":
                depth -= 1
                if depth == 0:
                    return inner[start:pos + 1], pos + 1
                pos += 1
                continue
            pos += 1
        raise ValueError("Unterminated brace block")

    def parse_tuple(pos):
        # pos points at "{" of "{...}"  (not preceded by %)
        depth = 0
        start = pos
        in_string = False
        string_char = None
        escape_next = False
        while pos < n:
            ch = inner[pos]
            if escape_next:
                escape_next = False
                pos += 1
                continue
            if in_string:
                if ch == "\\":
                    escape_next = True
                elif ch == string_char:
                    in_string = False
                pos += 1
                continue
            if ch == "#":
                while pos < n and inner[pos] != "\n":
                    pos += 1
                continue
            if ch == '"' or ch == "'":
                in_string = True
                string_char = ch
                pos += 1
                continue
            if ch == "%" and pos + 1 < n and inner[pos + 1] == "{":
                depth += 1
                pos += 2
                continue
            if ch == "{":
                depth += 1
                pos += 1
                continue
            if ch == "}":
                depth -= 1
                if depth == 0:
                    return inner[start:pos + 1], pos + 1
                pos += 1
                continue
            pos += 1
        raise ValueError("Unterminated tuple block")

    while i < n:
        i = skip_ws_and_comments(i)
        if i >= n:
            break
        if inner[i] == ",":
            i += 1
            continue

        # Parse key
        ch = inner[i]
        if ch == '"' or ch == "'":
            key, i = parse_string(i)
        elif ch == "@":
            # Atom reference like @pig_actions
            j = i + 1
            while j < n and (inner[j].isalnum() or inner[j] == "_"):
                j += 1
            key = None  # marker for atom ref
            key_ref = inner[i + 1:j]
            i = j
        else:
            raise ValueError("Unexpected key char at %d: %r" % (i, ch))

        # Skip whitespace/comments, expect "=>"
        i = skip_ws_and_comments(i)
        if inner[i:i + 2] != "=>":
            raise ValueError("Expected '=>' at %d, got %r" % (i, inner[i:i + 5]))
        i += 2
        i = skip_ws_and_comments(i)

        # Parse value
        ch = inner[i]
        if ch == "%" and i + 1 < n and inner[i + 1] == "{":
            value, i = parse_brace_block(i)
        elif ch == "{":
            value, i = parse_tuple(i)
        elif ch == "@":
            j = i + 1
            while j < n and (inner[j].isalnum() or inner[j] == "_"):
                j += 1
            value = "@" + inner[i + 1:j]
            i = j
        else:
            raise ValueError("Unexpected value char at %d: %r" % (i, inner[i:i + 5]))

        entries.append((key, key_ref if key is None else None, value))

    return entries


def extract_module_name(value_text):
    """
    From a value like "{Kantele.World.RoomActions.Quanzhou.Enter, :run}"
    extract the module name string "Kantele.World.RoomActions.Quanzhou.Enter".
    """
    # value_text starts with "{"
    # Find the first comma
    # Module name may contain dots but no commas
    inner = value_text[1:]  # strip "{"
    comma = inner.find(",")
    if comma == -1:
        raise ValueError("No comma in tuple: %r" % value_text)
    mod = inner[:comma].strip()
    # mod might have leading/trailing spaces
    return mod


def main():
    with open(FILEPATH, "r", encoding="utf-8") as f:
        content = f.read()

    # 1. Parse @pig_actions
    pig_block = extract_block(content, "pig_actions")
    pig_map = strip_attr_prefix(pig_block)
    pig_entries = parse_map_entries(pig_map)
    pig_actions = {}
    for key, key_ref, value in pig_entries:
        mod = extract_module_name(value)
        pig_actions[key] = mod

    # 2. Parse @qiyuan_actions
    qiyuan_block = extract_block(content, "qiyuan_actions")
    qiyuan_map = strip_attr_prefix(qiyuan_block)
    qiyuan_entries = parse_map_entries(qiyuan_map)
    qiyuan_actions = {}
    for key, key_ref, value in qiyuan_entries:
        mod = extract_module_name(value)
        qiyuan_actions[key] = mod

    # 3. Parse @registry
    registry_block = extract_block(content, "registry")
    registry_map = strip_attr_prefix(registry_block)
    registry_entries = parse_map_entries(registry_map)

    # Build module -> set of rooms mapping
    module_rooms = defaultdict(set)
    total_rooms = 0

    for key, key_ref, value in registry_entries:
        room_id = key
        total_rooms += 1

        if value.startswith("@"):
            # Value is a reference to @pig_actions or @qiyuan_actions
            ref_name = value[1:]
            if ref_name == "pig_actions":
                handler_mods = pig_actions
            elif ref_name == "qiyuan_actions":
                handler_mods = qiyuan_actions
            else:
                raise ValueError("Unknown attr ref: %s" % value)
            for handler, mod in handler_mods.items():
                module_rooms[mod].add(room_id)
        elif key_ref is not None:
            # Key was an @atom reference (shouldn't happen for rooms, but handle)
            if key_ref == "pig_actions":
                handler_mods = pig_actions
            elif key_ref == "qiyuan_actions":
                handler_mods = qiyuan_actions
            else:
                raise ValueError("Unknown attr ref: %s" % key_ref)
            for handler, mod in handler_mods.items():
                module_rooms[mod].add(room_id)
        else:
            # Inline map: value is "%{ ... }"
            inner_entries = parse_map_entries(value)
            for h_key, h_key_ref, h_value in inner_entries:
                mod = extract_module_name(h_value)
                module_rooms[mod].add(room_id)

    total_modules = len(module_rooms)
    shared = {mod: sorted(rooms) for mod, rooms in module_rooms.items() if len(rooms) > 1}
    unique = {mod: sorted(rooms)[0] for mod, rooms in module_rooms.items() if len(rooms) == 1}

    print("=== Room Action Handler Registry Statistics ===")
    print()
    print("Total registered rooms: %d" % total_rooms)
    print("Total unique handler modules: %d" % total_modules)
    print("Shared modules (2+ rooms): %d" % len(shared))
    print("Unique modules (1 room): %d" % len(unique))
    print()

    if shared:
        print("--- Shared Modules (used by multiple rooms) ---")
        for mod in sorted(shared.keys()):
            rooms = shared[mod]
            print("  %-70s (%d rooms): %s" % (mod, len(rooms), ", ".join(rooms)))
        print()

    if unique:
        print("--- Unique Modules (used by single room) ---")
        for mod in sorted(unique.keys()):
            room = unique[mod]
            print("  %-70s -> %s" % (mod, room))


if __name__ == "__main__":
    main()
