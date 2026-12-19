#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
P0 NPC 属性系统性补齐脚本（dry-run 版本）。
从 scripts/tmp/p0_fix_plan.json 读取修复计划，对 data/world/<area>.ucl
中的 characters 块进行如下修改：
  1. 在 combat = { ... } 块中添加 jiali = <N>（如缺失）
  2. 在 characters 顶层添加/修正 shen_type = <N>（如缺失或值不对）

只进行 dry-run：不写入文件，只打印将要做的改动。
"""
import json
import re
import sys
from collections import defaultdict

UCL_DIR = r'C:\files\git\wuxia_mud_ex\data\world'
PLAN_FILE = r'C:\files\git\wuxia_mud_ex\scripts\tmp\p0_fix_plan.json'


def find_char_block(content, char_id):
    """
    在 UCL 内容中找到 characters "<char_id>" { ... } 块。
    返回 (block_start, block_end, block_content) 字符串索引。
    block_start 指向 '{' 之后的第一个字符，block_end 指向匹配的 '}'。
    """
    pattern = re.compile(r'\bcharacters\s+"' + re.escape(char_id) + r'"\s*\{')
    m = pattern.search(content)
    if not m:
        return None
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
        return None  # 未闭合
    end = i - 1  # 指向 '}' 之前
    return (start, end, content[start:end])


def find_combat_block(block_content):
    """
    在 characters 块内容中找到 combat = { ... } 子块。
    返回 (combat_start, combat_end, combat_content)。
    """
    pattern = re.compile(r'combat\s*=\s*\{')
    m = pattern.search(block_content)
    if not m:
        return None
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
    end = i - 1
    return (start, end, block_content[start:end])


def has_key_in_block(block_content, key):
    """检查块内容中是否已有 `key =` 键值对。"""
    pattern = re.compile(r'^\s*' + re.escape(key) + r'\s*=', re.MULTILINE)
    return pattern.search(block_content) is not None


def get_key_value(block_content, key):
    """获取块中某个 key 的当前值（整数或 None）。"""
    pattern = re.compile(r'^\s*' + re.escape(key) + r'\s*=\s*(-?\d+)', re.MULTILINE)
    m = pattern.search(block_content)
    if m:
        return int(m.group(1))
    return None


def main():
    dry_run = '--do-it' not in sys.argv

    with open(PLAN_FILE, 'r', encoding='utf-8') as f:
        plan = json.load(f)

    jiali_plan = plan.get('jiali', {})
    shen_plan = plan.get('shen_type', {})

    total_jiali = sum(len(v) for v in jiali_plan.values())
    total_shen = sum(len(v) for v in shen_plan.values())
    print(f"=== P0 NPC 属性补齐（{'实际执行' if not dry_run else 'DRY RUN'}）===")
    print(f"jiali 补齐: {total_jiali} 处，shen_type 补齐: {total_shen} 处")
    print()

    files_to_modify = set(jiali_plan.keys()) | set(shen_plan.keys())
    print(f"涉及 UCL 文件: {len(files_to_modify)} 个")
    print()

    for area in sorted(files_to_modify):
        ucl_path = f"{UCL_DIR}/{area}.ucl"
        try:
            with open(ucl_path, 'r', encoding='utf-8') as f:
                content = f.read()
        except FileNotFoundError:
            print(f"  [SKIP] {area}.ucl: 文件不存在")
            continue

        jiali_entries = jiali_plan.get(area, [])
        shen_entries = shen_plan.get(area, [])

        # 收集该文件中所有需要修改的 char_id
        chars_to_fix = {}
        for cid, val in jiali_entries:
            chars_to_fix.setdefault(cid, {})['jiali'] = val
        for cid, val in shen_entries:
            chars_to_fix.setdefault(cid, {})['shen_type'] = val

        file_changes = 0
        for cid, fixes in sorted(chars_to_fix.items()):
            result = find_char_block(content, cid)
            if result is None:
                print(f"  [WARN] {area}.ucl: 找不到 characters \"{cid}\" 块")
                continue
            block_start, block_end, block_content = result

            need_shen = 'shen_type' in fixes
            need_jiali = 'jiali' in fixes

            # 检查当前状态
            shen_exists = has_key_in_block(block_content, 'shen_type')
            shen_current = get_key_value(block_content, 'shen_type') if shen_exists else None
            shen_target = fixes.get('shen_type')

            # combat 块
            combat_result = find_combat_block(block_content)
            jiali_exists = False
            jiali_current = None
            if combat_result:
                c_start, c_end, c_content = combat_result
                jiali_exists = has_key_in_block(c_content, 'jiali')
                jiali_current = get_key_value(c_content, 'jiali') if jiali_exists else None
            jiali_target = fixes.get('jiali')

            changes = []
            if need_shen:
                if not shen_exists:
                    changes.append(f"  添加 shen_type = {shen_target} 到 characters 顶层")
                elif shen_current != shen_target:
                    changes.append(f"  修正 shen_type: {shen_current} -> {shen_target}")
                else:
                    changes.append(f"  shen_type 已正确 (无需改动)")
            if need_jiali:
                if not combat_result:
                    changes.append(f"  [ERROR] 找不到 combat 块，无法添加 jiali = {jiali_target}")
                elif jiali_exists:
                    if jiali_current != jiali_target:
                        changes.append(f"  修正 jiali: {jiali_current} -> {jiali_target}")
                    else:
                        changes.append(f"  jiali 已正确 (无需改动)")
                else:
                    changes.append(f"  添加 jiali = {jiali_target} 到 combat 块")

            if changes:
                file_changes += 1
                print(f"  {area}.ucl / {cid}:")
                for ch in changes:
                    print(f"    {ch}")

        if file_changes > 0:
            print(f"  => {area}.ucl: {file_changes} 个角色需修改")
        print()

    print(f"=== {'将执行上述修改' if not dry_run else '干跑结束，未修改任何文件'} ===")
    if dry_run:
        print("如需实际执行，使用 --do-it 参数。")


if __name__ == '__main__':
    main()
