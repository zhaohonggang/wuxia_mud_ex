"""Task #1634 (B2): backfill LPC 'permit then refuse' masters.

These NPCs call permit_recruit() and then unconditionally return without
recruiting. `deny_all=true` would skip the permit questions, so we configure a
dedicated gate_order instead.

Idempotent; edits only data/world/clone_lib.ucl.
"""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "data/world/clone_lib.ucl"

DUAN = "lpc_duan_no_recruit"
RIYUE = "lpc_riyue_no_recruit"

# gate, family, deny_msg, optional female_deny_msg
CONFIGS: dict[str, tuple[str, str, str, str | None]] = {
    "duan_chu": (
        DUAN,
        "段氏皇族",
        "摇了摇头：世子殿下何需如此，只要有事吩咐在下一声便是。",
        None,
    ),
    "duan_daobf": (
        DUAN,
        "段氏皇族",
        "叹了口气：我早已看破红尘，你又来烦我做甚？",
        "待他日你功力深厚，我倒是可以传你一套鞭法。",
    ),
    "duan_fan": (
        DUAN,
        "段氏皇族",
        "笑了笑：世子殿下何需如此，只要有事吩咐在下一声便是。",
        None,
    ),
    "duan_fu": (
        DUAN,
        "段氏皇族",
        "啊了一声：世子殿下何需如此，只要有事吩咐在下一声便是。",
        None,
    ),
    "duan_gao": (
        DUAN,
        "段氏皇族",
        "哈哈一笑：世子殿下何需如此，有事吩咐在下一声便是。",
        None,
    ),
    "duan_gu": (
        DUAN,
        "段氏皇族",
        "啊了一声：世子殿下何需如此，只要有事吩咐在下一声便是。",
        "若世子不嫌弃，我这里倒是有一套斧法可以传授予你。",
    ),
    "duan_hua": (
        DUAN,
        "段氏皇族",
        "笑了笑：世子殿下何需如此，只要有事吩咐在下一声便是。",
        "若世子不嫌弃，我这里倒是有一套爪法可以传授予你。",
    ),
    "duan_zhu": (
        DUAN,
        "段氏皇族",
        "笑了笑：世子殿下何需如此，只要有事吩咐在下一声便是。",
        "若世子不嫌弃，我这里倒是有一套笔法可以传授予你。",
    ),
    # LPC yideng.c has no attempt_apprentice at all; F_MASTER has no default
    # recruit path. Generic deny_all is the faithful ex-side refusal.
    "duan_yideng": (
        None,
        "段氏皇族",
        "我不收徒。",
        None,
    ),
    "riyue_fan": (RIYUE, "日月神教", "走开，我不收徒。", None),
    "riyue_feng": (RIYUE, "日月神教", "走开，我不收徒。", None),
    "riyue_yun": (RIYUE, "日月神教", "走开，我不收徒。", None),
    "riyue_zhao": (RIYUE, "日月神教", "走开，我不收徒。", None),
    "riyue_tong": (
        RIYUE,
        "日月神教",
        "老夫年岁已大，不再收徒，你去找其他长老好了。",
        None,
    ),
    "riyue_wang": (
        RIYUE,
        "日月神教",
        "我不收徒，你去找教内的其余长老好了。",
        None,
    ),
}


def matching_brace(text: str, open_pos: int) -> int:
    depth = 0
    in_string = False
    escaped = False
    i = open_pos
    while i < len(text):
        ch = text[i]
        if in_string:
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_string = False
            i += 1
            continue
        if ch == '"':
            in_string = True
        elif ch == "#":
            nl = text.find("\n", i)
            i = len(text) if nl < 0 else nl
            continue
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def block_span(text: str, char_id: str) -> tuple[int, int]:
    match = re.search(
        r'(?m)^[ \t]*characters\s+"' + re.escape(char_id) + r'"\s*\{', text
    )
    if not match:
        raise RuntimeError(f"character block not found: {char_id}")
    open_pos = text.find("{", match.start())
    close_pos = matching_brace(text, open_pos)
    if close_pos < 0:
        raise RuntimeError(f"unbalanced character block: {char_id}")
    return open_pos, close_pos


def apprentice_span(block: str) -> tuple[int, int] | None:
    match = re.search(r"(?m)^[ \t]*apprentice\s*=\s*\{", block)
    if not match:
        return None
    open_pos = block.find("{", match.start())
    close_pos = matching_brace(block, open_pos)
    return (open_pos, close_pos) if close_pos >= 0 else None


def add_inside_apprentice(block: str, gate: str | None, family: str, msg: str, female: str | None) -> str:
    span = apprentice_span(block)
    if span is None:
        return block
    start, end = span
    content = block[start : end + 1]
    additions = []
    if gate and not re.search(r'gate_order\s*=', content):
        additions.append(f'    gate_order = "{gate}"')
    if not re.search(r'deny_msg\s*=', content):
        additions.append(f'    deny_msg = "{msg}"')
    if female and not re.search(r'female_deny_msg\s*=', content):
        additions.append(f'    female_deny_msg = "{female}"')
    if not additions:
        return block
    # Insert after the final newline, immediately before the closing brace,
    # preserving the two-space indentation of the closing brace itself.
    insert_at = content.rfind("\n") + 1
    updated = content[:insert_at] + "\n".join(additions) + "\n" + content[insert_at:]
    return block[:start] + updated + block[end + 1 :]


def add_new_apprentice(block: str, gate: str | None, family: str, msg: str, female: str | None) -> str:
    if apprentice_span(block) is not None:
        return block
    lines = [
        "  apprentice = {",
        f'    family = "{family}"',
    ]
    if gate:
        lines.extend(
            [
                "    permit_recruit = true",
                f'    gate_order = "{gate}"',
            ]
        )
    else:
        lines.append("    deny_all = true")
    lines.append(f'    deny_msg = "{msg}"')
    if female:
        lines.append(f'    female_deny_msg = "{female}"')
    lines.extend(["  }", ""])
    new_block = "\n".join(lines)

    insert_re = re.compile(r"(?m)^  (?:teach|inquiries|skills|inventory|carry)\s*=")
    match = insert_re.search(block)
    if match:
        return block[: match.start()] + new_block + block[match.start() :]
    close = block.rfind("}")
    return block[:close] + new_block + block[close:]


def main() -> None:
    text = TARGET.read_text(encoding="utf-8")
    changed = 0
    # Process from the end so earlier offsets remain valid.
    for char_id, (gate, family, msg, female) in sorted(
        CONFIGS.items(), key=lambda kv: kv[0], reverse=True
    ):
        start, end = block_span(text, char_id)
        block = text[start : end + 1]
        if apprentice_span(block) is None:
            updated = add_new_apprentice(block, gate, family, msg, female)
        else:
            updated = add_inside_apprentice(block, gate, family, msg, female)
        if updated != block:
            text = text[:start] + updated + text[end + 1 :]
            changed += 1
            print(f"updated {char_id}: {gate or 'deny_all'}")
        else:
            print(f"unchanged {char_id}: already configured")
    with TARGET.open("w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    print(f"wrote {TARGET.as_posix()} ({changed} blocks updated)")


if __name__ == "__main__":
    main()
