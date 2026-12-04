"""Task #1634 (Stage B/B2): audit guide behavior claims against UCL.

The guide documents 195 sect-master entries. Many later batches already fixed
gaps that the prose still describes as open, so this tool checks the *current*
UCL blocks instead of trusting stale wording.

Outputs:
  tools/doc_behavior_audit.json
  docs/新手拜师门派指南-行为覆盖审计.zh-CN.md
"""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs/新手拜师门派指南.zh-CN.md"
UCL_DIR = ROOT / "data/world"
OUT_JSON = ROOT / "tools/doc_behavior_audit.json"
OUT_MD = ROOT / "docs/新手拜师门派指南-行为覆盖审计.zh-CN.md"

SECTION_RE = re.compile(r"^### (2\.\d+)\s+(.+)$", re.MULTILINE)
NEXT_SECTION_RE = re.compile(r"^(?:### 2\.\d+|## )", re.MULTILINE)
FILE_RE = re.compile(r"`(data/world/[^`]+\.ucl)`")
ID_RE = re.compile(r'characters\s+"([^"]+)"')
GATE_RE = re.compile(r'gate_order\s*=\s*"([^"]+)"')
PERFORM_RE = re.compile(r'perform_id\s*=\s*"([^"]+)"|can_perform/([a-z0-9_+-]+/[a-z0-9_+-]+)')
PLACEHOLDER_RE = re.compile(r"unimplemented", re.IGNORECASE)
NEED_DENY_RE = re.compile(r"应标记为不可收徒|应标记不可收徒")
# These gate orders preserve LPC's "permit_recruit then refuse" sequence and
# are equivalent to deny_all=true for the purpose of this audit.
NON_RECRUIT_GATES = {
    "lpc_duan_no_recruit",
    "lpc_riyue_no_recruit",
    "lpc_honghua_yu",
}


def matching_brace(text: str, open_pos: int, opener: str = "{", closer: str = "}") -> int:
    depth = 0
    i = open_pos
    in_string = False
    escaped = False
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
        elif ch == opener:
            depth += 1
        elif ch == closer:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def extract_character_block(text: str, char_id: str) -> list[str]:
    pattern = re.compile(
        r'^[ \t]*characters\s+"' + re.escape(char_id) + r'"\s*\{', re.MULTILINE
    )
    blocks = []
    for match in pattern.finditer(text):
        open_pos = text.find("{", match.start())
        close_pos = matching_brace(text, open_pos)
        if close_pos >= 0:
            blocks.append(text[open_pos : close_pos + 1])
    return blocks


def extract_named_blocks(text: str, key: str) -> list[str]:
    pattern = re.compile(r"^[ \t]*" + re.escape(key) + r"\s*(?:=\s*)?\{", re.MULTILINE)
    blocks = []
    for match in pattern.finditer(text):
        open_pos = text.find("{", match.start())
        close_pos = matching_brace(text, open_pos)
        if close_pos >= 0:
            blocks.append(text[open_pos : close_pos + 1])
    return blocks


def parse_sections() -> list[dict]:
    text = DOC.read_text(encoding="utf-8")
    matches = list(SECTION_RE.finditer(text))
    sections = []
    for idx, match in enumerate(matches):
        end = matches[idx + 1].start() if idx + 1 < len(matches) else len(text)
        # Stop at section 3 if this is the final 2.x entry.
        sec3 = NEXT_SECTION_RE.search(text, match.end(), end)
        body = text[match.end() : end]
        data_line = ""
        for line in body.splitlines():
            if line.startswith("**数据文件**"):
                data_line = line
                break
        raw_files = FILE_RE.findall(data_line)
        # Zone files are the actual room_characters loading source. clone_lib is
        # a template library; a stale placeholder there must not mask a real
        # zone-file inquiry (guxu 道德经 is a known example).
        zone_files = [f for f in raw_files if not f.endswith("clone_lib.ucl")]
        files = [f for f in (zone_files or raw_files) if (ROOT / f).exists()]
        char_ids = ID_RE.findall(data_line)
        title = match.group(2).strip()
        # Sections such as 2.53 enumerate six masters but name only the first
        # and last UCL ids; field-level checks would attribute another master's
        # perform to the first id. Treat these as advisory-only.
        multi_master = (
            "…" in data_line
            or len(char_ids) > 1
            or "、" in title
            or bool(re.search(r"\d+位", title))
        )
        sections.append(
            {
                "section": match.group(1),
                "title": title,
                "multi_master": multi_master,
                "line": text[: match.start()].count("\n") + 1,
                "data_files": files,
                "char_ids": char_ids,
                "needs_deny": bool(NEED_DENY_RE.search(body)),
                "unimplemented_claims": sorted(
                    set(
                        re.findall(
                            r"`([^`]+)`[^。\n]{0,40}(?:未实现|尚未落地|unimplemented)",
                            body,
                            re.IGNORECASE,
                        )
                    )
                ),
                "guide_gate_orders": sorted(set(GATE_RE.findall(body))),
                "guide_perform_ids": sorted(
                    {
                        a or b
                        for a, b in PERFORM_RE.findall(body)
                        if a or b
                    }
                ),
            }
        )
    return sections


