#!/usr/bin/env python3
"""对比 LPC 门派区域与 EX ucl 中的 NPC 数量。
用法: python scripts/tmp/compare_sect_npcs.py
"""
import os
import re
import glob
import json

LPC_MUD_DIR = r'C:\files\git\mud\d'
EX_UCL_DIR = r'C:\files\git\wuxia_mud_ex\data\world'
OUT_DIR = r'C:\files\git\wuxia_mud_ex\scripts\tmp'

SECT_AREAS = ['shaolin', 'wudang', 'emei', 'gumu', 'mingjiao', 'wudu', 'gaibang',
              'tangmen', 'taohua', 'xiaoyao', 'huashan', 'kunlun', 'songshan', 'taishan', 'hengshan']


def count_lpc_npcs(area):
    """统计 LPC 区域 npc/ 目录下的 inherit NPC 文件数。"""
    npc_dir = os.path.join(LPC_MUD_DIR, area, 'npc')
    if not os.path.isdir(npc_dir):
        return 0, []
    count = 0
    files = []
    for f in sorted(glob.glob(os.path.join(npc_dir, '*.c'))):
        content = open(f, 'r', encoding='utf-8', errors='replace').read()
        if re.search(r'inherit\s+NPC\s*;', content):
            count += 1
            files.append(os.path.basename(f).replace('.c', ''))
    return count, files


def count_ex_characters(area):
    """统计 EX ucl 文件中指定区域的 characters 块数。"""
    ucl_file = os.path.join(EX_UCL_DIR, f'{area}.ucl')
    if not os.path.isfile(ucl_file):
        return 0, []
    content = open(ucl_file, 'r', encoding='utf-8', errors='replace').read()
    pattern = re.compile(r'characters\s+"([^"]+)"\s*\{', re.MULTILINE)
    ids = pattern.findall(content)
    return len(ids), ids


def main():
    print(f"{'区域':<12} {'LPC NPC':<8} {'EX char':<8} {'差异':<6} 状态")
    print("-" * 50)
    
    results = {}
    for area in SECT_AREAS:
        lpc_count, lpc_files = count_lpc_npcs(area)
        ex_count, ex_ids = count_ex_characters(area)
        diff = lpc_count - ex_count
        status = '✅' if diff == 0 else ('⚠️ 缺失' if diff > 0 else '⚠️ 多余')
        print(f"{area:<12} {lpc_count:<8} {ex_count:<8} {diff:<6} {status}")
        results[area] = {
            'lpc_count': lpc_count,
            'ex_count': ex_count,
            'diff': diff,
            'lpc_files': lpc_files,
            'ex_ids': ex_ids,
        }

    # 保存结果
    out_path = os.path.join(OUT_DIR, 'lpc_ex_sect_npc_compare.json')
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(results, f, ensure_ascii=False, indent=2)
    print(f"\n详细结果已保存: {out_path}")


if __name__ == '__main__':
    main()
