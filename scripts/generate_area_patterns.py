#!/usr/bin/env python3
"""Convert LPC area pattern files into EX pattern data.

Source of truth: mudcore/world/area_pattern/*.c in the sibling LPC checkout.
Output: data/area_patterns.json, consumed at compile time by
Kantele.World.AreaPattern.

This is a one-way source-data converter: it preserves the LPC grid values and
ANSI escapes, replacing only LPC runtime randomness with explicit tokens that
the Elixir side resolves when a pattern is applied.
"""

from __future__ import annotations

import json
import pathlib
import re
import sys

LPC_PATTERN_DIR = pathlib.Path(
    r"C:\files\git\mud\mudcore\world\area_pattern"
)
OUTPUT = pathlib.Path(__file__).resolve().parent.parent / "data" / "area_patterns.json"

SAMPLE_TOKEN = "{{SAMPLE}}"
COLOR_TOKEN = "{{COLOR}}"

SGR_CODES = {
    "BLK": "30", "RED": "31", "GRN": "32", "YEL": "33",
    "BLU": "34", "MAG": "35", "CYN": "36", "WHT": "37",
    "FNOR": "39",
    "HIK": "1;30", "HIR": "1;31", "HIG": "1;32", "HIY": "1;33",
    "HIB": "1;34", "HIM": "1;35", "HIC": "1;36", "HIW": "1;37",
    "BBLK": "40", "BRED": "41", "BGRN": "42", "BYEL": "43",
    "BBLU": "44", "BMAG": "45", "BCYN": "46", "BWHT": "47",
    "BNOR": "49",
    "HBBLK": "1;40", "HBRED": "1;41", "HBGRN": "1;42", "HBYEL": "1;43",
    "HBBLU": "1;44", "HBMAG": "1;45", "HBCYN": "1;46", "HBWHT": "1;47",
    "NOR": "0", "BOLD": "1", "ITALIC": "3", "U": "4", "BLINK": "5",
    "REV": "7", "HIREV": "1;7", "HIDDEN": "8", "STRIKE": "9",
    "BOFF": "21", "IOFF": "23", "UOFF": "24", "ROFF": "27",
}

ANSI = {name: f"\x1b[{code}m" for name, code in SGR_CODES.items()}

TOKEN_RE = re.compile(
    r'"(?:\\.|[^"\\])*"|[A-Za-z_]\w*\s*\(\s*\)|[A-Za-z_]\w*|\+'
)

ESCAPES = {
    "n": "\n", "r": "\r", "t": "\t", "e": "\x1b", "a": "\x07",
    "\\": "\\", '"': '"',
}


def strip_comments(source: str) -> str:
    """Remove // comments while leaving string contents untouched."""
    out = []
    in_string = False
    escaped = False
    i = 0
    while i < len(source):
        ch = source[i]
        if in_string:
            out.append(ch)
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
            out.append(ch)
            i += 1
            continue
        if source.startswith("//", i):
            while i < len(source) and source[i] != "\n":
                i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def decode_lpc_string(raw: str) -> str:
    body = raw[1:-1]
    out = []
    i = 0
    while i < len(body):
        ch = body[i]
        if ch == "\\" and i + 1 < len(body):
            nxt = body[i + 1]
            out.append(ESCAPES.get(nxt, nxt))
            i += 2
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def eval_lpc_expr(expr: str) -> str | int:
    """Evaluate the small string-expression subset used by area patterns."""
    compact = expr.strip()
    if re.fullmatch(r"-?\d+", compact):
        return int(compact)

    pieces = []
    for token in TOKEN_RE.findall(compact):
        if token == "+":
            continue
        if token.startswith('"'):
            pieces.append(decode_lpc_string(token))
            continue
        word = re.sub(r"\s*\(\s*\)$", "", token)
        if word in ANSI:
            pieces.append(ANSI[word])
        elif word == "color":
            pieces.append(COLOR_TOKEN)
        elif word == "getSample":
            pieces.append(SAMPLE_TOKEN)
        elif word == "getRandomColor":
            pieces.append(COLOR_TOKEN)
        else:
            raise ValueError(f"unsupported expression token {token!r} in {expr!r}")
    if not pieces:
        raise ValueError(f"empty expression: {expr!r}")
    return "".join(pieces)


def split_top_level(text: str, separator: str = ",") -> list[str]:
    parts = []
    current = []
    depth = 0
    in_string = False
    escaped = False
    i = 0
    while i < len(text):
        ch = text[i]
        if in_string:
            current.append(ch)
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
            current.append(ch)
        elif ch in "([{":
            depth += 1
            current.append(ch)
        elif ch in ")]}":
            depth -= 1
            current.append(ch)
        elif ch == separator and depth == 0:
            parts.append("".join(current))
            current = []
        else:
            current.append(ch)
        i += 1
    if "".join(current).strip():
        parts.append("".join(current))
    return parts


def balanced_block(source: str, start: int, opener: str, closer: str) -> str:
    """Return the inside of opener...closer beginning at source[start]."""
    assert source[start] == opener
    depth = 0
    in_string = False
    escaped = False
    i = start
    while i < len(source):
        ch = source[i]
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
        elif ch == opener:
            depth += 1
        elif ch == closer:
            depth -= 1
            if depth == 0:
                return source[start + 1 : i]
        i += 1
    raise ValueError(f"unbalanced {opener!r} at offset {start}")


