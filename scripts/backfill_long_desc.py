"""回填 LPC `set("long", ... @LONG ...)` 丢失的房间长描述到 EX UCL。

    python scripts/backfill_long_desc.py            # dry-run（默认）
    python scripts/backfill_long_desc.py --apply    # 写盘

## 缺口来源

LPC 转换器在 `set("long", COLOR @LONG` 后紧跟空行时会丢失整段 long 描述。

受影响区域（按审计 N4）：
- death.ucl：67/76 个房间长描述丢失
- register.ucl：6/7 个房间长描述丢失
- sky.ucl：6/6 个房间长描述丢失
- 共 104 个房间

样本：d/death/qiao1.c、d/death/baihuxue.c

## 安全协议

1. dry-run 默认；`--apply` 才写盘
2. 写盘前把目标文件复制到 `tmp/backup-<时间戳>/`
3. 幂等：description 已非空则跳过
4. 只增不改：替换 `description = ""` 为 `description = "<long>"`，不动其他行
5. 写盘后跑 `scripts/validate_ucl.py`

## 长描述提取

从 LPC `set("long", ...)` 中提取 `@LONG` 到 `LONG` 之间的内容，剥离 ANSI
颜色码（NOR/WHT/GRN/HIW/HIR/CYN/HIM/HIG/HIB/HIY/BLK/RED/YEL/BLU/MAG/CWHT 等）
和首尾空白，内部换行折叠为空格。
"""
import io
import os
import re
import shutil
import subprocess
import sys
import time

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding='utf-8', errors='replace')

LPC_ROOT = os.path.join('..', '..', 'mud', 'd')      # /c/files/git/mud/d
EX_WORLD = os.path.join('..', 'data', 'world')        # /c/files/git/wuxia_mud_ex/data/world

TARGET_ZONES = ['death', 'register', 'sky']

# 匹配 ANSI 颜色码，如 NOR, WHT, GRN, HIW, HIR, CYN, HIM, HIG, HIB, HIY, BLK, RED, YEL, BLU, MAG, CWHT
ANSI_RE = re.compile(r'\b(NOR|WHT|GRN|HIW|HIR|CYN|HIM|HIG|HIB|HIY|BLK|RED|YEL|BLU|MAG|CWHT|HIG|HIC|NOR)\b')

# 匹配 set("long", ...) 调用
LONG_CALL_RE = re.compile(r'set\(\s*"long"\s*,\s*(.*?)\)\s*;', re.DOTALL)

# 匹配 @LONG ... LONG  heredoc
HEREDOC_RE = re.compile(r'@LONG\s*\n(.*?)\n\s*LONG\b', re.DOTALL)

# 匹配 UCL 房间块
ROOM_HEADER = re.compile(r'^(\s*)rooms\s+"([A-Za-z0-9_-]+)"\s*\{\s*$')

# 匹配 description = ""
DESC_EMPTY_RE = re.compile(r'^(\s*)description\s*=\s*""\s*$')


def extract_long_desc(lpc_path):
    """从 LPC 文件中提取 long 描述文本。返回字符串，或 None 如果未找到。"""
    try:
        with open(lpc_path, 'r', encoding='utf-8', errors='replace') as fh:
            content = fh.read()
    except OSError:
        return None

    # 先找 set("long", ...) 调用
    m = LONG_CALL_RE.search(content)
    if not m:
        return None

    long_arg = m.group(1)

    # 检查是否使用 @LONG  heredoc
    hm = HEREDOC_RE.search(content)
    if not hm:
        # 非 heredoc，可能是 set("long", "plain text") —— 直接提取字符串
        sm = re.search(r'"([^"]*)"', long_arg)
        if sm:
            return sm.group(1).strip()
        return None

    # 提取 heredoc 内容
    raw = hm.group(1)

    # 剥离 ANSI 颜色码
    raw = ANSI_RE.sub('', raw)

    # 剥离剩余的 NOR ) ; 等尾巴（有时 LONG 后面紧跟 NOR );）
    raw = re.sub(r'\s*\)\s*;?\s*$', '', raw)

    # LPC 字符串中的 \\（转义反斜杠）在 UCL 中必须为单 \（双反斜杠会被 elias 拒绝）
    raw = raw.replace('\\\\', '\\')

    # 规范化空白：每行去首尾空格，删除空行，内部换行换为空格
    lines = []
    for line in raw.split('\n'):
        line = line.strip()
        if line:
            lines.append(line)
    text = ' '.join(lines)

    # 合并多个空格
    text = re.sub(r'\s+', ' ', text).strip()

    return text or None


def room_blocks(lines):
    """返回 {room_key: (indent, start_index, close_index)}。"""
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
        blocks[key] = (indent, i, j)
        i = j + 1
    return blocks


