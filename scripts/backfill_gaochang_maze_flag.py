"""回填高昌迷宫 12 个房间的 `maze` 标记（LPC `set("maze", 1)`）。

    python scripts/backfill_gaochang_maze_flag.py            # dry-run（默认）
    python scripts/backfill_gaochang_maze_flag.py --apply    # 写盘

## 缺口来源

LPC `d/gaochang/` 下有 12 个房间显式 `set("maze", 1)`：

    dadian eroom1 eroom2 eroom3 mishi mishi2
    wroom1 wroom2 wroom3 zoulang2 zoulange zoulangw

它们的作用是让 `cmds/usr/recall.c` 与 `cmds/usr/rideto.c` 在迷宫里失效：

    recall.c:14   if (env->query("maze"))  -> "你目前不能使用recall指令😱"
    rideto.c:114  if (... || query("maze")) -> "你发现这里有点古怪，你的坐骑好象不听你的指挥！"

转换器没把 `set("maze", 1)` 写进 UCL（它只认 `set("outdoors", ...)` 这类白名单
flag），于是 `data/world/gaochang.ucl` 里这 12 个房间完全没有 `maze`。
`Kantele.World.Room.flag?/2` 读的就是 `flags`，所以这里补 `flags = ["maze"]`。

## 安全协议

  1. dry-run 默认；`--apply` 才写盘
  2. 写盘前把目标文件复制到 `tmp/backup-<时间戳>/`
  3. 幂等：该房间块已有 `"maze"` flag 则跳过
  4. 只增不改：新 `flags` 块插在房间块的闭合括号之前，不动任何已有行
  5. 写盘后跑 `scripts/validate_ucl.py`
"""
import io
import os
import re
import shutil
import subprocess
import sys
import time

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')

TARGET = os.path.join('data', 'world', 'gaochang.ucl')

# LPC `set("maze", 1)` 的房间（源文件 → UCL rooms 块的 key，两者同名）
MAZE_ROOMS = [
    'dadian', 'eroom1', 'eroom2', 'eroom3', 'mishi', 'mishi2',
    'wroom1', 'wroom2', 'wroom3', 'zoulang2', 'zoulange', 'zoulangw',
]

ROOM_HEADER = re.compile(r'^(\s*)rooms\s+"([A-Za-z0-9_]+)"\s*\{\s*$')


def room_blocks(lines):
    """返回 [(key, header_index, close_index)]，close_index 指向房间块的 `}` 行。"""
    blocks = []
    i = 0
    while i < len(lines):
        match = ROOM_HEADER.match(lines[i])
        if not match:
            i += 1
            continue

        key = match.group(2)
        indent = match.group(1) + '  '
        depth = 1
        j = i + 1
        while j < len(lines) and depth > 0:
            depth += lines[j].count('{') - lines[j].count('}')
            if depth == 0:
                break
            j += 1

        blocks.append((key, indent, i, j))
        i = j + 1

    return blocks


def has_maze_flag(lines, start, end):
    for line in lines[start:end]:
        if re.search(r'"maze"', line):
            return True
    return False


def main():
    apply = '--apply' in sys.argv

    if not os.path.exists(TARGET):
        print('找不到 %s（请在仓库根目录运行）' % TARGET)
        return 1

    with open(TARGET, 'r', encoding='utf-8') as handle:
        original = handle.read()

    lines = original.split('\n')
    blocks = {key: (indent, start, end) for key, indent, start, end in room_blocks(lines)}

    missing = [key for key in MAZE_ROOMS if key not in blocks]
    if missing:
        print('❌ 以下房间在 UCL 里找不到：%s' % ', '.join(missing))
        return 1

    # 从后往前插，避免行号漂移
    targets = []
    for key in MAZE_ROOMS:
        indent, start, end = blocks[key]
        if has_maze_flag(lines, start, end):
            print('  = %-10s 已有 maze flag，跳过' % key)
            continue
        targets.append((key, indent, end))

    if not targets:
        print('✅ 12 个房间都已带 maze flag，无需改动')
        return 0

    for key, indent, close_index in sorted(targets, key=lambda item: -item[2]):
        insert = [indent + 'flags = [', indent + '  "maze"', indent + ']']
        lines[close_index:close_index] = insert
        print('  + %-10s 在房间块末尾插入 flags = ["maze"]' % key)

    updated = '\n'.join(lines)

    if not apply:
        print('\n[dry-run] 将新增 %d 个房间的 maze flag；加 --apply 写盘' % len(targets))
        return 0

    backup_dir = os.path.join('tmp', 'backup-%s' % time.strftime('%Y%m%d-%H%M%S'))
    os.makedirs(backup_dir, exist_ok=True)
    shutil.copy2(TARGET, backup_dir)
    print('\n备份：%s' % backup_dir)

    with open(TARGET, 'w', encoding='utf-8', newline='') as handle:
        handle.write(updated)

    result = subprocess.run(
        [sys.executable, os.path.join('scripts', 'validate_ucl.py'), TARGET],
        capture_output=True,
        text=True,
        encoding='utf-8',
    )
    print(result.stdout.strip() or result.stderr.strip())

    return 0 if result.returncode == 0 else 1


if __name__ == '__main__':
    sys.exit(main())
