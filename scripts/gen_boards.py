#!/usr/bin/env python
# -*- coding: utf-8 -*-
"""Generate data/boards.json from LPC /clone/board/*.c.

Source of truth: C:/files/git/mud/clone/board/*.c (all inherit BULLETIN_BOARD).
Output fields:
  key          filename stem
  name         set_name() display name (LPC color macros stripped)
  aliases      set_name() id array
  lpc_location set("location", ...)
  location     EX room id "<zone>:<room>" (empty for dynamic boards)
  board_id     set("board_id", ...) (empty when assigned at runtime)
  capacity     set("capacity", N)
  description  set("long", ...) (LPC color macros stripped)
  source       LPC source path
  dynamic      true when the board is created at runtime (chatroom_b)
"""
import glob
import io
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LPC_BOARD_DIR = r'C:\files\git\mud\clone\board'
OUT = os.path.join(ROOT, 'data', 'boards.json')

COLOR_MACROS = {
    'BLK', 'RED', 'GRN', 'YEL', 'BLU', 'MAG', 'CYN', 'WHT',
    'BBLK', 'BRED', 'BGRN', 'BYEL', 'BBLU', 'BMAG', 'BCYN', 'BWHT',
    'HIR', 'HIG', 'HIY', 'HIB', 'HIM', 'HIC', 'HIW', 'NOR',
    'HBRED', 'HBGRN', 'HBYEL', 'HBBLU', 'HBMAG', 'HBCYN', 'HBWHT',
    'ESC', 'BLINK',
}


def strip_comments(text):
    # Remove /* ... */ and // ... (enough for these simple clone files)
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
    text = re.sub(r'//[^\n]*', '', text)
    return text


def parse_c_string_expr(expr):
    """Parse a C expression made of string literals, color macros and '+'.

    Returns concatenated literal text (macros dropped).
    """
    expr = expr.strip()
    # Drop color macros (may be adjacent to strings without spaces)
    parts = []
    i = 0
    n = len(expr)
    while i < n:
        ch = expr[i]
        if ch == '"':
            j = i + 1
            buf = []
            while j < n:
                c = expr[j]
                if c == '\\' and j + 1 < n:
                    nxt = expr[j + 1]
                    mapping = {'n': '\n', 't': '\t', '"': '"', '\\': '\\'}
                    buf.append(mapping.get(nxt, '\\' + nxt))
                    j += 2
                elif c == '"':
                    break
                else:
                    buf.append(c)
                    j += 1
            parts.append(''.join(buf))
            i = j + 1
        elif ch.isalpha() or ch == '_':
            j = i
            while j < n and (expr[j].isalnum() or expr[j] == '_'):
                j += 1
            word = expr[i:j]
            if word not in COLOR_MACROS:
                # unknown identifier: keep as-is? should not happen for these files
                pass
            i = j
        else:
            i += 1
    return ''.join(parts)


def extract_call(text, name):
    """Return raw argument text inside set("<name>", <arg>) / set_name(<args>)."""
    m = re.search(r'\b' + re.escape(name) + r'\s*\(', text)
    if not m:
        return None
    start = m.end()
    depth = 1
    i = start
    in_str = False
    while i < len(text) and depth > 0:
        c = text[i]
        if in_str:
            if c == '\\':
                i += 2
                continue
            if c == '"':
                in_str = False
        else:
            if c == '"':
                in_str = True
            elif c == '(':
                depth += 1
            elif c == ')':
                depth -= 1
        i += 1
    return text[start:i - 1].strip()


def split_top_level_args(args):
    parts = []
    depth = 0
    in_str = False
    buf = []
    i = 0
    while i < len(args):
        c = args[i]
        if in_str:
            buf.append(c)
            if c == '\\' and i + 1 < len(args):
                buf.append(args[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
        else:
            if c == '"':
                in_str = True
                buf.append(c)
            elif c in '({[':
                depth += 1
                buf.append(c)
            elif c in ')}]':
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


def parse_aliases(expr):
    if not expr:
        return []
    return re.findall(r'"([^"]+)"', expr)


def parse_location(lpc_loc):
    if not lpc_loc:
        return ''
    path = lpc_loc.lstrip('/')
    parts = path.split('/')
    if len(parts) >= 3 and parts[0] == 'd':
        return parts[1] + ':' + '/'.join(parts[2:])
    return ''


def parse_board(path):
    key = os.path.splitext(os.path.basename(path))[0]
    text = strip_comments(io.open(path, encoding='utf-8', errors='replace').read())

    name_args = extract_call(text, 'set_name')
    name = ''
    aliases = []
    if name_args:
        args = split_top_level_args(name_args)
        if args:
            name = parse_c_string_expr(args[0])
        if len(args) > 1:
            aliases = parse_aliases(args[1])

    # set("location", ...) etc.
    def set_value(field):
        m = re.search(r'set\s*\(\s*"%s"\s*,\s*' % re.escape(field), text)
        if not m:
            return None
        start = m.end()
        depth = 1
        i = start
        in_str = False
        while i < len(text):
            c = text[i]
            if in_str:
                if c == '\\':
                    i += 2
                    continue
                if c == '"':
                    in_str = False
            else:
                if c == '"':
                    in_str = True
                elif c == '(':
                    depth += 1
                elif c == ')':
                    depth -= 1
                    if depth == 0:
                        return text[start:i].strip()
            i += 1
        return None

    raw_loc = set_value('location')
    lpc_location = parse_c_string_expr(raw_loc) if raw_loc and '"' in raw_loc else ''

    raw_board_id = set_value('board_id')
    if raw_board_id and '"' in raw_board_id:
        board_id = parse_c_string_expr(raw_board_id)
    else:
        board_id = ''

    raw_capacity = set_value('capacity')
    capacity = int(raw_capacity) if raw_capacity and raw_capacity.strip().isdigit() else 100

    raw_long = set_value('long')
    description = parse_c_string_expr(raw_long) if raw_long else ''

    dynamic = not lpc_location and 'set_from_me' in text

    return {
        'key': key,
        'name': name,
        'aliases': aliases,
        'lpc_location': lpc_location,
        'location': parse_location(lpc_location),
        'board_id': board_id,
        'capacity': capacity,
        'description': description,
        'source': '/clone/board/%s.c' % key,
        'dynamic': dynamic,
    }


def main():
    files = sorted(glob.glob(os.path.join(LPC_BOARD_DIR, '*.c')))
    boards = [parse_board(f) for f in files]
    boards.sort(key=lambda b: b['key'])
    with io.open(OUT, 'w', encoding='utf-8', newline='\n') as fh:
        json.dump(boards, fh, ensure_ascii=False, indent=2)
        fh.write('\n')
    print('wrote %d boards -> %s' % (len(boards), OUT))


if __name__ == '__main__':
    main()
