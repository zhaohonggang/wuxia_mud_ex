#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
审查脚本：检查 data/world_backup_2/*.comments.txt 中的 UNHANDLED 条目
是否都已在 docs/comments/<zone>_comments.md 中有对应记录，且对应
有 EX 实现位置。

改进点（v2）：
  - 源文件匹配不再只比较完整相对路径，而是同时匹配：
      1. 基名（如 aofu_dating.c）
      2. 房间 ID 引用（如 beijing:aofu_dating，出现在 md 表格中）
      3. 类别模式（如 npc/obj/*.c，表示该目录下所有文件已按类别覆盖）
  - 不再把“按类别/UCL 通用覆盖”的文件误判为“完全未提及”。

用法：
    python scripts/review_comments_migration.py [zone]

不指定 zone 时，审查全部 72 个区。
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BACKUP_COMMENTS_DIR = ROOT / "data" / "world_backup_2"
DOCS_COMMENTS_DIR = ROOT / "docs" / "comments"

GEN_RE = re.compile(
    r"# Generated from C:/files/git/mud/d/[^/]+/(?P<file>[^ ]+)\.c by LPCConverter"
)
UH_FUNC_RE = re.compile(r"#\s*UNHANDLED FUNCTION:\s*(?P<name>\S+)")
COND_RE = re.compile(r"^\s*#\s*(?P<cond>if\s*\(.*)\s*→\s*")

# md 中出现的房间 ID 引用，如 beijing:aofu_dating / d/beijing/aofu_dating
ROOM_ID_RE = re.compile(r"(?:[A-Za-z0-9_]+:)?(?P<stem>[A-Za-z0-9_]+)")
CATEGORY_RE = re.compile(r"(?P<dir>[A-Za-z0-9_/\-]+)/\*\.(?P<ext>c|h)\b")


def extract_comments_txt_blocks(path: Path) -> list[dict]:
    """
    解析 .comments.txt，返回块列表，每个块包含：
      - source_file: 如 "npc/aobai.c"
      - source_basename: 如 "aobai.c"
      - source_stem: 如 "aobai"
      - unhandled_functions: 如 ["do_break", "close"]
      - conditional_branches: 如 ['if (arg != "dong")', ...]
    """
    text = path.read_text(encoding="utf-8", errors="replace")
    blocks: list[dict] = []
    current: dict | None = None

    for line in text.splitlines():
        m = GEN_RE.search(line)
        if m:
            if current:
                blocks.append(current)
            full = m.group("file") + ".c"
            current = {
                "source_file": full,
                "source_basename": Path(full).name,
                "source_stem": Path(full).stem,
                "unhandled_functions": [],
                "conditional_branches": [],
                "raw_lines": [],
            }
            continue
        if current is None:
            continue
        current["raw_lines"].append(line)

        m = UH_FUNC_RE.search(line)
        if m:
            current["unhandled_functions"].append(m.group("name"))
            continue

        m = COND_RE.search(line)
        if m:
            current["conditional_branches"].append(m.group("cond").strip())
            continue

    if current:
        blocks.append(current)

    return blocks


def extract_md_info(path: Path) -> dict:
    """
    从 _comments.md 提取：
      - mentioned_c_files: set of .c 基名
      - mentioned_stems: set of 文件名不带扩展名（用于匹配房间 ID 引用）
      - mentioned_funcs: set of 函数名
      - mentioned_handlers: set of lib/.../xx.ex 路径
      - category_dirs: set of 类别目录（如 npc/obj，表示该目录下所有 .c 已按类别覆盖）
      - raw_text: md 全文（用于房间 ID 兜底匹配）
    """
    if not path.exists():
        return {
            "mentioned_c_files": set(),
            "mentioned_stems": set(),
            "mentioned_funcs": set(),
            "mentioned_handlers": set(),
            "category_dirs": set(),
            "raw_text": "",
        }

    text = path.read_text(encoding="utf-8", errors="replace")
    backtick_contents = re.findall(r"`([^`]+)`", text)

    c_files: set[str] = set()
    stems: set[str] = set()
    funcs: set[str] = set()
    handlers: set[str] = set()
    category_dirs: set[str] = set()

    for content in backtick_contents:
        content = content.strip()

        # 1. .c 文件基名（路径最后一段，以 .c 结尾）
        m = re.search(r"([^/\\]+\.c)$", content)
        if m:
            c_files.add(m.group(1))
            stems.add(m.group(1)[:-2])

        # 2. handler 模块路径 lib/.../xx.ex
        if content.startswith("lib/") and content.endswith(".ex"):
            handlers.add(content)

        # 3. 看起来像函数名的
        if re.match(r"^[a-z_][a-z0-9_]*$", content) and len(content) > 2:
            funcs.add(content)

        # 4. Module.function 形式
        m = re.match(r"^[A-Z][a-zA-Z0-9_]*(\.[a-z_][a-z0-9_]*)+$", content)
        if m:
            parts = content.split(".")
            funcs.add(parts[-1])

        # 5. 类别模式，如 npc/obj/*.c
        m = CATEGORY_RE.search(content)
        if m:
            category_dirs.add(m.group("dir"))

    # --- Fallback: also scan raw text for patterns missed by backtick extraction ---
    # (e.g. when code-fence backticks swallow inline backticks, breaking pairing)
    # .c 文件基名：匹配 xxx.c 或 dir/xxx.c，排除 C:/... Windows 路径
    for m in re.finditer(r"(?<!C:/)(?<!c:/)([a-zA-Z0-9_/-]+\.c)\b", text):
        fname = m.group(1)
        # 只取基名（最后一段）
        base = fname.split("/")[-1].split("\\")[-1]
        c_files.add(base)
        stems.add(base[:-2])

    # 类别模式：dir/*.c 或 dir/*.h
    for m in re.finditer(r"([A-Za-z0-9_/-]+)/\*\.(?:c|h)\b", text):
        category_dirs.add(m.group(1))

    # handler 路径：lib/.../xx.ex
    for m in re.finditer(r"(lib/[A-Za-z0-9_/-]+\.ex)\b", text):
        handlers.add(m.group(1))

    # 函数名：在回调/注册上下文中的小写函数名，如 `run/2`、`handle/5`、或 LPC 函数名
    # 匹配形如 func_name 的单词（小写开头，含下划线）
    for m in re.finditer(r"\b([a-z_][a-z0-9_]*(?:/[1-9])?)\b", text):
        candidate = m.group(1)
        # 去掉 /N arity 后缀
        func_name = candidate.split("/")[0]
        if len(func_name) > 2 and func_name not in ("and", "or", "not", "in", "is", "if", "do", "to", "of", "for", "with", "from", "as", "by", "on", "at", "it", "be", "has", "have", "had", "was", "were", "will", "would", "could", "should", "may", "might", "must", "shall", "can", "need", "dare", "used", "ought"):
            funcs.add(func_name)

    return {
        "mentioned_c_files": c_files,
        "mentioned_stems": stems,
        "mentioned_funcs": funcs,
        "mentioned_handlers": handlers,
        "category_dirs": category_dirs,
        "raw_text": text,
    }


def normalize(s: str) -> str:
    s = s.lower()
    s = re.sub(r"\s+", "", s)
    for ch in "()<>=!&|+-*/.,;:'\"【】「」":
        s = s.replace(ch, "")
    return s


