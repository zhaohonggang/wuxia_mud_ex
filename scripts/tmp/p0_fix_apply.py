#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
P0 NPC 属性系统性补齐脚本（实际执行版）。
从 scripts/tmp/p0_fix_plan.json 读取修复计划，对 data/world/<area>.ucl
中的 characters 块进行如下修改：
  1. 在 combat = { ... } 块中添加 jiali = <N>（如缺失）
  2. 在 characters 顶层添加/修正 shen_type = <N>（如缺失或值不对）

每个修改的 UCL 文件会先备份到 c:/files/git/bak/<uuid>/，然后再修改，
修改后运行 python scripts/validate_ucl.py <file> 验证语法。

用法:
  python scripts/tmp/p0_fix_apply.py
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
PLAN_FILE = r'C:\files\git\wuxia_mud_ex\scripts\tmp\p0_fix_plan.json'
BAK_ROOT = r'c:\files\git\bak'


def find_char_block(content, char_id):
    """找到 characters "<char_id>" { ... } 块，返回 (start, end, block_content)。"""
    pattern = re.compile(r'\bcharacters\s+"' + re.escape(char_id) + r'"\s*\{')
    m = pattern.search(content)
    if not m:
        return None
    brace_start = m.end() - 1  # '{' 的位置
    start = m.end()  # '{' 之后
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
    end = i - 1  # '}' 的位置
    block_content = content[start:end]
    return (brace_start, end, block_content)  # brace_start 是 '{' 的位置


def find_combat_block(block_content):
    """在 characters 块内容中找到 combat = { ... } 子块，返回 (start, end, content)。"""
    pattern = re.compile(r'combat\s*=\s*\{')
    m = pattern.search(block_content)
    if not m:
        return None
    brace_start = m.end() - 1  # '{' 的位置（相对于 block_content）
    start = m.end()  # '{' 之后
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
    end = i - 1  # '}' 的位置
    combat_content = block_content[start:end]
    return (brace_start, end, combat_content)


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
    """将文件备份到 c:/files/git/bak/<uuid8>/，返回备份目录。"""
    bak_dir = os.path.join(BAK_ROOT, uuid.uuid4().hex[:8])
    os.makedirs(bak_dir, exist_ok=True)
    fname = os.path.basename(filepath)
    shutil.copy2(filepath, os.path.join(bak_dir, fname))
    return bak_dir


def validate_ucl(filepath):
    """运行 python scripts/validate_ucl.py <file>，返回 (ok, output)。"""
    result = subprocess.run(
        [sys.executable, 'scripts/validate_ucl.py', filepath],
        capture_output=True, text=True, cwd=r'C:\files\git\wuxia_mud_ex'
    )
    return (result.returncode == 0, result.stdout + result.stderr)


def apply_fixes(content, area, char_fixes):
    """
    对单个 UCL 文件内容应用所有修改。
    返回 (new_content, changes_desc) 或 (None, error_msg)。
    """
    # 按 char_id 分组处理，从后往前替换以避免偏移量问题
    # 先找到所有 characters 块的位置
    char_blocks = []
    for cid in char_fixes:
        result = find_char_block(content, cid)
        if result is None:
            return None, f"找不到 characters \"{cid}\" 块"
        brace_start, block_end, block_content = result
        char_blocks.append((cid, brace_start, block_end, block_content, char_fixes[cid]))

    # 按 brace_start 降序排序，从后往前替换
    char_blocks.sort(key=lambda x: x[1], reverse=True)

    new_content = content
    changes = []

    for cid, brace_start, block_end, block_content, fixes in char_blocks:
        need_shen = 'shen_type' in fixes
        need_jiali = 'jiali' in fixes

        shen_target = fixes.get('shen_type')
        jiali_target = fixes.get('jiali')

        # 检查当前状态
        shen_exists = has_key_in_block(block_content, 'shen_type')
        shen_current = get_key_value(block_content, 'shen_type') if shen_exists else None

        combat_result = find_combat_block(block_content)
        jiali_exists = False
        jiali_current = None
        if combat_result:
            c_start, c_end, c_content = combat_result
            jiali_exists = has_key_in_block(c_content, 'jiali')
            jiali_current = get_key_value(c_content, 'jiali') if jiali_exists else None

        # 构建新的块内容
        new_block = block_content

        # 1. 添加/修正 shen_type
        if need_shen and (not shen_exists or shen_current != shen_target):
            if shen_exists:
                # 替换现有行
                pattern = re.compile(r'^\s*shen_type\s*=\s*-?\d+', re.MULTILINE)
                new_block = pattern.sub(f"  shen_type = {shen_target}", new_block, count=1)
                changes.append(f"修正 shen_type: {shen_current} -> {shen_target}")
            else:
                # 在块开头插入（第一个非空字符后）
                insert_pos = 0
                while insert_pos < len(new_block) and new_block[insert_pos] in ' \t\n\r':
                    insert_pos += 1
                shen_line = f"  shen_type = {shen_target}\n"
                new_block = new_block[:insert_pos] + shen_line + new_block[insert_pos:]
                changes.append(f"添加 shen_type = {shen_target}")

        # 2. 添加 jiali：在 combat 块的 '}' 之前插入
        if need_jiali:
            if not combat_result:
                return None, f"找不到 combat 块，无法添加 jiali = {jiali_target}"
            if jiali_exists:
                if jiali_current != jiali_target:
                    # 需要替换现有的 jiali 行
                    pattern = re.compile(r'^\s*jiali\s*=\s*-?\d+', re.MULTILINE)
                    new_block = pattern.sub(f"    jiali = {jiali_target}", new_block, count=1)
                    changes.append(f"修正 jiali: {jiali_current} -> {jiali_target}")
                else:
                    changes.append(f"jiali 已正确")
            else:
                c_start, c_end, c_content = combat_result
                # 在 c_end（'}' 之前）插入 jiali 行
                # c_end 是相对于 block_content 的位置，但在 new_block 中可能已偏移
                # 重新在 new_block 中找到 combat 块
                combat_pattern = re.compile(r'combat\s*=\s*\{')
                cm = combat_pattern.search(new_block)
                if cm:
                    c_brace_start = cm.end() - 1
                    c_depth = 1
                    ci = cm.end()
                    while ci < len(new_block) and c_depth > 0:
                        if new_block[ci] == '{':
                            c_depth += 1
                        elif new_block[ci] == '}':
                            c_depth -= 1
                        ci += 1
                    c_close = ci - 1  # '}' 位置
                    jiali_line = f"    jiali = {jiali_target}\n"
                    new_block = new_block[:c_close] + jiali_line + new_block[c_close:]
                    changes.append(f"添加 jiali = {jiali_target}")

        # 替换原文件中的块内容
        # block_end 是原 content 中 '}' 的位置，brace_start 是 '{' 的位置
        # 新块内容从 brace_start+1 到 block_end-1
        new_block_with_braces = '{' + new_block + '}'
        new_content = new_content[:brace_start + 1] + new_block + new_content[block_end:]

    return new_content, changes


