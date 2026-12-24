#!/usr/bin/env python3
"""
全量回归辅助脚本（按 AGENTS.md §0.4 分批执行）

用法（在 Windows Git Bash / PowerShell 中）：
    python scripts/run_full_regression.py --batches admin communication condition
    python scripts/run_full_regression.py --all-suggested

注意：
- 本脚本由用户手动触发，AI 不会自行运行全量回归（AGENTS.md §0.4 第 1 条）。
- 每批独立运行 `mix test <目录>`，禁止一次性塞入全部测试目录（§0.4 第 5 条）。
- 执行前请确保已获用户明确授权，并已准备好 character_metadata_backup.sql。
- 所有批次完成后，脚本会自动将 `docs/待全量回归清单.zh-CN.md` 归档到
  `docs/archived/` 并加日期后缀，同时在原位置建立新的待办入口文件。
  commit/push 仍需用户明确授权并带 `character_metadata_backup.sql`。
"""

import argparse
import re
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path
from typing import List, Tuple

REPO_ROOT = Path(__file__).resolve().parent.parent
DOCS_DIR = REPO_ROOT / "docs"
ARCHIVED_DIR = DOCS_DIR / "archived"
CHECKLIST_PATH = DOCS_DIR / "待全量回归清单.zh-CN.md"

DOCKER_COMPOSE_FILE = "docker-compose.dev.yml"
TEST_DB_URL = "postgresql://postgres:postgres@db:5432/ex_venture_test"

# 已知基线红（不计入新增失败），按 AGENTS.md「已知既有红」
BASELINE_RED = {
    "equipment": 6,
    "carry_character": 5,
    "inquiry_sect_masters": (15, 19),
    "honghua": "OOM",
    "sect_master": 2,
    "cross_zone_npc": 1,
    "mingjiao": 1,
    "lpc_condition": 1,
    "ouyang": 1,
    "veto": 2,
    "wudu": 1,
    "combat": 25,          # test/kantele/combat/ 基线 25 failures / 2845 tests
    "in_game_commands": "timeout",  # in_game_commands_test.exs:568 reload 60s 超时
}

# 按 AGENTS.md §0.4 第 6 条建议的批次拆分（已验证安全的基础目录）
# 注意：
# - test/kantele/web 目录不存在，已移除。
# - test/kantele/world 顶层有 315 个 .exs，整批一次跑在 16GB Docker 下会
#   OOM（exit 137）；test/kantele/character 顶层 277 个 + test/kantele 顶层 26 个
#   同样从未被旧批次覆盖。故 build_suggested_batches() 动态扫描 test/kantele 下
#   所有未被 BASE_BATCHES 覆盖的 .exs，按 FILES_PER_BATCH 分片，保证 100% 覆盖且
#   每片独立一次 mix test，绝不一次性全量、不 OOM。
BASE_BATCHES: List[str] = [
    "test/kantele/admin",
    "test/kantele/communication",
    "test/kantele/condition",
    "test/kantele/output",
    "test/kantele/util",
    "test/kantele/character/commands",
    "test/kantele/combat",
    "test/kantele/economy",
    "test/kantele/item",
    "test/kantele/npc",
    "test/kantele/quest",
]

KANTELE_TEST_DIR = REPO_ROOT / "test" / "kantele"
FILES_PER_BATCH = 40  # 每片最多 40 个 .exs，避免单次加载全部世界数据 OOM


def safe_print(text: str, file=sys.stdout) -> None:
    """安全打印：遇到当前编码不可编码的字符（如 Windows gbk 环境下的 �）时替换，
    避免 UnicodeEncodeError 中断回归脚本。"""
    enc = getattr(file, "encoding", None) or "utf-8"
    try:
        print(text, file=file)
    except UnicodeEncodeError:
        print(text.encode(enc, errors="replace").decode(enc, errors="replace"), file=file)


def build_suggested_batches() -> List[str]:
    """构造建议批次：基础目录 + 未覆盖 .exs 的分片（100% 覆盖，无重复无遗漏）。"""
    batches = list(BASE_BATCHES)
    if not KANTELE_TEST_DIR.exists():
        return batches

    # mix test <dir> 会递归子目录，故某 .exs 若位于任一基础目录之下即视为已覆盖
    covered_dirs = [Path(b) for b in BASE_BATCHES]

    def is_covered(rel_path: Path) -> bool:
        return any(d in rel_path.parents for d in covered_dirs)

    remaining = sorted(
        p.relative_to(REPO_ROOT).as_posix()
        for p in KANTELE_TEST_DIR.rglob("*.exs")
        if not is_covered(p.relative_to(REPO_ROOT))
    )
    for i in range(0, len(remaining), FILES_PER_BATCH):
        batches.append(" ".join(remaining[i : i + FILES_PER_BATCH]))

    return batches


SUGGESTED_BATCHES: List[str] = build_suggested_batches()

