"""回填户外房间 `outdoors` 标记（LPC `set("outdoors", ...)`）。

    python scripts/backfill_outdoors_flag.py            # dry-run（默认）
    python scripts/backfill_outdoors_flag.py --apply    # 写盘

## 缺口来源

LPC `d/` 下有 2596 个房间显式 `set("outdoors", <zone>)`，EX 中部分房间漏掉了
`flags = ["outdoors"]`。该 flag 影响：

- `look_view` 户外天象注入（`"outdoors" in flags`）
- `season_event` 正午发病（snapshot `attrs["outdoors"]`，源自 `flags`）
- `recall` 的 `!outdoors` 第一道门（`Room.flag?(room_id, "outdoors")`）
- `rideto` 高昌 `outdoors == "gaochang"` 门（`Room.flag?(room_id, "outdoors")`）

数据源：`data/map/outdoors_by_room.json`（由 LPC `set("outdoors")` 转换而来，
2596 条，含 12 条 OUTDOULTS 伪区条目不入 UCL）。

## 安全协议

1. dry-run 默认；`--apply` 才写盘
2. 写盘前把每个目标文件复制到 `tmp/backup-<时间戳>/`
3. 幂等：该房间块已有 `"outdoors"` flag 则跳过
4. 只增不改：新 `flags` 块插在房间块闭合 `}` 之前；已有 `flags` 数组则在
   `]` 前追加 `"outdoors"`（补足前一项逗号）
5. 写盘后逐文件跑 `scripts/validate_ucl.py`
6. UCL 只写 LF、UTF-8，无 BOM

"""
import io
import json
import os
import re
import shutil
import subprocess
import sys
import time
from collections import Counter

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(SCRIPT_DIR)
OUTDOORS_JSON = os.path.join(REPO_ROOT, 'data', 'map', 'outdoors_by_room.json')
UCL_GLOB = os.path.join(REPO_ROOT, 'data', 'world', '*.ucl')

ROOM_HEADER = re.compile(r'^(\s*)rooms\s+"([A-Za-z0-9_-]+)"\s*\{\s*$')


def load_outdoor_keys():
    """从 outdoors_by_room.json 加载所有户外房间 key（不含 zone: 前缀）。

    排除 `room:` 开头的 OUTDOULTS 伪区条目（无对应 UCL 文件）。
    """
    with open(OUTDOORS_JSON, 'r', encoding='utf-8') as handle:
        data = json.load(handle)
    keys = set()
    for rid in data:
        if rid.startswith('room:'):
            continue
        parts = rid.split(':', 1)
        keys.add(parts[1] if len(parts) == 2 else parts[0])
    return keys


def room_blocks(lines):
    """返回 {room_key: (indent, start_index, close_index)}。

    close_index 指向房间块的 `}` 行。用逐行 {/} 计数（同
    backfill_gaochang_maze_flag.py），项目 UCL 描述文本中未出现字符串内
    花括号的情况，经 validate_ucl.py 校验后即可确认安全。
    """
    blocks = {}
    i = 0
    while i < len(lines):
        match = ROOM_HEADER.match(lines[i])
        if not match:
            i += 1
            continue
        key = match.group(2)
        indent = match.group(1)
        depth = 1
        j = i + 1
        while j < len(lines) and depth > 0:
            depth += lines[j].count('{') - lines[j].count('}')
            if depth == 0:
                break
            j += 1
        if depth == 0:
            blocks[key] = (indent, i, j)
        i = j + 1
    return blocks


def has_outdoors_flag(lines, start, end):
    for line in lines[start:end + 1]:
        if '"outdoors"' in line:
            return True
    return False


def find_flags_array(lines, start, end):
    """在房间块内查找 flags 数组。

    返回 (flags_start_idx, flags_close_idx, indent, existing_items, is_multiline)
    或 None。
    """
    for k in range(start, end):
        line = lines[k]
        # 单行：flags = ["a", "b"]
        m = re.match(r'^(\s*)flags\s*=\s*\[\s*"([^"]*)"\s*\]\s*$', line)
        if m:
            indent = m.group(1)
            items_str = m.group(2)
            items = [s.strip() for s in items_str.split(',') if s.strip()] if items_str else []
            return (k, k, indent, items, False)
        # 多行：flags = [
        m = re.match(r'^(\s*)flags\s*=\s*\[\s*$', line)
        if m:
            indent = m.group(1)
            depth = 1
            j = k + 1
            items = []
            while j < end and depth > 0:
                depth += lines[j].count('[') - lines[j].count(']')
                if depth == 0:
                    break
                item_m = re.match(r'^\s*"([^"]+)"\s*,?\s*$', lines[j])
                if item_m:
                    items.append(item_m.group(1))
                j += 1
            return (k, j, indent, items, True)
    return None