def audit() -> dict:
    sections = parse_sections()
    ucl_cache: dict[str, str] = {}
    for path in UCL_DIR.glob("*.ucl"):
        ucl_cache[str(path.relative_to(ROOT)).replace("\\", "/")] = path.read_text(
            encoding="utf-8", errors="replace"
        )

    rows = []
    for sec in sections:
        blocks = []
        for file in sec["data_files"]:
            content = ucl_cache.get(file)
            if content is None:
                continue
            for char_id in sec["char_ids"]:
                blocks.extend(extract_character_block(content, char_id))
        # A zone file may only contain room_characters dot references; fall back
        # to clone_lib when the zone file has no character definition at all.
        if not blocks and sec["char_ids"]:
            for file in sec["data_files"] + ["data/world/clone_lib.ucl"]:
                content = ucl_cache.get(file)
                if content is None:
                    continue
                for char_id in sec["char_ids"]:
                    blocks.extend(extract_character_block(content, char_id))
        joined = "\n".join(blocks)
        apprentice = "\n".join(extract_named_blocks(joined, "apprentice"))
        inquiries = "\n".join(extract_named_blocks(joined, "inquiries"))
        placeholders = sorted(
            set(
                re.findall(
                    r'\{\s*key\s*=\s*"([^"]+)"\s*value\s*=\s*"[^"]*unimplemented[^"]*"\s*\}',
                    joined,
                    re.IGNORECASE,
                )
            )
        )
        ucl_gate_orders = sorted(set(GATE_RE.findall(joined)))
        ucl_perform_ids = sorted(
            {
                a or b
                for a, b in PERFORM_RE.findall(joined)
                if a or b
            }
        )
        issues = []
        if sec["char_ids"] and not blocks:
            issues.append("UCL character block not found")
        non_recruit_ok = bool(re.search(r"deny_all\s*=\s*true", apprentice)) or bool(
            NON_RECRUIT_GATES.intersection(ucl_gate_orders)
        )
        if blocks and sec["needs_deny"] and not non_recruit_ok:
            issues.append("guide expects non-recruiting master, but UCL lacks deny_all=true")
        if blocks:
            # Multi-master sections list gates for NPCs not covered by the
            # section's single data-file/character-id pair; skip noisy checks.
            if not sec["multi_master"] and len(sec["guide_gate_orders"]) <= 2:
                for gate in sec["guide_gate_orders"]:
                    if gate not in ucl_gate_orders:
                        issues.append(f"guide gate_order missing in UCL: {gate}")
            if not sec["multi_master"]:
                for perform in sec["guide_perform_ids"]:
                    norm = perform.replace("_", "-")
                    if not any(norm == p.replace("_", "-") for p in ucl_perform_ids):
                        issues.append(f"guide perform id missing in UCL: {perform}")
        if placeholders:
            issues.append("UCL still has unimplemented inquiries: " + ", ".join(placeholders))
        rows.append(
            {
                **sec,
                "ucl_blocks": len(blocks),
                "has_apprentice": bool(apprentice),
                "has_deny_all": bool(re.search(r"deny_all\s*=\s*true", apprentice)),
                "ucl_gate_orders": ucl_gate_orders,
                "ucl_perform_ids": ucl_perform_ids,
                "ucl_unimplemented_keys": placeholders,
                "issues": issues,
            }
        )

    result = {
        "sections": len(rows),
        "sections_with_issues": sum(1 for r in rows if r["issues"]),
        "total_issues": sum(len(r["issues"]) for r in rows),
        "rows": rows,
    }
    return result


def render(result: dict) -> str:
    lines = [
        "# 新手拜师门派指南 — 行为覆盖审计（B2）",
        "",
        "## 概览",
        "",
        f"- 指南 §2 条目：{result['sections']}",
        f"- 存在审计提示的条目：{result['sections_with_issues']}",
        f"- 提示总数：{result['total_issues']}",
        "",
        "> 说明：本审计仅比较指南明确写出的行为声明与当前 UCL 数据块。",
        "> `unimplemented` 占位是否属于真实缺口仍需按 LPC 源逐条确认；本表用于定位待复核项，不直接判定为缺陷。",
        "",
        "## 明细",
        "",
        "| 条目 | 标题 | 指导行 | 提示 |",
        "|------|------|--------|------|",
    ]
    for row in result["rows"]:
        if row["issues"]:
            issues = "<br>".join(row["issues"]).replace("|", "\\|")
            lines.append(
                f"| {row['section']} | {row['title']} | {row['line']} | {issues} |"
            )
    lines.append("")
    return "\n".join(lines)


def main() -> None:
    result = audit()
    OUT_JSON.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    OUT_MD.write_text(render(result), encoding="utf-8")
    print(
        f"wrote {OUT_JSON.as_posix()} and {OUT_MD.as_posix()}: "
        f"{result['sections']} sections, {result['total_issues']} findings"
    )


if __name__ == "__main__":
    main()