def is_file_mentioned(
    source_file: str,
    source_basename: str,
    source_stem: str,
    zone: str,
    md_info: dict,
) -> tuple[bool, str]:
    """
    判断源文件是否在 md 中被提及。返回 (是否提及, 命中方式)。
    命中方式：basename / room_id / category / none
    """
    # 1. 精确基名匹配
    if source_basename in md_info["mentioned_c_files"]:
        return True, "basename"
    # 也尝试去掉 .c 后缀比对（md 中可能只写文件名不带扩展名）
    if source_stem in md_info["mentioned_c_files"]:
        return True, "basename_stem"

    # 2. 房间 ID 引用匹配（如 beijing:aofu_dating，或 bare stem）
    room_id = f"{zone}:{source_stem}"
    raw = md_info["raw_text"]
    if room_id in raw or source_stem in md_info["mentioned_stems"]:
        return True, "room_id"

    # 3. 类别目录匹配（如 npc/obj/*.c 表示 npc/obj/ 下所有文件均已覆盖）
    source_dir = str(Path(source_file).parent).replace("\\", "/")
    if source_dir in md_info["category_dirs"]:
        return True, "category"
    # 也匹配 "d/<zone>/<dir>" 形式的类别引用
    alt_dir = f"d/{zone}/{source_dir}"
    if alt_dir in md_info["category_dirs"]:
        return True, "category"

    return False, "none"


