#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
P0 后续：NPC 属性剩余差异自动修复脚本。

从 scripts/tmp/lpc_ex_npc_compare_all.json 读取差异数据，自动修复
非 jiali/shen_type、非 random() 表达式的固定值差异。

处理类型：
1. characters 顶层属性缺失（str/int/con/dex/max_qi/max_jing/max_neili/age 等）→ 在 characters 块顶层添加
2. combat 块属性值不同（combat_exp/max_neili 等）→ 修正 combat 块中的值
3. skills 缺失（ex=MISSING）→ 添加到 skills 数组/块
4. 其他固定值差异（attitude/gender 等）→ 修正

每个修改的 UCL 文件先备份到 c:/files/git/bak/<uuid>/，再修改，
修改后运行 python scripts/validate_ucl.py <file> 验证语法。

用法:
  python scripts/tmp/p0_fix_remaining.py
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
    """在 characters 块内容中找到 combat = { ... } 子块，返回 (start, end, content)。"""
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
    return (brace_start := m.end() - 1, end, combat_content)


def has_key_in_block(block_content, key):
    pattern = re.compile(r'^\s*' + re.escape(key) + r'\s*=', re.MULTILINE)
    return pattern.search(block_content) is not None


def get_key_value(block_content, key):
    pattern = re.compile(r'^\s*' + re.escape(key) + r'\s*=\s*(-?\d+)', re.MULTILINE)
    m = pattern.search(block_content)
    if m:
        return int(m.group(1))
    return None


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
      'fix_top'    - 修正 characters 顶层 `field` 的值
      'fix_combat' - 修正 combat 块中 `field` 的值
      'add_skill'  - 添加技能到 skills 数组
    """
    result = find_char_block(content, char_id)
    if result is None:
        return None, f"找不到 characters \"{char_id}\" 块"

    brace_start, block_end, block_content = result

    # 按 fix_type 分组
    add_top = [f for f in fixes if f['fix_type'] == 'add_top']
    add_combat = [f for f in fixes if f['fix_type'] == 'add_combat']
    fix_top = [f for f in fixes if f['fix_type'] == 'fix_top']
    fix_combat = [f for f in fixes if f['fix_type'] == 'fix_combat']
    add_skill = [f for f in fixes if f['fix_type'] == 'add_skill']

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

    # 3. 修正顶层属性值
    for f in fix_top:
        field = f['field']
        val = f['lpc_val']
        pattern = re.compile(r'^(\s*' + re.escape(field) + r'\s*=\s*)-?\d+', re.MULTILINE)
        new_block, n = pattern.subn(rf'\g<1>{val}', new_block, count=1)
        if n > 0:
            changes.append(f"修正顶层 {field} = {val}")
        else:
            changes.append(f"顶层 {field} 未找到，无法修正")

    # 4. 修正 combat 块属性值
    combat_result = find_combat_block(new_block)
    for f in fix_combat:
        field = f['field']
        val = f['lpc_val']
        if not combat_result:
            changes.append(f"combat.{field}: 找不到 combat 块")
            continue
        c_start, c_end, c_content = combat_result
        pattern = re.compile(r'^(\s*' + re.escape(field) + r'\s*=\s*)-?\d+', re.MULTILINE)
        new_c, n = pattern.subn(rf'\g<1>{val}', c_content, count=1)
        if n > 0:
            # 替换 combat 块内容
            new_block = new_block[:c_start] + '{' + new_c + '}' + new_block[c_end + 1:]
            # 重新查找 combat 块（因为位置可能已变）
            combat_result = find_combat_block(new_block)
            changes.append(f"修正 combat.{field} = {val}")
        else:
            changes.append(f"combat.{field} 未找到，无法修正")

    # 5. 添加技能到 skills 数组或块
    for f in add_skill:
        field = f['field']  # "skill_name"
        val = f['lpc_val']  # level

        # 先尝试 skills 数组格式：[{ skill = "xxx" level = N }, ...]
        skills_arr_pattern = re.compile(r'skills\s*=\s*\[')
        sm = skills_arr_pattern.search(new_block)
        if sm:
            arr_start = sm.end() - 1  # '[' 位置
            depth = 1
            i = sm.end()
            while i < len(new_block) and depth > 0:
                if new_block[i] == '[':
                    depth += 1
                elif new_block[i] == ']':
                    depth -= 1
                i += 1
            arr_end = i - 1  # ']' 位置
            arr_content = new_block[sm.end():arr_end]

            new_block, inserted, msg = insert_skill_into_array(
                new_block, arr_start, arr_end, arr_content, field, val)
            changes.append(msg)
            continue

        # 尝试 skills 块格式：{ force = 220, dodge = 220, ... }
        skills_block_pattern = re.compile(r'skills\s*=\s*\{')
        sb = skills_block_pattern.search(new_block)
        if sb:
            b_start = sb.end() - 1  # '{' 位置
            depth = 1
            i = sb.end()
            while i < len(new_block) and depth > 0:
                if new_block[i] == '{':
                    depth += 1
                elif new_block[i] == '}':
                    depth -= 1
                i += 1
            b_end = i - 1  # '}' 位置
            b_content = new_block[sb.end():b_end]

            # 检查技能是否已存在
            skill_line_pattern = re.compile(r'^\s*' + re.escape(field) + r'\s*=\s*\d+', re.MULTILINE)
            if skill_line_pattern.search(b_content):
                changes.append(f"技能 {field} 已存在，跳过")
                continue

            # 在块末尾插入新技能（在 '}' 之前）
            new_line = f"      {field} = {val}\n"
            new_block = new_block[:b_end] + new_line + new_block[b_end:]
            changes.append(f"添加技能 {field} = {val} 到 skills 块")
            continue

        changes.append(f"技能 {field}: 找不到 skills 数组或块")

    # 替换原块内容
    new_block_with_braces = '{' + new_block + '}'
    new_content = content[:brace_start + 1] + new_block + content[block_end:]

    return new_content, changes


def is_random_expr(val_str):
    """判断值是否包含表达式（random()、算术运算、字段引用等）。UCL 无法表示表达式，需跳过。"""
    s = str(val_str).strip()
    # 单个标识符（如 age、combat_exp）是字段引用，UCL 无法表示
    if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', s):
        return True
    # 包含 random() 或 算术运算符
    return ('random' in s or 'rand' in s or '+' in s or '-' in s or '*' in s or '/' in s)


def insert_skill_into_array(new_block, arr_start, arr_end, arr_content, skill_name, level):
    """向 skills 数组插入新技能条目，避免 trailing comma。
    
    策略：在数组第一个条目前插入，避免尾随逗号问题。
    如果数组为空，直接在 '[' 和 ']' 之间插入。
    """
    # 检查技能是否已存在
    skill_entry_pattern = re.compile(r'\{ skill = "' + re.escape(skill_name) + r'"\s+level\s*=\s*\d+\s*\}', re.MULTILINE)
    if skill_entry_pattern.search(arr_content):
        return new_block, False, f"技能 {skill_name} 已存在，跳过"

    new_entry = f"{{ skill = \"{skill_name}\" level = {level} }}"
    
    # 检查数组内容是否为空（只有空白）
    if not arr_content.strip():
        # 空数组，直接在中间插入
        new_block = new_block[:arr_start + 1] + "\n      " + new_entry + "\n    " + new_block[arr_end:]
        return new_block, True, f"添加技能 {skill_name} = {level}"
    
    # 非空数组，在第一个条目前插入（不需要逗号，因为前面没有元素）
    # 找到第一个 '{' 的位置
    first_brace = arr_content.find('{')
    if first_brace >= 0:
        insert_pos = arr_start + 1 + first_brace  # 在数组内容开始处插入
        # 在新条目后加逗号和换行，分隔旧的第一个条目
        new_block = new_block[:insert_pos] + new_entry + ",\n      " + new_block[insert_pos:]
        return new_block, True, f"添加技能 {skill_name} = {level}"
    else:
        # 没有找到 '{'，在数组末尾插入（前面加逗号）
        new_block = new_block[:arr_end] + ",\n      " + new_entry + "\n    " + new_block[arr_end:]
        return new_block, True, f"添加技能 {skill_name} = {level}"


def main():
    with open(COMPARE_FILE, 'r', encoding='utf-8') as f:
        data = json.load(f)

    diffs = data.get('diff_details', [])

    # 收集所有非 jiali/shen_type、非 random 的差异
    # 按 (area, char_id) 分组
    pending = defaultdict(list)
    skipped_random = 0
    skipped_jiali_shen = 0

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
            if is_random_expr(lpc_val):
                skipped_random += 1
                continue
            pending[(area, cid)].append(diff)

    print(f"=== NPC 属性剩余差异自动修复 ===")
    print(f"跳过 jiali/shen_type: {skipped_jiali_shen} 处")
    print(f"跳过 random() 表达式: {skipped_random} 处")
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
                lpc_val = diff.get('lpc')
                ex_val = diff.get('ex')

                # 确定 fix_type
                if field.startswith('skill:'):
                    # 技能字段，无论缺失还是值不同，都尝试添加到 skills
                    skill_name = field[6:]  # 去掉 'skill:' 前缀
                    file_fixes[cid].append({
                        'field': skill_name,
                        'lpc_val': lpc_val,
                        'ex_val': ex_val,
                        'fix_type': 'add_skill'
                    })
                elif ex_val == 'MISSING' or ex_val == {} or ex_val is None:
                    # 属性缺失，需要添加
                    if field in TOP_LEVEL_ATTRS:
                        file_fixes[cid].append({
                            'field': field,
                            'lpc_val': lpc_val,
                            'ex_val': ex_val,
                            'fix_type': 'add_top'
                        })
                    elif field in COMBAT_ATTRS:
                        file_fixes[cid].append({
                            'field': field,
                            'lpc_val': lpc_val,
                            'ex_val': ex_val,
                            'fix_type': 'add_combat'
                        })
                    else:
                        file_fixes[cid].append({
                            'field': field,
                            'lpc_val': lpc_val,
                            'ex_val': ex_val,
                            'fix_type': 'add_top'
                        })
                elif ex_val != lpc_val:
                    # 值不同，需要修正
                    if field in TOP_LEVEL_ATTRS:
                        file_fixes[cid].append({
                            'field': field,
                            'lpc_val': lpc_val,
                            'ex_val': ex_val,
                            'fix_type': 'fix_top'
                        })
                    elif field in COMBAT_ATTRS:
                        file_fixes[cid].append({
                            'field': field,
                            'lpc_val': lpc_val,
                            'ex_val': ex_val,
                            'fix_type': 'fix_combat'
                        })
                    else:
                        file_fixes[cid].append({
                            'field': field,
                            'lpc_val': lpc_val,
                            'ex_val': ex_val,
                            'fix_type': 'fix_top'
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
            # 恢复备份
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