NEW_CHECKLIST_TEMPLATE = """# 待全量回归清单

> 按 AGENTS.md §0.4：AI 不自行跑全量回归（`mix test` 全部 663+ 文件），
> 每批本该跑全量回归的改动登记于此，用户审阅并明确指示后再执行。
> 定向测试不受此限。

> **执行方式（2026-12-22 用户确立 · §0.4 第 6 条）**：获授权后**一律分批执行，
> 禁止一次性全量** —— 按测试目录拆批，每批独立跑 `mix test <目录>`，保证整轮顺利跑完、
> 不 OOM、不生成 dump 文件。推荐使用 `scripts/run_full_regression.py` 辅助执行。
> 每批统一带 `unset DATABASE_URL; TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test; ERL_CRASH_DUMP_BYTES=0`。

> **归档规则（2026-12-23 用户确立 · §0.4 第 7 条）**：每次分批全量回归完成后，
> 在本清单首部加入归档声明（标注回归范围、提交号、结果），并将本清单移至
> `docs/archived/` 并加日期后缀归档；同步更新 `.workbuddy-ai/memory/MEMORY.md`
> 与当日工作日志，移除「待授权/待办」中已完成的全量回归条目；随后在原位置建一个
> 新的 `docs/待全量回归清单.zh-CN.md` 作为下一次待办入口。commit/push 仍需用户明确授权
> 并带 `character_metadata_backup.sql`。

## 当前待办

暂无待办条目。下次有本该跑全量回归的改动时，在此登记条目，等待用户审阅并明确指示。
"""


def run_batch(batch_dir: str) -> Tuple[int, str, str]:
    """运行单批测试，返回 (退出码, stdout, stderr)"""
    cmd = [
        "docker", "compose", "-f", DOCKER_COMPOSE_FILE, "run", "--rm",
        "-e", "MIX_ENV=test",
        "-e", f"TEST_DATABASE_URL={TEST_DB_URL}",
        "-e", "ERL_CRASH_DUMP_BYTES=0",
        "app", "sh", "-c",
        f'unset DATABASE_URL; mix test {batch_dir}',
    ]
    print(f"\n=== 运行批次: {batch_dir} ===")
    result = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, errors="replace")
    safe_print(result.stdout)
    if result.stderr:
        safe_print("STDERR: " + result.stderr, file=sys.stderr)
    return result.returncode, result.stdout, result.stderr


def archive_checklist() -> Path:
    """将待全量回归清单归档到 docs/archived/，并新建原位置入口文件"""
    if not CHECKLIST_PATH.exists():
        print(f"警告：{CHECKLIST_PATH} 不存在，跳过归档。", file=sys.stderr)
        return None

    ARCHIVED_DIR.mkdir(parents=True, exist_ok=True)
    today = datetime.now().strftime("%Y-%m-%d")
    archived_name = f"待全量回归清单-{today}-archived.zh-CN.md"
    archived_path = ARCHIVED_DIR / archived_name

    shutil.move(str(CHECKLIST_PATH), str(archived_path))
    print(f"\n已归档清单：{archived_path}")

    # 在原位置建立新的待办入口
    CHECKLIST_PATH.write_text(NEW_CHECKLIST_TEMPLATE, encoding="utf-8")
    print(f"已新建原位置清单入口：{CHECKLIST_PATH}")

    return archived_path


def short_batch_label(batch: str) -> str:
    """长文件分片批次在状态行只显示首末文件，便于阅读。"""
    parts = batch.split()
    if len(parts) <= 2:
        return batch
    common = Path(parts[0]).parent.as_posix()
    if all(Path(p).parent.as_posix() == common for p in parts):
        return f"{common}/({Path(parts[0]).name} ... {Path(parts[-1]).name}, {len(parts)} 文件)"
    return f"({parts[0]} ... {parts[-1]}, {len(parts)} 项)"


def parse_failures(stdout) -> int:
    """从 mix test 输出中粗略解析失败数（可根据实际输出格式调整）"""
    if stdout is None:
        return -1
    match = re.search(r"(\d+) failure", stdout)
    return int(match.group(1)) if match else -1


def main():
    parser = argparse.ArgumentParser(description="分批全量回归辅助脚本")
    parser.add_argument("--batches", nargs="+", help="指定测试目录批次（空格分隔）")
    parser.add_argument("--all-suggested", action="store_true",
                        help="运行 §0.4 建议的全部批次（仍按批次独立执行）")
    parser.add_argument("--no-archive", action="store_true",
                        help="所有批次完成后不自动归档清单（仅用于调试）")
    args = parser.parse_args()

    if args.batches and args.all_suggested:
        print("错误：--batches 与 --all-suggested 不可同时使用", file=sys.stderr)
        sys.exit(2)

    batches = args.batches if args.batches else (SUGGESTED_BATCHES if args.all_suggested else None)
    if not batches:
        parser.print_help()
        sys.exit(2)

    overall_failed = False
    for batch in batches:
        exit_code, stdout, _ = run_batch(batch)
        failures = parse_failures(stdout)
        status = "通过" if exit_code == 0 else f"失败（exit {exit_code}）"
        print(f"[{short_batch_label(batch)}] {status}，失败数：{failures}")
        if exit_code != 0:
            overall_failed = True

    if overall_failed:
        print("\n⚠️  有批次未通过，请检查是否为基线已知红或新增失败。")
        print("   建议先修复新增失败后再提交。")
    else:
        print("\n✅ 所有批次均通过。")

    # 归档清单（跑完即归档，由用户决定后续 commit/push）
    if not args.no_archive:
        archive_checklist()
        print("\n📋 后续步骤：")
        print("   1. 检查 git status 确认所有变更")
        print("   2. 准备 character_metadata_backup.sql")
        print("   3. 向用户申请 commit + push 授权（需带 character_metadata_backup.sql）")

    sys.exit(1 if overall_failed else 0)


if __name__ == "__main__":
    main()