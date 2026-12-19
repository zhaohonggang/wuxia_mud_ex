#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
P0 后续：NPC 属性 random() 表达式自动修复脚本（取基准值静态化）。

从 scripts/tmp/lpc_ex_npc_compare_all.json 读取差异数据，
对 LPC 值为 `base + random(N)` 或 `random(N)` 的表达式，取 base 值
作为 UCL 中的静态整数。UCL 无法表示随机表达式，取 base 值是
「ex ≥ lpc」的最小保真下限。

处理规则：
- `base + random(N)` → 取 base
- `random(N)`         → 取 0
- 字段引用（如 age = age）→ 跳过（UCL 无法表示）
- jiali/shen_type     → 跳过（已由 P0 系统性补齐处理）

每个修改的 UCL 文件先备份到 c:/files/git/bak/<uuid>/，再修改，
修改后运行 python scripts/validate_ucl.py <file> 验证语法。

用法:
  python scripts/tmp/p0_fix_random.py
"""
import json
import os
import re
import shutil
import subprocess
import sys
import uuid
from collections import defaultdict

UCL_DIR = r'C:\files\git\wuxia_mud_ex\data\world'
COMPARE_FILE = r'C:\files\git\wuxia_mud_ex\scripts\tmp\lpc_ex_npc_compare_all.json'
BAK_ROOT = r'c:\files\git\bak'

# 可在 characters 顶层直接写入的标量属性
TOP_LEVEL_ATTRS = {'str', 'int', 'con', 'dex', 'max_qi', 'max_jing', 'max_neili', 'age', 'gender', 'attitude'}

# 可在 combat 块中写入的标量属性
COMBAT_ATTRS = {'combat_exp', 'max_qi', 'max_jing', 'max_neili', 'str', 'int', 'con', 'dex', 'jiali', 'attitude'}


def extract_base_value(lpc_val):
    """
    从 random() 表达式中提取基准值。
    - '10 + random(10' -> 10
    - 'random(10'       -> 0
    - 其他非数字表达式 -> None（跳过）
    """
    s = str(lpc_val).strip()
    # base + random(N)
    m = re.match(r'^(\d+)\s*\+\s*random\(', s)
    if m:
        return int(m.group(1))
    # random(N)
    if re.match(r'^random\(', s):
        return 0
    return None


def find_char_block(content, char_id):
    """找到 characters "<char_id>" { ... } 块，返回 (brace_start, block_end, block_content)。"""
    pattern = re.compile(r'\bcharacters\s+"' + re.escape(char_id) + r'"\s*\{')
    m = pattern.search(content)
    if not m:
        return None
    brace_start = m.end() - 1
    start = m.end()
    depth = 1
    i = start
    while i < len(content) and depth > 0:
        if content[i] == '{':
            depth += 1
        elif content[i] == '}':
            depth -= 1
        i += 1
    if depth != 0:
        return None
    end = i - 1
    block_content = content[start:end]
    return (brace_start, end, block_content)


def find_combat_block(block_content):
    """在 characters 块内容中找到 combat = { ... } 子块，返回 (c_start, c_end, c_content)。"""
    pattern = re.compile(r'combat\s*=\s*\{')
    m = pattern.search(block_content)
    if not m:
        return None
    start = m.end()
    depth = 1
    i = start
    while i < len(block_content) and depth > 0:
        if block_content[i] == '{':
            depth += 1
        elif block_content[i] == '}':
            depth -= 1
        i += 1
    if depth != 0:
        return None
    end = i - 1
    combat_content = block_content[start:end]
    return (m.end() - 1, end, combat_content)


def has_key_in_block(block_content, key):
    pattern = re.compile(r'^\s*' + re.escape(key) + r'\s*=', re.MULTILINE)
    return pattern.search(block_content) is not None


def backup_file(filepath):
    bak_dir = os.path.join(BAK_ROOT, uuid.uuid4().hex[:8])
    os.makedirs(bak_dir, exist_ok=True)
    fname = os.path.basename(filepath)
    shutil.copy2(filepath, os.path.join(bak_dir, fname))
    return bak_dir


def validate_ucl(filepath):
    result = subprocess.run(
        [sys.executable, 'scripts/validate_ucl.py', filepath],
        capture_output=True, text=True, cwd=r'C:\files\git\wuxia_mud_ex'
    )
    return (result.returncode == 0, result.stdout + result.stderr)


def apply_fixes(content, char_id, fixes):
    """
    fixes: 列表，每个元素是 dict：
      {'field': str, 'lpc_val': any, 'ex_val': any, 'fix_type': str}
    fix_type:
      'add_top'    - 在 characters 顶层添加 `field = lpc_val`
      'add_combat' - 在 combat 块中添加 `field = lpc_val`
    """
    result = find_char_block(content, char_id)
    if result is None:
        return None, f"找不到 characters \"{char_id}\" 块"

    brace_start, block_end, block_content = result

    add_top = [f for f in fixes if f['fix_type'] == 'add_top']
    add_combat = [f for f in fixes if f['fix_type'] == 'add_combat']

    new_block = block_content
    changes = []

    # 1. 添加顶层属性（在块开头插入）
    for f in add_top:
        field = f['field']
        val = f['lpc_val']
        if has_key_in_block(new_block, field):
            changes.append(f"{field} 已存在，跳过")
            continue
        insert_pos = 0
        while insert_pos < len(new_block) and new_block[insert_pos] in ' \t\n\r':
            insert_pos += 1
        line = f"  {field} = {val}\n"
        new_block = new_block[:insert_pos] + line + new_block[insert_pos:]
        changes.append(f"添加顶层 {field} = {val}")

    # 2. 添加 combat 块属性
    combat_result = find_combat_block(new_block)
    if add_combat and not combat_result:
        return None, f"找不到 combat 块，无法添加 {', '.join(f['field'] for f in add_combat)}"

    for f in add_combat:
        field = f['field']
        val = f['lpc_val']
        c_start, c_end, c_content = combat_result
        if has_key_in_block(c_content, field):
            changes.append(f"combat.{field} 已存在，跳过")
            continue
        line = f"      {field} = {val}\n"
        new_block = new_block[:c_end] + line + new_block[c_end:]
        changes.append(f"添加 combat.{field} = {val}")

    # 替换原块内容
    new_content = content[:brace_start + 1] + new_block + content[block_end:]

    return new_content, changes


def main():
    with open(COMPARE_FILE, 'r', encoding='utf-8') as f:
        data = json.load(f)

    diffs = data.get('diff_details', [])

    # 收集 random() 表达式差异
    pending = defaultdict(list)
    skipped_jiali_shen = 0
    skipped_non_random = 0
    skipped_field_ref = 0
    extracted = 0

    for d in diffs:
        area = d['area']
        cid = d['id']
        for diff in d['diffs']:
            field = diff['field']
            if field in ('jiali', 'shen_type'):
                skipped_jiali_shen += 1
                continue
            lpc_val = diff.get('lpc')
            ex_val = diff.get('ex')
            s = str(lpc_val).strip()
            # 字段引用（单个标识符，如 age）
            if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', s):
                skipped_field_ref += 1
                continue
            # 非 random 表达式（已由 p0_fix_remaining.py 处理）
            if 'random' not in s.lower() and 'rand' not in s.lower():
                skipped_non_random += 1
                continue
            # 提取 base 值
            base = extract_base_value(s)
            if base is None:
                skipped_field_ref += 1
                continue
            pending[(area, cid)].append({
                'field': field,
                'lpc_val': base,
                'ex_val': ex_val,
            })
            extracted += 1

    print(f"=== NPC random() 表达式自动修复（取基准值）===")
    print(f"跳过 jiali/shen_type: {skipped_jiali_shen} 处")
    print(f"跳过非 random 表达式: {skipped_non_random} 处")
    print(f"跳过字段引用: {skipped_field_ref} 处")
    print(f"提取 base 值待修复: {extracted} 处")
    print(f"待修复条目: {len(pending)} 个 (area, cid)")
    print()

    total_fixes = sum(len(v) for v in pending.values())
    print(f"总修复点: {total_fixes} 处")
    print()

    files_to_modify = sorted(set(area for area, _ in pending.keys()))
    print(f"涉及 UCL 文件: {len(files_to_modify)} 个")
    print()

    bak_dirs = []
    success_files = []
    fail_files = []
    total_fixed = 0

    for area in files_to_modify:
        ucl_path = f"{UCL_DIR}/{area}.ucl"
        if not os.path.exists(ucl_path):
            print(f"  [SKIP] {area}.ucl: 文件不存在")
            fail_files.append((area, "文件不存在"))
            continue

        # 收集该文件的所有修复
        file_fixes = defaultdict(list)
        for (a, cid), diffs_list in pending.items():
            if a != area:
                continue
            for diff in diffs_list:
                field = diff['field']
                lpc_val = diff['lpc_val']
                ex_val = diff['ex_val']

                if field in TOP_LEVEL_ATTRS:
                    fix_type = 'add_top'
                elif field in COMBAT_ATTRS:
                    fix_type = 'add_combat'
                else:
                    fix_type = 'add_top'

                file_fixes[cid].append({
                    'field': field,
                    'lpc_val': lpc_val,
                    'ex_val': ex_val,
                    'fix_type': fix_type,
                })

        if not file_fixes:
            continue

        # 备份
        bak_dir = backup_file(ucl_path)
        bak_dirs.append(bak_dir)

        with open(ucl_path, 'r', encoding='utf-8', newline='') as f:
            content = f.read()

        # 应用所有修复
        new_content = content
        all_changes = []
        for cid, fixes in file_fixes.items():
            result = apply_fixes(new_content, cid, fixes)
            if result[0] is None:
                print(f"  [FAIL] {area}.ucl / {cid}: {result[1]}")
                fail_files.append((f"{area}/{cid}", result[1]))
                continue
            new_content = result[0]
            all_changes.extend(result[1])

        # 写回文件
        with open(ucl_path, 'w', encoding='utf-8', newline='') as f:
            f.write(new_content)

        # 验证
        ok, output = validate_ucl(ucl_path)
        if ok:
            fix_count = len(file_fixes)
            total_fixed += fix_count
            print(f"  [OK] {area}.ucl: {fix_count} 个角色修复，验证通过")
            for ch in all_changes:
                print(f"    - {ch}")
            success_files.append(area)
        else:
            print(f"  [VALIDATE FAIL] {area}.ucl: {output.strip()}")
            shutil.copy2(os.path.join(bak_dir, os.path.basename(ucl_path)), ucl_path)
            fail_files.append((area, "验证失败，已恢复备份"))

    print()
    print(f"=== 结果 ===")
    print(f"成功: {len(success_files)} 个文件，{total_fixed} 个角色修复")
    print(f"失败: {len(fail_files)} 个条目")
    for item, err in fail_files:
        print(f"  [FAIL] {item}: {err}")
    print()
    print(f"备份目录: {len(bak_dirs)} 个（在 c:/files/git/bak/ 下）")


if __name__ == '__main__':
    main()
