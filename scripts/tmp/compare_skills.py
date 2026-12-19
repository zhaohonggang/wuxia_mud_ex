#!/usr/bin/env python3
"""对比 LPC kungfu/skill/ 与 EX combat/skills/ 的技能ID。
用法: python scripts/tmp/compare_skills.py
"""
import os
import re
import json
import glob

LPC_SKILL_DIR = r'C:\files\git\mud\kungfu\skill'
EX_SKILL_DIR = r'C:\files\git\wuxia_mud_ex\lib\kantele\combat\skills'
EX_SKILLS_EX = r'C:\files\git\wuxia_mud_ex\lib\kantele\combat\skills.ex'
OUT_DIR = r'C:\files\git\wuxia_mud_ex\scripts\tmp'


def extract_lpc_skill_ids():
    """提取 LPC 顶层技能 ID（kungfu/skill/*.c，不包括子目录中的招式文件）。
    技能 ID = 文件名（不带 .c），连字符归一化为下划线。
    """
    skill_ids = set()
    all_c = sorted(glob.glob(os.path.join(LPC_SKILL_DIR, '*.c')))
    for f in all_c:
        fname = os.path.basename(f)
        skill_id = fname.replace('.c', '')  # 保留连字符，与 EX 注册表格式一致
        skill_ids.add(skill_id)
    return skill_ids, len(all_c)


def extract_ex_skill_ids():
    """从 EX skills.ex 注册表中提取技能 ID。"""
    with open(EX_SKILLS_EX, 'r', encoding='utf-8') as f:
        content = f.read()

    # 匹配 "skill_id" => Module,
    pattern = re.compile(r'"([^"]+)"\s*=>\s*Kantele\.Combat\.Skills\.')
    ids = set(pattern.findall(content))
    return ids


def extract_ex_ex_files():
    """从 EX skills/ 目录提取 .ex 文件对应的技能 ID。"""
    all_ex = glob.glob(os.path.join(EX_SKILL_DIR, '*.ex'))
    ids = set()
    for f in sorted(all_ex):
        fname = os.path.basename(f)
        skill_id = fname.replace('.ex', '')
        ids.add(skill_id)
    return ids, len(all_ex)


def main():
    lpc_ids, lpc_count = extract_lpc_skill_ids()
    ex_registry_ids = extract_ex_skill_ids()
    ex_file_ids, ex_file_count = extract_ex_ex_files()

    print(f"LPC kungfu/skill/ .c 文件总数: {lpc_count}")
    print(f"LPC 去重后技能 ID 数: {len(lpc_ids)}")
    print(f"EX skills.ex 注册表条目数: {len(ex_registry_ids)}")
    print(f"EX skills/ .ex 文件数: {ex_file_count}")
    print(f"EX 去重后技能 ID 数: {len(ex_file_ids)}")

    # LPC 有，EX 注册表没有
    lpc_not_in_registry = lpc_ids - ex_registry_ids
    # EX 注册表有，LPC 没有
    ex_not_in_lpc = ex_registry_ids - lpc_ids

    print(f"\n=== LPC 有，EX 注册表没有 ({len(lpc_not_in_registry)}) ===")
    for sid in sorted(lpc_not_in_registry):
        print(f"  {sid}")

    print(f"\n=== EX 注册表有，LPC 没有 ({len(ex_not_in_lpc)}) ===")
    for sid in sorted(ex_not_in_lpc):
        print(f"  {sid}")

    # 保存结果
    result = {
        'lpc_count': lpc_count,
        'lpc_unique_ids': len(lpc_ids),
        'ex_registry_count': len(ex_registry_ids),
        'ex_file_count': ex_file_count,
        'ex_unique_ids': len(ex_file_ids),
        'lpc_not_in_registry': sorted(lpc_not_in_registry),
        'ex_not_in_lpc': sorted(ex_not_in_lpc),
    }
    out_path = os.path.join(OUT_DIR, 'lpc_ex_skill_compare.json')
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(result, f, ensure_ascii=False, indent=2)
    print(f"\n详细结果已保存: {out_path}")


if __name__ == '__main__':
    main()