def process_ucl_file(ucl_path, target_rooms):
    """处理一个 UCL 文件，为 target_rooms 中 description 为空的房间填入 long 描述。

    target_rooms: dict {room_key: long_desc_text}
    返回 (modified_count, skipped_count, missing_count, updated_content_or_None)。
    """
    with open(ucl_path, 'r', encoding='utf-8') as fh:
        original = fh.read()

    lines = original.split('\n')
    blocks = room_blocks(lines)

    modified = []
    skipped = []
    missing = []

    for room_key, long_desc in target_rooms.items():
        if room_key not in blocks:
            missing.append(room_key)
            continue
        indent, start, end = blocks[room_key]
        # 检查 description 是否已非空
        already_has = False
        for k in range(start, end):
            if re.match(r'^\s*description\s*=\s*"[^"]*"\s*$', lines[k]):
                # description 存在，检查是否为空
                if '""' in lines[k]:
                    already_has = False  # 空描述，需要填
                else:
                    already_has = True   # 已有内容，跳过
                break
        if already_has:
            skipped.append(room_key)
            continue
        modified.append((room_key, indent, start, end, long_desc))

    if not modified:
        return (0, len(skipped), len(missing), None)

    # 从后往前替换，避免行号漂移
    for room_key, indent, start, end, long_desc in sorted(modified, key=lambda item: -item[2]):
        # 找到 description = "" 行并替换
        for k in range(start, end):
            m = DESC_EMPTY_RE.match(lines[k])
            if m:
                # 转义 UCL 字符串中的双引号和反斜杠
                escaped = long_desc.replace('\\', '\\\\').replace('"', '\\"')
                lines[k] = m.group(1) + 'description = "' + escaped + '"'
                print('  + %-20s 回填 long 描述（%d 字符）' % (room_key, len(long_desc)))
                break

    updated = '\n'.join(lines)
    return (len(modified), len(skipped), len(missing), updated)


def main():
    apply = '--apply' in sys.argv

    total_modified = 0
    total_skipped = 0
    total_missing = 0
    processed_files = []

    for zone in TARGET_ZONES:
        ucl_path = os.path.join(EX_WORLD, zone + '.ucl')
        if not os.path.exists(ucl_path):
            print('  跳过 zone %s：无对应 EX UCL 文件' % zone)
            continue

        # 读取 UCL，找出 description 为空的房间
        with open(ucl_path, 'r', encoding='utf-8') as fh:
            content = fh.read()

        blocks = room_blocks(content.split('\n'))
        empty_rooms = {}
        for room_key, (indent, start, end) in blocks.items():
            for k in range(start, end):
                if DESC_EMPTY_RE.match(content.split('\n')[k]):
                    empty_rooms[room_key] = None  # 占位，后面从 LPC 提取
                    break

        print('zone %s：%d 个房间 description 为空' % (zone, len(empty_rooms)))

        # 从 LPC 提取 long 描述（递归查找：源文件可能在区目录的子目录中，如 d/death/sky/sky6.c）
        target_rooms = {}
        # 预建 room_name -> lpc_path 索引（递归）
        lpc_index = {}
        for zd in TARGET_ZONES:
            zone_dir = os.path.join(LPC_ROOT, zd)
            if not os.path.isdir(zone_dir):
                continue
            for root, dirs, files in os.walk(zone_dir):
                for fname in files:
                    if fname.endswith('.c'):
                        name = fname[:-2]
                        # 顶层目录的房间文件优先，子目录（如 obj/）的同名文件不覆盖
                        if name not in lpc_index:
                            lpc_index[name] = os.path.join(root, fname)

        for room_key in empty_rooms:
            lpc_path = lpc_index.get(room_key)
            long_desc = extract_long_desc(lpc_path) if lpc_path else None
            if long_desc:
                target_rooms[room_key] = long_desc
            else:
                print('  ⚠ %-20s LPC 中未找到 long 描述' % room_key)

        # 处理 UCL 文件
        result = process_ucl_file(ucl_path, target_rooms)
        modified, skipped, missing_cnt = result[0], result[1], result[2]
        total_modified += modified
        total_skipped += skipped
        total_missing += missing_cnt

        if modified > 0:
            updated = result[3]
            processed_files.append((ucl_path, updated))
            print('  zone %s：新增 %d 个 long 描述，跳过 %d，缺失 LPC 源 %d' % (zone, modified, skipped, missing_cnt))
        else:
            print('  zone %s：无需改动（跳过 %d，缺失 %d）' % (zone, skipped, missing_cnt))

    print()
    print('总计：新增 %d 个 long 描述，跳过 %d，LPC 源缺失 %d' % (total_modified, total_skipped, total_missing))

    if not apply:
        print('[dry-run] 将修改 %d 个 UCL 文件；加 --apply 写盘' % len(processed_files))
        return 0

    if not processed_files:
        print('✅ 所有目标房间都已有 long 描述，无需改动')
        return 0

    # 备份 + 写盘
    backup_dir = os.path.join('tmp', 'backup-%s' % time.strftime('%Y%m%d-%H%M%S'))
    os.makedirs(backup_dir, exist_ok=True)
    for ucl_path, _ in processed_files:
        shutil.copy2(ucl_path, backup_dir)
    print('备份：%s' % backup_dir)

    # 写盘 + 验证
    all_ok = True
    validator = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'validate_ucl.py')
    for ucl_path, updated in processed_files:
        with open(ucl_path, 'w', encoding='utf-8', newline='') as fh:
            fh.write(updated)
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