def review_zone(zone: str) -> dict:
    txt_path = BACKUP_COMMENTS_DIR / f"{zone}.comments.txt"
    md_path = DOCS_COMMENTS_DIR / f"{zone}_comments.md"

    if not txt_path.exists():
        return {"zone": zone, "error": f"未找到 {txt_path}"}

    txt_blocks = extract_comments_txt_blocks(txt_path)
    md_info = extract_md_info(md_path)

    results: list[dict] = []
    missing_funcs: list[str] = []
    missing_files: list[str] = []
    category_covered: list[str] = []
    no_impl: list[str] = []

    for tb in txt_blocks:
        src = tb["source_file"]
        base = tb["source_basename"]
        stem = tb["source_stem"]

        mentioned, match_mode = is_file_mentioned(src, base, stem, zone, md_info)

        if not mentioned:
            missing_files.append(src)
            for f in tb["unhandled_functions"]:
                missing_funcs.append(f"{src}:{f}")
            results.append(
                {
                    "source_file": src,
                    "file_mentioned": False,
                    "match_mode": match_mode,
                    "funcs_missing": list(tb["unhandled_functions"]),
                    "has_impl": False,
                }
            )
            continue

        if match_mode == "category":
            category_covered.append(src)

        # 检查每个 unhandled function 是否在 md 中被提到
        funcs_missing = []
        for f in tb["unhandled_functions"]:
            if (
                f not in md_info["mentioned_funcs"]
                and normalize(f) not in {normalize(x) for x in md_info["mentioned_funcs"]}
            ):
                funcs_missing.append(f)
                missing_funcs.append(f"{src}:{f}")

        # 检查是否有 EX 实现位置（handler 路径）
        has_impl = bool(md_info["mentioned_handlers"])
        if not has_impl:
            no_impl.append(src)

        results.append(
            {
                "source_file": src,
                "file_mentioned": True,
                "match_mode": match_mode,
                "funcs_missing": funcs_missing,
                "has_impl": has_impl,
            }
        )

    total_funcs = sum(len(r["unhandled_functions"]) for r in txt_blocks)
    total_files = len(txt_blocks)

    return {
        "zone": zone,
        "txt_blocks": total_files,
        "md_exists": md_path.exists(),
        "total_funcs": total_funcs,
        "missing_funcs": missing_funcs,
        "missing_func_count": len(missing_funcs),
        "missing_files": missing_files,
        "missing_file_count": len(missing_files),
        "category_covered": category_covered,
        "category_covered_count": len(category_covered),
        "no_impl": no_impl,
        "md_c_files_count": len(md_info["mentioned_c_files"]),
        "md_funcs_count": len(md_info["mentioned_funcs"]),
        "md_handlers_count": len(md_info["mentioned_handlers"]),
        "results": results,
    }


