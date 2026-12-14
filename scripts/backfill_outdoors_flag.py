"""回填 LPC `set("outdoors", ...)` 房间的 `outdoors` 标记到 EX UCL。

    python scripts/backfill_outdoors_flag.py            # dry-run（默认）
    python scripts/backfill_outdoors_flag.py --apply    # 写盘

## 缺口来源

LPC `d/` 下有 2596 个房间显式 `set("outdoors", "<zone>")`，EX 中仅 1 个房间
（liuxi 的 lianwuchang）带 `"outdoors"` flag。该 flag 影响：

- `look_view` 天空描述
- `season_event` 正午发病
- `recall` 的 `!outdoors` 门（回填前绝不可加，否则全服禁 recall）
- `rideto` 的 `outdoors=="gaochang"` 门

转换器没把 `set("outdoors", ...)` 写进 UCL，所以需要回填 `flags = ["outdoors"]`。

## 安全协议

1. dry-run 默认；`--apply` 才写盘
2. 写盘前把目标文件复制到 `tmp/backup-<时间戳>/`
3. 幂等：该房间块已有 `"outdoors"` flag 则跳过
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

LPC_ROOT = os.path.join('..', '..', 'mud', 'd')    # LPC 源码根目录（/c/files/git/mud/d）
EX_WORLD = os.path.join('..', 'data', 'world')     # EX UCL 目录（/c/files/git/wuxia_mud_ex/data/world）

# 匹配 LPC 中的 set("outdoors", "zone") 或 set("outdoors",'zone') 或 set("outdoors",zone)
OUTDOORS_RE = re.compile(r'set\(\s*"outdoors"\s*,\s*"([^"]+)"\s*\)')

# 匹配 UCL 房间块头：rooms "key" {
ROOM_HEADER = re.compile(r'^(\s*)rooms\s+"([A-Za-z0-9_]+)"\s*\{\s*$')

# 匹配 flags = [ ... ] 的起始行
FLAGS_START_RE = re.compile(r'^(\s*)flags\s*=\s*\[\s*$')
# 匹配单行 flags = ["a", "b"]
FLAGS_ONE_LINE_RE = re.compile(r'^(\s*)flags\s*=\s*\[\s*"([^"]*)"\s*\]\s*$')


def scan_lpc_rooms():
    """扫描 LPC d/ 目录，返回 {(zone, room_name): True}。"""
    rooms = {}
    if not os.path.isdir(LPC_ROOT):
        print('找不到 LPC 目录 %s（请在 scripts/ 目录下运行）' % LPC_ROOT)
        return rooms
    for zone_name in os.listdir(LPC_ROOT):
        zone_dir = os.path.join(LPC_ROOT, zone_name)
        if not os.path.isdir(zone_dir):
            continue
        for fname in os.listdir(zone_dir):
            if not fname.endswith('.c'):
                continue
            fpath = os.path.join(zone_dir, fname)
            try:
                with open(fpath, 'r', encoding='utf-8', errors='replace') as fh:
                    content = fh.read()
            except OSError:
                continue
            for m in OUTDOORS_RE.finditer(content):
                zone = m.group(1)
                room = fname[:-2]  # 去掉 .c
                rooms[(zone, room)] = True
    return rooms


def room_blocks(lines):
    """返回 {room_key: (indent, start_index, close_index)}。

    close_index 指向房间块的 `}` 行（不含）。indent 是块内成员行的缩进。
    """
    blocks = {}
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
        blocks[key] = (indent, i, j)  # j 是 `}` 行索引
        i = j + 1
    return blocks


def find_flags_array(lines, start, end):
    """在房间块内查找 flags 数组。

    返回 (flags_start_idx, flags_end_idx, indent, existing_items, is_multiline)
    其中 flags_start_idx 是 `flags = [` 行索引，flags_end_idx 是 `]` 行索引。
    若不存在 flags，返回 None。
    """
    for k in range(start, end):
        line = lines[k]
        m = FLAGS_ONE_LINE_RE.match(line)
        if m:
            indent = m.group(1)
            items_str = m.group(2)
            items = [s.strip() for s in items_str.split(',') if s.strip()] if items_str else []
            return (k, k, indent, items, False)
        m = FLAGS_START_RE.match(line)
        if m:
            indent = m.group(1)
            # 找匹配的 `]`
            depth = 1
            j = k + 1
            items = []
            while j < end and depth > 0:
                depth += lines[j].count('[') - lines[j].count(']')
                if depth == 0:
                    break
                # 收集数组内的字符串项
                item_m = re.match(r'^\s*"([^"]+)"\s*,?\s*$', lines[j])
                if item_m:
                    items.append(item_m.group(1))
                j += 1
            return (k, j, indent, items, True)
    return None


def has_outdoors_flag(lines, start, end):
    """检查房间块内是否已有 "outdoors" flag。"""
    for line in lines[start:end]:
        if '"outdoors"' in line:
            return True
    return False


def process_ucl_file(ucl_path, target_rooms):
    """处理一个 UCL 文件，为 target_rooms 中的房间加 outdoors flag。

    target_rooms: set of room keys（不含 .c 后缀）
    返回 (modified_count, skipped_count, missing_count)。
    """
    with open(ucl_path, 'r', encoding='utf-8') as fh:
        original = fh.read()

    lines = original.split('\n')
    blocks = room_blocks(lines)

    modified = []
    skipped = []
    missing = []

    for room_key in sorted(target_rooms):
        if room_key not in blocks:
            missing.append(room_key)
            continue
        indent, start, end = blocks[room_key]
        if has_outdoors_flag(lines, start, end):
            skipped.append(room_key)
            continue
        modified.append((room_key, indent, start, end))

    if not modified:
        return (0, len(skipped), len(missing))

    # 从后往前插，避免行号漂移
    for room_key, indent, start, end in sorted(modified, key=lambda item: -item[2]):
        flags_info = find_flags_array(lines, start, end)
        if flags_info is None:
            # 没有 flags 块：在闭合 `}` 前插入新的 flags 块
            insert = [
                indent + 'flags = [',
                indent + '  "outdoors"',
                indent + ']',
            ]
            lines[end:end] = insert
            print('  + %-20s 插入 flags = ["outdoors"]' % room_key)
        else:
            fstart, fend, findent, items, is_multiline = flags_info
            if 'outdoors' in items:
                skipped.append(room_key)
                continue
            if not is_multiline:
                # 单行 flags = ["a", "b"] → 改为多行
                if items:
                    new_items = items + ['outdoors']
                    item_lines = [findent + '  "' + item + '",' for item in new_items[:-1]]
                    item_lines.append(findent + '  "' + new_items[-1] + '"')
                    replace_lines = [
                        findent + 'flags = [',
                    ] + item_lines + [
                        findent + ']',
                    ]
                else:
                    replace_lines = [
                        findent + 'flags = [',
                        findent + '  "outdoors"',
                        findent + ']',
                    ]
                lines[fstart:fend + 1] = replace_lines
            else:
                # 多行：在 `]` 前插入 "outdoors"（最后一项，不加逗号）
                # 先确保原最后一项有逗号
                if fend > fstart:
                    prev_line = lines[fend - 1]
                    if not prev_line.rstrip().endswith(','):
                        lines[fend - 1] = prev_line.rstrip() + ','
                lines[fend:fend] = [findent + '  "outdoors"']
            print('  + %-20s 向现有 flags 数组追加 "outdoors"' % room_key)

    updated = '\n'.join(lines)
    return (len(modified), len(skipped), len(missing), updated)


def main():
    apply = '--apply' in sys.argv

    # 1. 扫描 LPC
    lpc_rooms = scan_lpc_rooms()
    print('LPC 中共有 %d 个带 set("outdoors") 的房间条目' % len(lpc_rooms))

    # 2. 按 zone 分组
    zones = {}
    for (zone, room) in lpc_rooms:
        zones.setdefault(zone, set()).add(room)

    print('涉及 %d 个 LPC zone' % len(zones))

    # 3. 逐个处理 EX UCL 文件
    total_modified = 0
    total_skipped = 0
    total_missing = 0
    processed_files = []

    for zone_name in sorted(zones):
        ucl_path = os.path.join(EX_WORLD, zone_name + '.ucl')
        if not os.path.exists(ucl_path):
            print('  跳过 zone %s：无对应 EX UCL 文件' % zone_name)
            total_missing += len(zones[zone_name])
            continue

        target_rooms = zones[zone_name]
        result = process_ucl_file(ucl_path, target_rooms)
        modified, skipped, missing = result[0], result[1], result[2]
        total_modified += modified
        total_skipped += skipped
        total_missing += missing

        if modified > 0:
            updated = result[3]
            processed_files.append((ucl_path, updated))
            print('  zone %s：新增 %d 个 outdoors，跳过 %d，缺失 %d' % (zone_name, modified, skipped, missing))
        else:
            print('  zone %s：无需改动（跳过 %d，缺失 %d）' % (zone_name, skipped, missing))

    print()
    print('总计：新增 %d 个 outdoors flag，跳过 %d，缺失（无对应房间）%d' % (total_modified, total_skipped, total_missing))

    if not apply:
        print('[dry-run] 将修改 %d 个 UCL 文件；加 --apply 写盘' % len(processed_files))
        return 0

    if not processed_files:
        print('✅ 所有目标房间都已带 outdoors flag，无需改动')
        return 0

    # 4. 备份 + 写盘
    backup_dir = os.path.join('tmp', 'backup-%s' % time.strftime('%Y%m%d-%H%M%S'))
    os.makedirs(backup_dir, exist_ok=True)
    for ucl_path, _ in processed_files:
        shutil.copy2(ucl_path, backup_dir)
    print('备份：%s' % backup_dir)

    # 5. 写盘 + 验证
    all_ok = True
    for ucl_path, updated in processed_files:
        with open(ucl_path, 'w', encoding='utf-8', newline='') as fh:
            fh.write(updated)
        validator = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'validate_ucl.py')
        result = subprocess.run(
            [sys.executable, validator, ucl_path],
            capture_output=True,
            text=True,
            encoding='utf-8',
        )
        output = result.stdout.strip() or result.stderr.strip()
        print(output)
        if result.returncode != 0:
            all_ok = False

    return 0 if all_ok else 1


if __name__ == '__main__':
    sys.exit(main())
