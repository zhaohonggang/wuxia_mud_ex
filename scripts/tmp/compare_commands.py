#!/usr/bin/env python3
"""对比 LPC cmds/ 与 EX lib/kantele/character/commands/ 的命令。
用法: python scripts/tmp/compare_commands.py
"""
import os
import re
import glob

LPC_CMDS_DIR = r'C:\files\git\mud\cmds'
EX_CMDS_DIR = r'C:\files\git\wuxia_mud_ex\lib\kantele\character\commands'
OUT_DIR = r'C:\files\git\wuxia_mud_ex\scripts\tmp'


def extract_lpc_commands():
    """提取 LPC 所有命令（cmds/ 下所有子目录的 .c 文件，不包括 .alias）。"""
    cmds = {}
    for subdir in sorted(os.listdir(LPC_CMDS_DIR)):
        subdir_path = os.path.join(LPC_CMDS_DIR, subdir)
        if not os.path.isdir(subdir_path):
            continue
        for f in sorted(glob.glob(os.path.join(subdir_path, '*.c'))):
            fname = os.path.basename(f)
            cmd_id = fname.replace('.c', '')
            cmds[cmd_id] = {
                'file': fname,
                'subdir': subdir,
                'path': f,
            }
    return cmds


def extract_ex_commands():
    """提取 EX 所有命令（commands/ 下 *_command.ex 文件）。"""
    cmds = {}
    for f in sorted(glob.glob(os.path.join(EX_CMDS_DIR, '*_command.ex'))):
        fname = os.path.basename(f)
        # 文件名如 accede_command.ex → accede
        cmd_id = fname.replace('_command.ex', '')
        cmds[cmd_id] = {
            'file': fname,
            'path': f,
        }
    return cmds


def main():
    lpc_cmds = extract_lpc_commands()
    ex_cmds = extract_ex_commands()

    print(f"LPC 命令总数: {len(lpc_cmds)}")
    print(f"EX 命令总数: {len(ex_cmds)}")

    # 按子目录统计 LPC
    from collections import Counter
    lpc_by_subdir = Counter()
    for cmd_id, info in lpc_cmds.items():
        lpc_by_subdir[info['subdir']] += 1
    print(f"\n=== LPC 命令按子目录 ===")
    for subdir, count in lpc_by_subdir.most_common():
        print(f"  {subdir}: {count}")

    lpc_ids = set(lpc_cmds.keys())
    ex_ids = set(ex_cmds.keys())

    lpc_not_ex = lpc_ids - ex_ids
    ex_not_lpc = ex_ids - lpc_ids

    print(f"\n=== LPC 有，EX 没有 ({len(lpc_not_ex)}) ===")
    for cmd_id in sorted(lpc_not_ex):
        info = lpc_cmds[cmd_id]
        print(f"  {cmd_id} (LPC cmds/{info['subdir']}/{info['file']})")

    print(f"\n=== EX 有，LPC 没有 ({len(ex_not_lpc)}) ===")
    for cmd_id in sorted(ex_not_lpc):
        info = ex_cmds[cmd_id]
        print(f"  {cmd_id} (EX {info['file']})")

    # 保存结果
    import json
    result = {
        'lpc_total': len(lpc_cmds),
        'ex_total': len(ex_cmds),
        'lpc_by_subdir': dict(lpc_by_subdir),
        'lpc_not_ex': sorted(lpc_not_ex),
        'ex_not_lpc': sorted(ex_not_lpc),
    }
    out_path = os.path.join(OUT_DIR, 'lpc_ex_command_compare.json')
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(result, f, ensure_ascii=False, indent=2)
    print(f"\n详细结果已保存: {out_path}")


if __name__ == '__main__':
    main()