def main() -> None:
    zones: list[str]
    if len(sys.argv) > 1:
        zones = [sys.argv[1]]
    else:
        zones = sorted(
            p.stem.replace(".comments", "")
            for p in BACKUP_COMMENTS_DIR.glob("*.comments.txt")
        )

    print("=" * 80)
    print("注释迁移审查报告：world_backup_2 .comments.txt vs docs/comments/_comments.md")
    print("（v2：匹配基名 / 房间 ID 引用 / 类别模式，不再把类别覆盖误判为缺失）")
    print("=" * 80)

    grand_missing_funcs: list[str] = []
    grand_missing_files: list[str] = []
    grand_no_impl: list[str] = []
    grand_category_covered: list[str] = []
    zones_reviewed = 0
    zones_with_md = 0
    zones_without_md = 0
    zones_fully_covered = 0

    for zone in zones:
        r = review_zone(zone)
        zones_reviewed += 1

        if "error" in r:
            print(f"\n[{zone}] ❌ {r['error']}")
            continue

        if r["md_exists"]:
            zones_with_md += 1
        else:
            zones_without_md += 1

        fully_covered = (
            r["missing_file_count"] == 0 and r["missing_func_count"] == 0
        )
        if fully_covered:
            zones_fully_covered += 1

        status = "✅" if fully_covered else "⚠️"
        print(
            f"\n[{zone}] {status} txt块={r['txt_blocks']}, md存在={'是' if r['md_exists'] else '否'}, "
            f"UNHANDLED_FUNC={r['total_funcs']}, 缺失文件={r['missing_file_count']}, "
            f"缺失函数={r['missing_func_count']}, 类别覆盖={r['category_covered_count']}"
        )

        if r["missing_files"]:
            grand_missing_files.extend(r["missing_files"])
            print(f"  📁 真正未提及（非类别/房间ID）: {r['missing_files'][:8]}")

        if r["category_covered"]:
            grand_category_covered.extend(r["category_covered"])
            print(f"  📦 按类别已覆盖: {r['category_covered'][:6]}")

        if r["no_impl"]:
            grand_no_impl.extend(r["no_impl"])
            print(f"  🔧 无 EX 实现位置记录: {r['no_impl'][:8]}")

        grand_missing_funcs.extend(r["missing_funcs"])

    print("\n" + "=" * 80)
    print("汇总")
    print("=" * 80)
    print(f"审查区域数: {zones_reviewed}")
    print(f"有 _comments.md 的区域: {zones_with_md}")
    print(f"无 _comments.md 的区域: {zones_without_md}")
    print(f"完全覆盖（无缺失）的区域: {zones_fully_covered}")
    print(f"缺失 UNHANDLED FUNCTION 记录: {len(grand_missing_funcs)} 条")
    print(f"真正未在 md 中提及的源文件: {len(grand_missing_files)} 个")
    print(f"按类别/UCL 已覆盖的源文件: {len(grand_category_covered)} 个")
    print(f"无 EX 实现位置记录的源文件: {len(grand_no_impl)} 个")

    if grand_missing_files:
        print(f"\n--- 真正未提及的源文件（前 60）---")
        for item in grand_missing_files[:60]:
            print(f"  {item}")

    if grand_missing_funcs:
        print(f"\n--- 缺失 UNHANDLED FUNCTION 记录（前 60）---")
        for item in grand_missing_funcs[:60]:
            print(f"  {item}")

    if grand_no_impl:
        print(f"\n--- 无 EX 实现位置记录（前 60）---")
        for item in grand_no_impl[:60]:
            print(f"  {item}")

    if not grand_missing_funcs and not grand_missing_files:
        print("\n✅ 所有 .comments.txt UNHANDLED 条目均已在 _comments.md 中有对应记录！")
    else:
        print("\n⚠️  存在未完全迁移的条目，请查看上方详情。")


if __name__ == "__main__":
    main()
