#!/usr/bin/env python3
"""对比 LPC 提取的 NPC 属性与 EX ucl 中的 characters 数据。
用法: python scripts/tmp/compare_lpc_ex_npcs.py [area_name]
如果不指定区域，则对比所有区域。
"""
import os
import re
import json
import sys
import glob

LPC_JSON = r'C:\files\git\wuxia_mud_ex\scripts\tmp\lpc_all_npcs_attrs.json'
EX_UCL_DIR = r'C:\files\git\wuxia_mud_ex\data\world'
OUT_DIR = r'C:\files\git\wuxia_mud_ex\scripts\tmp'


def parse_ex_ucl_characters(filepath):
    """解析 EX ucl 文件中的所有 characters 块，返回 {id: attrs} 字典。"""
    with open(filepath, 'r', encoding='utf-8', errors='replace') as f:
        content = f.read()

    chars = {}

    # 提取 characters "id" { ... } 块
    # 使用正则匹配 characters "xxx" { ... }
    # 需要处理嵌套的 { }
    pattern = re.compile(
        r'characters\s+"([^"]+)"\s*\{',
        re.MULTILINE
    )

    for m in pattern.finditer(content):
        char_id = m.group(1)
        start = m.end()
        # 找到匹配的闭合 }
        depth = 1
        i = start
        while i < len(content) and depth > 0:
            if content[i] == '{':
                depth += 1
            elif content[i] == '}':
                depth -= 1
            i += 1
        block = content[start:i-1]

        attrs = parse_ucl_block(block)
        attrs['_id'] = char_id
        chars[char_id] = attrs

    return chars


def parse_ucl_block(block):
    """解析 ucl 块内容，提取键值对和技能列表。"""
    attrs = {}

    # 提取简单键值对：key = value
    # value 可以是字符串、数字、布尔值
    simple_pattern = re.compile(
        r'^\s*(\w+)\s*=\s*(?:"((?:[^"\\]|\\.)*)"|(\d+)|(-?\d+)|(\w+))',
        re.MULTILINE
    )
    for m in simple_pattern.finditer(block):
        key = m.group(1)
        str_val = m.group(2)
        int_val = m.group(3)
        neg_int_val = m.group(4)
        word_val = m.group(5)

        if str_val is not None:
            attrs[key] = str_val
        elif int_val is not None:
            attrs[key] = int(int_val)
        elif neg_int_val is not None:
            attrs[key] = int(neg_int_val)
        elif word_val is not None:
            attrs[key] = word_val

    # 提取 combat 块 (注意 ucl 中是 "combat = {", 中间有等号)
    combat_pattern = re.compile(r'combat\s*=\s*\{([^}]*(?:\{[^}]*\}[^}]*)*)\}', re.DOTALL)
    m = combat_pattern.search(block)
    if m:
        combat_block = m.group(1)
        combat_attrs = {}
        for sm in simple_pattern.finditer(combat_block):
            key = sm.group(1)
            str_val = sm.group(2)
            int_val = sm.group(3)
            neg_int_val = sm.group(4)
            word_val = sm.group(5)
            if str_val is not None:
                combat_attrs[key] = str_val
            elif int_val is not None:
                combat_attrs[key] = int(int_val)
            elif neg_int_val is not None:
                combat_attrs[key] = int(neg_int_val)
            elif word_val is not None:
                combat_attrs[key] = word_val
        if combat_attrs:
            attrs['combat'] = combat_attrs

    # 提取 skills 列表
    skills = []
    skill_pattern = re.compile(r'\{\s*skill\s*=\s*"([^"]+)"\s+level\s*=\s*(\d+)\s*\}', re.MULTILINE)
    for sm in skill_pattern.finditer(block):
        skills.append({'skill': sm.group(1), 'level': int(sm.group(2))})
    if skills:
        attrs['skills'] = skills

    # 提取 skill mapping (type = "xxx" skill = "yyy")
    skill_map = []
    map_pattern = re.compile(r'\{\s*type\s*=\s*"([^"]+)"\s+skill\s*=\s*"([^"]+)"\s*\}', re.MULTILINE)
    for sm in map_pattern.finditer(block):
        skill_map.append({'type': sm.group(1), 'skill': sm.group(2)})
    if skill_map:
        attrs['skill_map'] = skill_map

    return attrs


def normalize_key(key):
    """LPC 用连字符，EX 用下划线；统一归一化为下划线。"""
    return key.replace('-', '_')


def load_ex_all_chars():
    """加载所有 EX ucl 文件中的 characters。
    返回 {(area, char_id): attrs}，area 从 ucl 文件名推断。
    """
    all_chars = {}
    ucl_files = glob.glob(os.path.join(EX_UCL_DIR, '*.ucl'))
    for ucl_file in sorted(ucl_files):
        # 从文件名推断区域，如 beijing.ucl -> beijing
        fname = os.path.basename(ucl_file)
        area = fname.replace('.ucl', '')
        chars = parse_ex_ucl_characters(ucl_file)
        for cid, attrs in chars.items():
            key = (area, cid)
            if key in all_chars:
                print(f"警告: 重复的 character (area={area}, id='{cid}') 在 {ucl_file}")
            all_chars[key] = attrs
    return all_chars


def load_lpc_npcs(area_filter=None):
    """加载 LPC 提取的 NPC 数据。"""
    with open(LPC_JSON, 'r', encoding='utf-8') as f:
        data = json.load(f)

    result = {}
    for area, npcs in data.items():
        if area_filter and area != area_filter:
            continue
        for npc in npcs:
            # 使用文件名（不带 .c）作为 ID，并归一化连字符→下划线
            file_id = npc.get('file', '').replace('.c', '')
            norm_id = normalize_key(file_id)
            result[norm_id] = {
                'area': area,
                'lpc': npc,
            }
    return result


