#!/usr/bin/env python3
"""提取 LPC NPC 文件中的基础属性，输出为 JSON。
只处理 inherit NPC 的 .c 文件，跳过 dan/ obj/ 等子目录。
用法: python scripts/tmp/extract_lpc_npc_attrs.py <lpc_npc_dir> [area_name]
"""
import sys
import os
import re
import json
import glob

def extract_npc_attrs(filepath):
    """从单个 LPC NPC .c 文件中提取属性。"""
    with open(filepath, 'r', encoding='utf-8', errors='replace') as f:
        content = f.read()

    # 必须是 inherit NPC
    if not re.search(r'inherit\s+NPC\s*;', content):
        return None

    attrs = {}

    # set_name
    m = re.search(r'set_name\s*\(\s*"([^"]+)"', content)
    if m:
        attrs['name'] = m.group(1)

    # set("key", value) - 提取各种属性（取最后一次设置，LPC 中可能重复）
    for key in ['age', 'gender', 'shen_type', 'str', 'int', 'con', 'dex',
                'max_qi', 'max_jing', 'max_neili', 'neili', 'max_kee', 'max_sen',
                'kee', 'sen', 'jiali', 'combat_exp', 'score', 'potential',
                'eff_kee', 'eff_sen', 'food', 'water']:
        matches = list(re.finditer(r'set\s*\(\s*"' + key + r'"\s*,\s*([^,)]+)', content))
        if matches:
            val = matches[-1].group(1).strip()  # 取最后一个
            try:
                attrs[key] = int(val)
            except ValueError:
                attrs[key] = val.strip('"').strip("'")

    # set_skill("skill", level)
    skills = {}
    for m in re.finditer(r'set_skill\s*\(\s*"([^"]+)"\s*,\s*(\d+)', content):
        skills[m.group(1)] = int(m.group(2))
    if skills:
        attrs['skills'] = skills

    # set_temp("apply/xxx", N)
    temp_apply = {}
    for m in re.finditer(r'set_temp\s*\(\s*"apply/([^"]+)"\s*,\s*(\d+)', content):
        temp_apply[m.group(1)] = int(m.group(2))
    if temp_apply:
        attrs['temp_apply'] = temp_apply

    # attitude
    m = re.search(r'set\s*\(\s*"attitude"\s*,\s*"([^"]+)"', content)
    if m:
        attrs['attitude'] = m.group(1)

    # title
    m = re.search(r'set\s*\(\s*"title"\s*,\s*"([^"]+)"', content)
    if m:
        attrs['title'] = m.group(1)

    # long (简略)
    m = re.search(r'set\s*\(\s*"long"\s*,\s*"([^"]{0,80})', content)
    if m:
        attrs['long_preview'] = m.group(1)

    # 文件名作为 ID
    attrs['file'] = os.path.basename(filepath)

    return attrs


def main():
    if len(sys.argv) < 2:
        print("用法: python extract_lpc_npc_attrs.py <lpc_npc_dir> [area_name]")
        sys.exit(1)

    npc_dir = sys.argv[1]
    area_name = sys.argv[2] if len(sys.argv) > 2 else os.path.basename(npc_dir)

    # 递归查找所有 .c 文件，但只取 npc/ 目录下的（不包括 dan/ obj/ 子目录）
    all_c = glob.glob(os.path.join(npc_dir, '**', '*.c'), recursive=True)

    npcs = []
    skipped = []
    for f in sorted(all_c):
        # 跳过 dan/, obj/ 子目录中的文件（那些不是 NPC 原型）
        rel = os.path.relpath(f, npc_dir)
        parts = rel.replace('\\', '/').split('/')
        if len(parts) > 1:
            # 在子目录中，跳过
            skipped.append(f)
            continue
        result = extract_npc_attrs(f)
        if result:
            npcs.append(result)
        else:
            skipped.append(f)

    output = {
        'area': area_name,
        'npc_dir': npc_dir,
        'total_files': len(all_c),
        'npc_count': len(npcs),
        'skipped_count': len(skipped),
        'npcs': npcs,
    }

    out_path = f'C:/files/git/wuxia_mud_ex/scripts/tmp/lpc_npc_{area_name}_attrs.json'
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(output, f, ensure_ascii=False, indent=2)

    print(f"区域: {area_name}")
    print(f"  扫描 .c 文件: {len(all_c)}")
    print(f"  识别为 NPC: {len(npcs)}")
    print(f"  跳过(子目录/非NPC): {len(skipped)}")
    print(f"  输出: {out_path}")

    # 打印前几个 NPC 的属性作为预览
    for npc in npcs[:5]:
        print(f"  - {npc.get('name', '?')}: str={npc.get('str')} int={npc.get('int')} con={npc.get('con')} dex={npc.get('dex')} combat_exp={npc.get('combat_exp')} shen_type={npc.get('shen_type')} jiali={npc.get('jiali')} age={npc.get('age')} gender={npc.get('gender')} skills={npc.get('skills', {})}")


if __name__ == '__main__':
    main()