def main():
    with open(PLAN_FILE, 'r', encoding='utf-8') as f:
        plan = json.load(f)

    jiali_plan = plan.get('jiali', {})
    shen_plan = plan.get('shen_type', {})

    total_jiali = sum(len(v) for v in jiali_plan.values())
    total_shen = sum(len(v) for v in shen_plan.values())
    print(f"=== P0 NPC 属性补齐（实际执行）===")
    print(f"jiali 补齐: {total_jiali} 处，shen_type 补齐: {total_shen} 处")
    print()

    files_to_modify = sorted(set(jiali_plan.keys()) | set(shen_plan.keys()))
    print(f"涉及 UCL 文件: {len(files_to_modify)} 个")
    print()

    bak_dirs = []
    success_files = []
    fail_files = []
    total_changes = 0

    for area in files_to_modify:
        ucl_path = f"{UCL_DIR}/{area}.ucl"
        if not os.path.exists(ucl_path):
            print(f"  [SKIP] {area}.ucl: 文件不存在")
            fail_files.append((area, "文件不存在"))
            continue

        # 备份
        bak_dir = backup_file(ucl_path)
        bak_dirs.append(bak_dir)

        with open(ucl_path, 'r', encoding='utf-8', newline='') as f:
            content = f.read()

        # 收集该文件的所有修复
        char_fixes = {}
        for cid, val in jiali_plan.get(area, []):
            char_fixes.setdefault(cid, {})['jiali'] = val
        for cid, val in shen_plan.get(area, []):
            char_fixes.setdefault(cid, {})['shen_type'] = val

        new_content, result = apply_fixes(content, area, char_fixes)
        if new_content is None:
            print(f"  [FAIL] {area}.ucl: {result}")
            fail_files.append((area, result))
            continue

        # 写回文件
        with open(ucl_path, 'w', encoding='utf-8', newline='') as f:
            f.write(new_content)

        # 验证
        ok, output = validate_ucl(ucl_path)
        if ok:
            change_count = len(char_fixes)
            total_changes += change_count
            print(f"  [OK] {area}.ucl: {change_count} 个角色修改，验证通过")
            success_files.append(area)
        else:
            print(f"  [VALIDATE FAIL] {area}.ucl: {output.strip()}")
            # 恢复备份
            shutil.copy2(os.path.join(bak_dir, os.path.basename(ucl_path)), ucl_path)
            fail_files.append((area, "验证失败，已恢复备份"))

    print()
    print(f"=== 结果 ===")
    print(f"成功: {len(success_files)} 个文件，{total_changes} 个角色修改")
    print(f"失败: {len(fail_files)} 个文件")
    for area, err in fail_files:
        print(f"  [FAIL] {area}: {err}")
    print()
    print(f"备份目录: {len(bak_dirs)} 个（在 c:/files/git/bak/ 下）")


if __name__ == '__main__':
    main()
