"""补齐 questd.c special_bonus 里程碑礼池引用、但 ex 尚无定义的物品。

LPC 来源：adm/daemons/questd.c::special_bonus/3 的 ob1_list..ob17_list。

映射约定：
  - /clone/... -> clone_lib:<basename>
  - /clone/fam/skpaper/<name> -> clone_lib:skpaper_<name>
    （ex 已有 blade1/sword1 等同名武器，不能复用这些 key）
  - /d/beijing/npc/dan/<name>.c -> beijing:<name>（保留原大小写）
  - /d/death/obj/tianjing -> death:tianjing
  - /clone/fam/item/bixue -> shenfeng:bixue
  - /clone/fam/item/qiankun_stone -> signature:qiankun_stone

本脚本只向 clone_lib.ucl 追加缺失的 items 块，已是幂等；已有 key 一律跳过。
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lpc_item

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MUD = r'C:\files\git\mud'
QUESTD = os.path.join(MUD, 'adm', 'daemons', 'questd.c')
CLONE_LIB = os.path.join(ROOT, 'data', 'world', 'clone_lib.ucl')

SPECIAL_CASES = {
    '/clone/fam/item/bixue': 'shenfeng:bixue',
    '/clone/fam/item/qiankun_stone': 'signature:qiankun_stone',
}

# LPC 书页技能名与 skill_type（不新增 Item.Meta 字段，写入注释保留源信息）
SKPAPER_SKILL = {
    'blade1': ('基本刀法', 'blade'),
    'claw1': ('基本爪法', 'claw'),
    'club1': ('基本棍法', 'club'),
    'cuff1': ('基本拳法', 'cuff'),
    'dagger1': ('基本短兵器', 'dagger'),
    'finger1': ('基本指法', 'finger'),
    'hammer1': ('基本锤法', 'hammer'),
    'hand1': ('基本手法', 'hand'),
    'parry1': ('基本招架', 'parry'),
    'staff1': ('基本杖法', 'staff'),
    'strike1': ('基本掌法', 'strike'),
    'sword1': ('基本剑法', 'sword'),
    'throwing1': ('基本暗器', 'throwing'),
    'unarmed1': ('基本拳脚', 'unarmed'),
    'whip1': ('基本鞭法', 'whip'),
}


def quest_paths():
    src = open(QUESTD, encoding='utf-8', errors='replace').read()
    start = src.index('private void special_bonus')
    end = src.index('string un, gift;', start)
    return sorted(set(re.findall(r'"(/[^"]+?)"', src[start:end])))


def source_file(path):
    p = os.path.join(MUD, path.lstrip('/').replace('/', os.sep))
    if not p.lower().endswith('.c'):
        p += '.c'
    return p


def basename(path):
    name = path.rsplit('/', 1)[-1]
    return name[:-2] if name.endswith('.c') else name


def item_id(path):
    if path in SPECIAL_CASES:
        return SPECIAL_CASES[path]
    if path.startswith('/d/beijing/'):
        return 'beijing:' + basename(path)
    if path.startswith('/d/death/'):
        return 'death:' + basename(path)
    if '/skpaper/' in path:
        return 'clone_lib:skpaper_' + basename(path)
    return 'clone_lib:' + basename(path)


def existing_keys(path):
    text = open(path, encoding='utf-8', errors='replace').read()
    return set(re.findall(r'^\s*items\s+"([^"]+)"\s*\{', text, re.M))


def find_set_name_args(src):
    """取第一个 set_name(...) 的实参文本，兼容嵌套 ({ ... })。"""
    clean = lpc_item.strip_comments(src)
    pos = clean.find('set_name(')
    if pos < 0:
        return ''
    start = pos + len('set_name(')
    depth = 1
    in_str = False
    i = start
    while i < len(clean) and depth:
        c = clean[i]
        if in_str:
            if c == '\\':
                i += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
        elif c == '(':
            depth += 1
        elif c == ')':
            depth -= 1
            if depth == 0:
                return clean[start:i]
        i += 1
    return ''


def split_top_level(text):
    parts, buf, depth, in_str = [], [], 0, False
    i = 0
    while i < len(text):
        c = text[i]
        if in_str:
            buf.append(c)
            if c == '\\' and i + 1 < len(text):
                buf.append(text[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
            buf.append(c)
        elif c in '([{':
            depth += 1
            buf.append(c)
        elif c in ')]}':
            depth -= 1
            buf.append(c)
        elif c == ',' and depth == 0:
            parts.append(''.join(buf).strip())
            buf = []
        else:
            buf.append(c)
        i += 1
    if buf:
        parts.append(''.join(buf).strip())
    return parts


def extract_aliases(src):
    args = find_set_name_args(src)
    parts = split_top_level(args)
    if len(parts) < 2:
        return []
    aliases = []
    for lit in re.findall(r'"((?:[^"\\]|\\.)*)"', parts[1]):
        alias = lpc_item.clean_text(lit)
        if alias and alias not in aliases:
            aliases.append(alias)
    return aliases


def find_set_string(src, key):
    pat = r'set\s*\(\s*"' + re.escape(key) + r'"\s*,\s*"((?:[^"\\]|\\.)*)"'
    m = re.search(pat, src)
    return lpc_item.clean_text(m.group(1)) if m else None


def find_set_int(src, key):
    pat = r'set\s*\(\s*"' + re.escape(key) + r'"\s*,\s*(-?\d+)'
    m = re.search(pat, src)
    return int(m.group(1)) if m else None


def esc(s):
    return str(s).replace('\\', '\\\\').replace('"', '\\"')


def one_line(s):
    return re.sub(r'\s+', ' ', (s or '').replace('\n', ' ')).strip()


def render(path, key, d, extras):
    name = one_line(d.get('name')) or basename(path)
    desc = one_line(d.get('long')) or name
    out = []
    out.append('# Quest milestone gift (questd.c special_bonus): LPC %s' % path)
    out.append('    items "%s" {' % key)
    out.append('      name = "%s"' % esc(name))
    if extras['aliases']:
        out.append('      aliases = [%s]' % ', '.join('"%s"' % esc(a) for a in extras['aliases']))
    out.append('      description = "%s"' % esc(desc))
    out.append('  verbs = [')
    verbs = d.get('verbs') or ['get', 'drop']
    for i, v in enumerate(verbs):
        out.append('    "%s"%s' % (v, ',' if i < len(verbs) - 1 else ''))
    out.append('  ]')

    meta = []
    if d.get('damage') is not None:
        meta.append(('damage', d['damage']))
        if d.get('skill_type'):
            meta.append(('skill_type', '"%s"' % esc(d['skill_type'])))
    if d.get('value') is not None:
        meta.append(('value', d['value']))
    if d.get('weight') is not None:
        meta.append(('weight', d['weight']))
    if d.get('unit'):
        meta.append(('unit', '"%s"' % esc(d['unit'])))
    if d.get('material'):
        meta.append(('material', '"%s"' % esc(d['material'])))
    if d.get('armor') is not None:
        meta.append(('armor', d['armor']))
    if d.get('armor_type'):
        meta.append(('armor_type', '"%s"' % esc(d['armor_type'])))
    if d.get('food') is not None:
        meta.append(('food', d['food']))
    if extras['no_sell']:
        meta.append(('no_sell', '"%s"' % esc(extras['no_sell'])))

    out.append('')
    out.append('      meta = {')
    for k, v in meta:
        out.append('        %s = %s' % (k, v))
    out.append('      }')

    for note in extras['notes']:
        out.append('      # %s' % note)
    out.append('    }')
    out.append('')
    return '\n'.join(out)


def main():
    existing = existing_keys(CLONE_LIB)
    added, skipped = [], []
    for path in quest_paths():
        iid = item_id(path)
        zone, key = iid.split(':', 1)
        if zone != 'clone_lib':
            continue
        if key in existing:
            skipped.append((path, iid))
            continue
        src_path = source_file(path)
        raw = open(src_path, encoding='utf-8', errors='replace').read()
        d = lpc_item.extract(src_path)
        good, why = lpc_item.is_item_like(d, lpc_item.strip_comments(raw))
        if not good:
            raise SystemExit('source is not item-like: %s (%s)' % (path, why))
        d['verbs'] = lpc_item.infer_verbs(d.get('_inherits', []), d)

        extras = {'aliases': extract_aliases(raw), 'no_sell': None, 'notes': []}
        no_sell = find_set_string(raw, 'no_sell')
        if no_sell:
            extras['no_sell'] = no_sell
        if '/skpaper/' in path:
            base = basename(path)
            skill_name, skill_type = SKPAPER_SKILL.get(base, (None, None))
            if skill_name and skill_type:
                extras['notes'].append(
                    'LPC skill_name = "%s" skill_type = "%s" power_point = 30000 '
                    'need_exp = 100000 min_lvl = 100 max_lvl = 300' % (skill_name, skill_type))
        for k in ('only_do_effect', 'gift_type', 'gift_name', 'gift_point', 'gift_msg'):
            v = find_set_string(raw, k) or find_set_int(raw, k)
            if v is not None:
                extras['notes'].append('LPC %s = %s' % (k, v if isinstance(v, int) else '"%s"' % v))
        if not extras['notes']:
            extras['notes'].append('LPC source: %s' % path)

        added.append((path, key, render(path, key, d, extras)))
        existing.add(key)

    print('clone_lib items: +%d, skipped %d (already present)' % (len(added), len(skipped)))
    if not added:
        return
    with open(CLONE_LIB, 'a', encoding='utf-8', newline='') as f:
        f.write('\n' + '\n'.join(block for _p, _k, block in added))
    for path, key, _block in added:
        print('  + %-24s <- %s' % (key, path))


if __name__ == '__main__':
    main()