def _get_nested(ex_attrs, path):
    """按路径取值；路径为元组时逐级查找；找不到返回 None。"""
    val = ex_attrs
    for p in path:
        val = val.get(p, {}) if isinstance(val, dict) else None
        if val is None:
            return None
    return val


def compare(lpc_attrs, ex_attrs):
    """对比 LPC 和 EX 的 NPC 属性，返回差异列表。"""
    diffs = []

    # 简单字段对比：(LPC键, EX查找路径)
    # str/int/con/dex/max_* 在 UCL 字符块顶层，combat_exp/jiali/attitude 在 combat 块内
    simple_fields = [
        ('gender', ('gender',)),
        ('age', ('age',)),
        ('score', ('score',)),
        ('shen_type', ('shen_type',)),
        ('str', ('str',)),
        ('int', ('int',)),
        ('con', ('con',)),
        ('dex', ('dex',)),
        ('combat_exp', ('combat', 'combat_exp')),
        ('max_qi', ('max_qi',)),
        ('max_jing', ('max_jing',)),
        ('max_neili', ('max_neili',)),
        ('jiali', ('combat', 'jiali')),
        ('attitude', ('combat', 'attitude')),
    ]

    for lpc_key, ex_path in simple_fields:
        lpc_val = lpc_attrs.get(lpc_key)
        ex_val = _get_nested(ex_attrs, ex_path)

        # 只有 LPC 有值才比较
        if lpc_val is not None:
            if lpc_val != ex_val:
                diffs.append({
                    'field': lpc_key,
                    'lpc': lpc_val,
                    'ex': ex_val,
                })

    # 技能对比
    lpc_skills = lpc_attrs.get('skills', {})
    ex_skills = {}
    for s in ex_attrs.get('skills', []):
        if isinstance(s, dict) and 'skill' in s:
            ex_skills[s['skill']] = s.get('level')

    all_skills = set(list(lpc_skills.keys()) + list(ex_skills.keys()))
    for skill in sorted(all_skills):
        lpc_lvl = lpc_skills.get(skill)
        ex_lvl = ex_skills.get(skill)
        if lpc_lvl is not None and ex_lvl is not None and lpc_lvl != ex_lvl:
            diffs.append({
                'field': f'skill:{skill}',
                'lpc': lpc_lvl,
                'ex': ex_lvl,
            })
        elif lpc_lvl is not None and ex_lvl is None:
            diffs.append({
                'field': f'skill:{skill}',
                'lpc': lpc_lvl,
                'ex': 'MISSING',
            })
        elif lpc_lvl is None and ex_lvl is not None:
            diffs.append({
                'field': f'skill:{skill}',
                'lpc': 'MISSING',
                'ex': ex_lvl,
            })

    return diffs


def main():
    area_filter = sys.argv[1] if len(sys.argv) > 1 else None

    print("加载 EX characters...")
    ex_chars = load_ex_all_chars()
    print(f"  EX characters 总数: {len(ex_chars)}")

    print("加载 LPC NPCs...")
    lpc_npcs = load_lpc_npcs(area_filter)
    print(f"  LPC NPCs 总数: {len(lpc_npcs)}")

    matched = 0
    missing_in_ex = []
    diff_details = []

    for norm_id, info in sorted(lpc_npcs.items()):
        lpc = info['lpc']
        area = info['area']

        lookup_key = (area, norm_id)
        if lookup_key in ex_chars:
            matched += 1
            ex = ex_chars[lookup_key]
            diffs = compare(lpc, ex)
            if diffs:
                diff_details.append({
                    'id': norm_id,
                    'area': area,
                    'name': lpc.get('name', '?'),
                    'diffs': diffs,
                })
        else:
            missing_in_ex.append({
                'id': norm_id,
                'area': area,
                'name': lpc.get('name', '?'),
            })

    print(f"\n=== 对比结果 ===")
    print(f"LPC NPC 总数: {len(lpc_npcs)}")
    print(f"在 EX 中匹配: {matched}")
    print(f"在 EX 中缺失: {len(missing_in_ex)}")
    print(f"有属性差异: {len(diff_details)}")

    if missing_in_ex:
        print(f"\n--- EX 中缺失的 NPC ({len(missing_in_ex)}) ---")
        for item in missing_in_ex[:30]:
            print(f"  {item['id']} ({item['area']}): {item['name']}")
        if len(missing_in_ex) > 30:
            print(f"  ... 还有 {len(missing_in_ex) - 30} 个")

    if diff_details:
        print(f"\n--- 有属性差异的 NPC ({len(diff_details)}) ---")
        for item in diff_details[:30]:
            print(f"  {item['id']} ({item['area']}): {item['name']}")
            for d in item['diffs'][:5]:
                print(f"    {d['field']}: LPC={d['lpc']} EX={d['ex']}")
            if len(item['diffs']) > 5:
                print(f"    ... 还有 {len(item['diffs']) - 5} 个差异")
        if len(diff_details) > 30:
            print(f"  ... 还有 {len(diff_details) - 30} 个")

    # 保存详细结果
    result = {
        'lpc_total': len(lpc_npcs),
        'ex_matched': matched,
        'ex_missing': missing_in_ex,
        'diff_details': diff_details,
    }
    out_name = f'lpc_ex_npc_compare_{area_filter or "all"}.json'
    out_path = os.path.join(OUT_DIR, out_name)
    with open(out_path, 'w', encoding='utf-8') as f:
        json.dump(result, f, ensure_ascii=False, indent=2)
    print(f"\n详细结果已保存: {out_path}")


if __name__ == '__main__':
    main()