def find_mapping_bodies(source: str, name: str) -> list[str]:
    pattern = re.compile(r"\bmapping\s+" + re.escape(name) + r"\s*=\s*\(\[")
    bodies = []
    for match in pattern.finditer(source):
        open_bracket = source.index("[", match.start())
        bodies.append(balanced_block(source, open_bracket, "[", "]"))
    return bodies


def parse_mapping(body: str) -> list[list[str | int]]:
    rows = []
    for match in re.finditer(r"(\d+)\s*:\s*\(\{(.*?)\}\)", body, re.S):
        key = int(match.group(1))
        values = [eval_lpc_expr(part) for part in split_top_level(match.group(2))]
        while len(rows) <= key:
            rows.append([])
        rows[key] = values
    return rows


def parse_string_array(source: str, function_name: str) -> list[str]:
    func = re.search(
        r"\b" + re.escape(function_name) + r"\s*\([^)]*\)\s*\{", source
    )
    if not func:
        return []
    body = balanced_block(source, source.index("{", func.start()), "{", "}")
    match = re.search(r"string\s*\*\s*\w+\s*=\s*\(\{(.*?)\}\s*\);", body, re.S)
    if not match:
        return []
    return [str(eval_lpc_expr(part)) for part in split_top_level(match.group(1))]


def function_body(source: str, function_name: str) -> str:
    func = re.search(
        r"\b" + re.escape(function_name) + r"\s*\([^)]*\)\s*\{", source
    )
    if not func:
        return ""
    return balanced_block(source, source.index("{", func.start()), "{", "}")


def parse_style_keys(source: str) -> list[tuple[str, str]]:
    body = function_body(source, "getMapStyle")
    result: list[tuple[str, str]] = []
    for key, value in re.findall(r'"([A-Za-z_]+)"\s*:\s*(\w+)\s*\(\s*\)', body):
        # `getIcon()` returns the local mapping named `icon`; likewise for block.
        result.append((key, re.sub(r"^get", "", value, count=1).lower()))
    for key, value in re.findall(r'style\["([A-Za-z_]+)"\]\s*=\s*(\w+)', body):
        result.append((key, value))
    return result


def generator_for(stem: str) -> str:
    if stem.startswith("mist900_s_01"):
        return "mist_hot"
    if stem.startswith("mist900_s_02"):
        return "mist_sand"
    if stem.startswith("sea2304_s_01"):
        return "sea_fixed"
    if stem.startswith("sea2304_s_02"):
        return "sea_reef"
    if stem.startswith("sea2500_r_01"):
        return "sea_fishing"
    return "data"


def convert_file(path: pathlib.Path) -> dict:
    source = strip_comments(path.read_text(encoding="utf-8"))
    name_match = re.search(
        r"\bgetName\s*\(\s*\)\s*\{\s*return\s+(\"(?:\\.|[^\"\\])*\")\s*;\s*\}",
        source,
    )
    if not name_match:
        raise ValueError(f"{path.name}: getName() not found")

    style_keys = parse_style_keys(source)
    if not style_keys:
        raise ValueError(f"{path.name}: getMapStyle() produced no keys")

    mappings: dict[str, list[str]] = {}
    for key, source_name in style_keys:
        bodies = find_mapping_bodies(source, source_name)
        if not bodies:
            raise ValueError(f"{path.name}: mapping {source_name} not found")
        mappings[key] = parse_mapping(bodies[0])

    sample_pool = parse_string_array(source, "getSample")
    color_pool = parse_string_array(source, "getRandomColor")
    if not color_pool:
        fixed_color = re.search(r"\bstring\s+color\s*=\s*([^;]+);", source)
        if fixed_color:
            color_pool = [str(eval_lpc_expr(fixed_color.group(1)))]

    pattern = {
        "file": path.stem,
        "name": decode_lpc_string(name_match.group(1)),
        "generator": generator_for(path.stem),
        # LPC `keys(style)` 的迭代顺序决定 patternInfo / setPattern 的输出顺序；
        # JSON object 解码成 Elixir map 会丢序，因此显式保留键列表。
        "style_keys": [key for key, _source in style_keys],
        "styles": mappings,
    }
    if sample_pool:
        pattern["sample_pool"] = sample_pool
    if color_pool:
        pattern["color_pool"] = color_pool

    generator = pattern["generator"]
    if generator in ("mist_hot", "mist_sand"):
        no_change_bodies = find_mapping_bodies(source, "noChange")
        if not no_change_bodies:
            raise ValueError(f"{path.name}: noChange mapping not found")
        pattern["fixed_mask"] = parse_mapping(no_change_bodies[0])

    return pattern


def main() -> int:
    if not LPC_PATTERN_DIR.is_dir():
        print(f"LPC pattern directory not found: {LPC_PATTERN_DIR}", file=sys.stderr)
        return 1

    files = sorted(LPC_PATTERN_DIR.glob("*.c"))
    patterns = [convert_file(path) for path in files]
    payload = {
        "source": "mudcore/world/area_pattern/*.c",
        "patterns": patterns,
    }
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {OUTPUT} ({len(patterns)} patterns)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
