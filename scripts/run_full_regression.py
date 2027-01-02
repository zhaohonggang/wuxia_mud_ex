#!/usr/bin/env python3
"""
全量回归辅助脚本（按 AGENTS.md §0.4 分批执行）

用法（在 Windows Git Bash / PowerShell 中）：
    python scripts/run_full_regression.py --verify-only
    python scripts/run_full_regression.py --batches test/kantele/admin test/kantele/communication
    python scripts/run_full_regression.py --all-suggested

注意：
- 本脚本由用户手动触发，AI 不会自行运行全量回归（AGENTS.md §0.4 第 1 条）。
- 每批独立运行 `mix test <目录或文件>`，禁止一次性塞入全部测试目录（§0.4 第 5 条）。
- 未覆盖的 .exs 按「行数 + 文件数 + Loader.load 密度」三预算动态加权分片
  （扫描范围为整个 test/，排除 test_helper.exs）；超大文件
  （>= LARGE_FILE_LINE_THRESHOLD 行）独立成批，规避单文件编译 OOM。
  `test/kantele/combat`、`test/kantele/character/commands` 因体量远超常规预算，
  已从固定 BASE_BATCHES 移出交由动态分片；含 `Loader.load()` 的文件按
  LOADER_LINE_WEIGHT 加权并限制每批不超过 MAX_LOADER_FILES_PER_BATCH 个，
  避免多个「加载完整世界（4410 rooms / 3438 chars）」的测试在同一 BEAM VM 内叠加内存。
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

# 已知基线红（仅作人工核对参考，不参与脚本的自动失败判定）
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
    "combat": 25,          # test/kantele/combat/ 基线 25 failures
    "in_game_commands": "timeout",  # in_game_commands_test.exs:568 reload 60s 超时
}

# 按 AGENTS.md §0.4 第 6 条建议的批次拆分（已验证安全的小型基础目录）
# 注意：
# - test/kantele/web 目录不存在，已移除。
# - test/kantele/combat（225 文件 / 40,642 行）与
#   test/kantele/character/commands（101 文件 / 14,360 行）远超常规预算，
#   已移出固定批次，交由 build_suggested_batch_specs() 动态拆分。
# - 除 BASE_BATCHES 外的 .exs 由 build_suggested_batch_specs() 扫描整个 test/
#   并按「加权行数 + 文件数 + Loader.load 密度」三预算分片，100% 覆盖、无重复无遗漏。
BASE_BATCHES: List[str] = [
    "test/kantele/admin",
    "test/kantele/communication",
    "test/kantele/condition",
    "test/kantele/output",
    "test/kantele/util",
    "test/kantele/economy",
    "test/kantele/item",
    "test/kantele/npc",
    "test/kantele/quest",
]

TEST_ROOT = REPO_ROOT / "test"
EXCLUDED_TEST_FILES = {"test/test_helper.exs"}  # 辅助脚本，非测试文件
# 触发完整 UCL 世界加载的调用标记：Loader.load()（loader_test 直接测试）和
# TestWorld.load()（其余测试文件经 ETS 缓存复用，但单进程内仍只加载一次）。
# run_full_regression.py 按文件扫描，无法跨进程感知 ETS 缓存，故把两者都
# 视为 Loader 文件，受 MAX_LOADER_FILES_PER_BATCH 限制，压低单批峰值内存。
LOADER_MARKERS = (b"Loader.load(", b"TestWorld.load(", b"Kantele.World.TestWorld.load(")
MAX_LINES_PER_BATCH = 4000        # 普通分片加权行数上限（降低以压低单批内存峰值）
MAX_FILES_PER_BATCH = 20          # 普通分片文件数上限（从 40 降至 20）
LARGE_FILE_LINE_THRESHOLD = 5000  # 单文件超此物理行数即独立成批，避免并发编译 OOM
LOADER_LINE_WEIGHT = 3            # 含 Loader.load()/TestWorld.load() 的文件按 3 倍行数计入预算
MAX_LOADER_FILES_PER_BATCH = 2    # 每批最多 2 个全量世界加载文件，压低峰值内存


def safe_print(text: str, file=sys.stdout) -> None:
    """安全打印：遇到当前编码不可编码的字符（如 Windows gbk 环境下的 �）时替换，
    避免 UnicodeEncodeError 中断回归脚本。"""
    enc = getattr(file, "encoding", None) or "utf-8"
    try:
        print(text, file=file)
    except UnicodeEncodeError:
        print(text.encode(enc, errors="replace").decode(enc, errors="replace"), file=file)


def file_line_count(path: Path) -> int:
    """统计文件行数（容错读取，避免个别非 UTF-8 字节中断分批）。"""
    try:
        with path.open("r", encoding="utf-8", errors="replace") as handle:
            return sum(1 for _ in handle)
    except OSError:
        return 0


def file_has_loader(path: Path) -> bool:
    """判断测试是否会触发完整 UCL 世界加载（Loader.load() 或 TestWorld.load()）。"""
    try:
        data = path.read_bytes()
        return any(marker in data for marker in LOADER_MARKERS)
    except OSError:
        return False


def all_test_files() -> List[Path]:
    """返回 test/ 下全部需回归的 .exs（排除 test_helper.exs 等辅助文件）。"""
    if not TEST_ROOT.exists():
        return []
    return sorted(
        p for p in TEST_ROOT.rglob("*.exs")
        if p.relative_to(REPO_ROOT).as_posix() not in EXCLUDED_TEST_FILES
    )


def build_suggested_batch_specs() -> List[dict]:
    """构造建议批次规格：基础目录 + 未覆盖 .exs 的三预算加权分片。

    1. BASE_BATCHES 保持已验证安全的小型目录批次；体量大的 combat /
       character/commands 移出，交由动态分片。
    2. 单文件 >= LARGE_FILE_LINE_THRESHOLD 独立成批，避免并发编译 OOM。
    3. 其余文件按路径顺序贪心打包，同时满足：
       - 加权行数（含 Loader.load() 的文件 × LOADER_LINE_WEIGHT）<= MAX_LINES_PER_BATCH
       - 文件数 <= MAX_FILES_PER_BATCH
       - Loader.load() 文件数 <= MAX_LOADER_FILES_PER_BATCH

    返回每项含 batch（传给 mix test 的参数串）、roots（路径对象列表）、
    lines（实际物理行数，目录批次为 None）、budget（加权行数）、
    files（文件数）、loader（Loader.load 文件数）。
    """
    specs: List[dict] = [
        {"batch": b, "roots": [REPO_ROOT / b], "lines": None,
         "budget": None, "files": None, "loader": None}
        for b in BASE_BATCHES
    ]
    if not TEST_ROOT.exists():
        return specs

    # mix test <dir> 会递归子目录，故某 .exs 若位于任一基础目录之下即视为已覆盖
    covered_dirs = [Path(b) for b in BASE_BATCHES]

    def is_covered(rel_path: Path) -> bool:
        return any(d in rel_path.parents for d in covered_dirs)

    remaining = sorted(
        (p for p in all_test_files() if not is_covered(p.relative_to(REPO_ROOT))),
        key=lambda p: p.relative_to(REPO_ROOT).as_posix(),
    )

    large_files: List[Path] = []
    normal_files: List[Path] = []
    for path in remaining:
        (large_files if file_line_count(path) >= LARGE_FILE_LINE_THRESHOLD else normal_files).append(path)

    # 超大文件各自独立成批
    for path in large_files:
        lines = file_line_count(path)
        specs.append({
            "batch": path.relative_to(REPO_ROOT).as_posix(),
            "roots": [path],
            "lines": lines,
            "budget": lines * (LOADER_LINE_WEIGHT if file_has_loader(path) else 1),
            "files": 1,
            "loader": 1 if file_has_loader(path) else 0,
        })

    # 普通文件按加权行数 + 文件数 + Loader 密度三预算顺序打包
    bucket: List[Path] = []
    bucket_lines = 0
    bucket_budget = 0
    bucket_loader = 0

    def flush_bucket() -> None:
        nonlocal bucket, bucket_lines, bucket_budget, bucket_loader
        if bucket:
            specs.append({
                "batch": " ".join(p.relative_to(REPO_ROOT).as_posix() for p in bucket),
                "roots": list(bucket),
                "lines": bucket_lines,
                "budget": bucket_budget,
                "files": len(bucket),
                "loader": bucket_loader,
            })
            bucket, bucket_lines, bucket_budget, bucket_loader = [], 0, 0, 0

    for path in normal_files:
        lines = file_line_count(path)
        has_loader = file_has_loader(path)
        weight = lines * (LOADER_LINE_WEIGHT if has_loader else 1)
        if bucket and (
            bucket_budget + weight > MAX_LINES_PER_BATCH
            or len(bucket) >= MAX_FILES_PER_BATCH
            or (has_loader and bucket_loader >= MAX_LOADER_FILES_PER_BATCH)
        ):
            flush_bucket()
        bucket.append(path)
        bucket_lines += lines
        bucket_budget += weight
        if has_loader:
            bucket_loader += 1
    flush_bucket()

    return specs


def build_suggested_batches() -> List[str]:
    """构造建议批次命令串（100% 覆盖，无重复无遗漏）。"""
    return [spec["batch"] for spec in build_suggested_batch_specs()]


def verify_batch_coverage(specs: List[dict]) -> bool:
    """校验分批计划：100% 覆盖、无重复、加权行数/文件数/Loader 密度不超限。"""
    all_files = sorted(p.resolve() for p in all_test_files())
    covered: dict = {}

    for spec in specs:
        for root in spec["roots"]:
            matched = sorted(root.rglob("*.exs")) if root.is_dir() else [root]
            for path in matched:
                key = path.resolve()
                if key in covered:
                    safe_print(f"错误：重复覆盖 {key.relative_to(REPO_ROOT).as_posix()}"
                               f"（批次 {covered[key]} 与 {spec['batch'][:80]}）", file=sys.stderr)
                    return False
                covered[key] = spec["batch"][:80]

    missing = [p for p in all_files if p not in covered]
    if missing:
        safe_print(f"错误：遗漏 {len(missing)} 个文件，例如 {missing[0].relative_to(REPO_ROOT).as_posix()}",
                   file=sys.stderr)
        return False

    for spec in specs:
        if spec["files"] is not None and spec["files"] > MAX_FILES_PER_BATCH:
            safe_print(f"错误：批次文件数超限 {spec['files']}: {spec['batch'][:80]}", file=sys.stderr)
            return False
        if spec["budget"] is not None and spec["files"] > 1 and spec["budget"] > MAX_LINES_PER_BATCH:
            safe_print(f"错误：批次加权行数超限 {spec['budget']}: {spec['batch'][:80]}", file=sys.stderr)
            return False
        if spec["loader"] is not None and spec["loader"] > MAX_LOADER_FILES_PER_BATCH:
            safe_print(f"错误：批次 Loader.load 文件数超限 {spec['loader']}: {spec['batch'][:80]}",
                       file=sys.stderr)
            return False

    safe_print(f"✅ 分批校验通过：{len(specs)} 批覆盖全部 {len(all_files)} 个 .exs，无重复无遗漏。")
    return True


def print_batch_plan(specs: List[dict]) -> None:
    """打印分批计划及规模统计。"""
    safe_print(f"\n分批计划（共 {len(specs)} 批，加权行数预算 {MAX_LINES_PER_BATCH}/批，"
               f"大文件阈值 {LARGE_FILE_LINE_THRESHOLD} 行，"
               f"Loader 权重 ×{LOADER_LINE_WEIGHT} / 每批 ≤{MAX_LOADER_FILES_PER_BATCH} 个）：")
    for idx, spec in enumerate(specs, 1):
        detail = ""
        if spec["lines"] is not None:
            detail = (f"  [{spec['files']} 文件 / {spec['lines']} 行 / "
                      f"加权 {spec['budget']} / Loader {spec['loader']}]")
        safe_print(f"  {idx:2d}. {short_batch_label(spec['batch'])}{detail}")


SUGGESTED_BATCH_SPECS: List[dict] = build_suggested_batch_specs()
SUGGESTED_BATCHES: List[str] = [spec["batch"] for spec in SUGGESTED_BATCH_SPECS]

NEW_CHECKLIST_TEMPLATE = """# 待全量回归清单