def main():
    apply = '--apply' in sys.argv
    outdoor_keys = load_outdoor_keys()
    print(f'户外房间 key 总数（来自 outdoors_by_room.json）：{len(outdoor_keys)}')

    ucl_files = sorted(__import__('glob').glob(UCL_GLOB))
    print(f'UCL 文件数：{len(ucl_files)}')

    # 预解析所有文件的 room_blocks
    blocks_cache = {}
    ucl_room_keys = set()
    for ucl_file in ucl_files:
        with open(ucl_file, 'r', encoding='utf-8', newline='') as handle:
            lines = handle.read().split('\n')
        blocks_cache[ucl_file] = room_blocks(lines)
        ucl_room_keys.update(blocks_cache[ucl_file].keys())

    # 哪些 outdoor key 在 UCL 中找不到
    not_found = outdoor_keys - ucl_room_keys
    print(f'户外房间 key 在 UCL 中找不到：{len(not_found)}（这些 zone 未移植，无需处理）')

    all_missing = []  # (zone, key, ucl_file, indent, end)
    all_already = 0
    all_found = 0
    changed_files = []  # (ucl_file, [(zone, key, indent, end)], lines)

    for ucl_file in ucl_files:
        zone = os.path.splitext(os.path.basename(ucl_file))[0]
        blocks = blocks_cache[ucl_file]
        with open(ucl_file, 'r', encoding='utf-8', newline='') as handle:
            lines = handle.read().split('\n')

        file_missing = []
        file_already = 0
        file_found = 0

        for key in outdoor_keys:
            if key not in blocks:
                continue
            file_found += 1
            all_found += 1
            indent, start, end = blocks[key]
            if has_outdoors_flag(lines, start, end):
                file_already += 1
                all_already += 1
                continue
            file_missing.append((zone, key, indent, end))
            all_missing.append((zone, key, ucl_file, indent, end))

        if file_missing:
            changed_files.append((ucl_file, file_missing, lines))
            print(f'  {ucl_file}: {len(file_missing)} 个房间缺 outdoors flag')

    print(f'\n在 UCL 中找到的户外房间：{all_found}')
    print(f'已有 outdoors flag：{all_already}')
    print(f'缺 outdoors flag：{len(all_missing)}，涉及 {len(changed_files)} 个文件')

    if not all_missing:
        print('\n✅ 所有户外房间都已带 outdoors flag，无需改动')
        return 0

    # 显示缺失清单（前 30）
    print('\n缺失清单（前 30 条）：')
    for zone, key, _, _, _ in all_missing[:30]:
        print(f'  {zone}:{key}')

    if not apply:
        print(f'\n[dry-run] 将新增 {len(all_missing)} 个房间的 outdoors flag，涉及 '
              f'{len(changed_files)} 个文件；加 --apply 写盘')
        return 0

    # ---------- 写盘 ----------
    timestamp = time.strftime('%Y%m%d-%H%M%S')
    backup_dir = os.path.join(REPO_ROOT, 'tmp', 'backup-%s' % timestamp)
    os.makedirs(backup_dir, exist_ok=True)

    total_inserted = 0
    for ucl_file, file_missing, lines in changed_files:
        shutil.copy2(ucl_file, backup_dir)
        blocks = blocks_cache[ucl_file]
        # 按 close_index 降序，从后往前插，避免行号漂移
        targets = sorted(file_missing, key=lambda item: -item[3])
        for zone, key, indent, end in targets:
            start = blocks[key][1]
            flags_info = find_flags_array(lines, start, end)
            if flags_info is None:
                # 没有 flags 块：在闭合 `}` 前插入新的 flags 块
                insert = [
                    indent + 'flags = [',
                    indent + '  "outdoors"',
                    indent + ']',
                ]
                lines[end:end] = insert
                total_inserted += 3
            else:
                fstart, fend, findent, items, is_multiline = flags_info
                if 'outdoors' in items:
                    continue
                if not is_multiline:
                    # 单行 flags = ["a", "b"] → 展开为多行，追加 outdoors
                    if items:
                        new_items = items + ['outdoors']
                        item_lines = [findent + '  "' + item + '",' for item in new_items[:-1]]
                        item_lines.append(findent + '  "' + new_items[-1] + '"')
                        replace_lines = [findent + 'flags = ['] + item_lines + [findent + ']']
                    else:
                        replace_lines = [findent + 'flags = [',
                                         findent + '  "outdoors"',
                                         findent + ']']
                    lines[fstart:fend + 1] = replace_lines
                    total_inserted += len(replace_lines) - 1
                else:
                    # 多行：在 `]` 前插入 "outdoors"（补足前一项逗号）
                    if fend > fstart:
                        prev_line = lines[fend - 1]
                        if not prev_line.rstrip().endswith(','):
                            lines[fend - 1] = prev_line.rstrip() + ','
                    lines[fend:fend] = [findent + '  "outdoors"']
                    total_inserted += 1

        updated = '\n'.join(lines)
        with open(ucl_file, 'w', encoding='utf-8', newline='') as handle:
            handle.write(updated)

    print(f'\n备份：{backup_dir}')
    print(f'共插入 {total_inserted} 行，涉及 {len(changed_files)} 个文件')

    # 逐文件验证
    all_ok = True
    for ucl_file, _, _ in changed_files:
        validator = os.path.join(SCRIPT_DIR, 'validate_ucl.py')
        result = subprocess.run(
            [sys.executable, validator, ucl_file],
            capture_output=True, text=True, encoding='utf-8',
        )
        output = result.stdout.strip() or result.stderr.strip()
        status = '✅ 通过' if result.returncode == 0 else '❌ 失败'
        print(f'  {status} validate_ucl.py {ucl_file}')
        if output:
            print(f'    {output}')
        if result.returncode != 0:
            all_ok = False

    return 0 if all_ok else 1


if __name__ == '__main__':
    sys.exit(main())