> 按 AGENTS.md §0.4：AI 不自行跑全量回归（`mix test` 全部测试文件），
> 每批本该跑全量回归的改动登记于此，用户审阅并明确指示后再执行。
> 定向测试不受此限。

> **执行方式（2026-12-22 用户确立 · §0.4 第 6 条）**：获授权后**一律分批执行，
> 禁止一次性全量** —— 按测试目录/文件拆批，每批独立跑 `mix test <目录或文件>`，
> 保证整轮顺利跑完、不 OOM、不生成 dump 文件。推荐使用
> `scripts/run_full_regression.py --all-suggested` 辅助执行（按加权行数 +
> 文件数 + `Loader.load` 密度三预算分片，扫描整个 `test/`；超大文件独立成批；
> 可先用 `--verify-only` 校验分批计划）。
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
    parser.add_argument("--verify-only", action="store_true",
                        help="仅打印并校验分批计划（覆盖/重复/预算），不运行任何测试")
    parser.add_argument("--no-archive", action="store_true",
                        help="所有批次完成后不自动归档清单（仅用于调试）")
    args = parser.parse_args()

    if args.batches and args.all_suggested:
        print("错误：--batches 与 --all-suggested 不可同时使用", file=sys.stderr)
        sys.exit(2)

    if args.verify_only:
        print_batch_plan(SUGGESTED_BATCH_SPECS)
        sys.exit(0 if verify_batch_coverage(SUGGESTED_BATCH_SPECS) else 1)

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