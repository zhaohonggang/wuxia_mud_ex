#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
UCL validator (Python port of scripts/validate_ucl.exs, with the three known
.exs defects fixed).

Runs five independent checks over a zone UCL file and reports every failure
(never short-circuits):

  1. Encoding   - raw bytes must be valid UTF-8, no UTF-8 BOM, no UTF-16LE BOM,
                  no CR byte (LF-only).
  2. Syntax     - a hand-written minimal recursive-descent parser covering the
                  subset emitted by scripts/lpc_converter.py.
  3. Structure  - `zones "..."`, `rooms "..."`, `room_exits "..."` must appear,
                  except for narrow room-less zone/overlay exemptions.
  4. Integrity  - number of `rooms "..."` must equal `room_exits "..."` and be > 0,
                  except for the same room-less zone/overlay exemptions.
  5. Chars      - no `}` `}` on one line (horizontal whitespace only), no comma
                  before `}`, and an even number of `"` bytes.

Unlike scripts/validate_ucl.exs this never crashes on any input (invalid UTF-8,
truncated files, ...).

Usage:
  python scripts/validate_ucl.py <file.ucl>

Exit codes:
  0  all five checks passed
  1  at least one check failed, or the file could not be read
  2  wrong number of arguments (usage printed to stderr)
"""

import re
import sys

# ---------------------------------------------------------------------------
# Check names, in fixed report order.
# ---------------------------------------------------------------------------
CHECK_ORDER = ["Encoding", "Syntax", "Structure", "Integrity", "Chars"]

# ---------------------------------------------------------------------------
# Structure / Integrity / Chars work on the raw bytes (ASCII patterns), so they
# stay meaningful even when the file is not valid UTF-8.  For byte patterns
# `\s` / `\w` are ASCII-only, matching Elixir's PCRE without /u.
# ---------------------------------------------------------------------------
# Zone/room ids in the real world may contain hyphens (e.g. `kissa-jarvi`,
# `lepakko-luola`, `cave-outside`), so the structural regexes accept `[\w-]+`
# rather than `\w+`.  Fixtures use plain `\w+` names and still match.
_STRUCT_ZONE_RE = re.compile(rb'^\s*zones\s+"[\w-]+"', re.MULTILINE)
_STRUCT_ROOMS_RE = re.compile(rb'^\s*rooms\s+"[\w-]+"', re.MULTILINE)
_STRUCT_EXITS_RE = re.compile(rb'^\s*room_exits\s+"[\w-]+"', re.MULTILINE)

_INTEGRITY_ROOMS_RE = re.compile(rb'^\s*rooms\s+"([\w-]+)"', re.MULTILINE)
_INTEGRITY_EXITS_RE = re.compile(rb'^\s*room_exits\s+"([\w-]+)"', re.MULTILINE)

_STRUCT_ITEMS_RE = re.compile(rb'^\s*items\s+"', re.MULTILINE)
_STRUCT_CHARACTERS_RE = re.compile(rb'^\s*characters\s+"', re.MULTILINE)
_STRUCT_AREAS_RE = re.compile(rb'^\s*areas\s+"[^"\n]+"', re.MULTILINE)


def _is_object_only_zone(data):
    """True for a zone file that legitimately contains no rooms at all.

    Some LPC zones are object-only: tangmen is just obj/feidao.c and
    obj/jili.c, so its converted output has a `zones` block plus `items` blocks
    and nothing else.  Such a file is valid - Elias parses it and
    Kantele.World.Loader.load/1 loads the whole world with it in place.

    The test is deliberately narrow so that a converter which dropped *every*
    room still fails: the file must have a `zones` block, zero `rooms` AND zero
    `room_exits` blocks, and at least one `items`/`characters` block as proof the
    converter actually ran.  A file with only a `zones` block (fixture
    22_bad_integrity_zero_rooms) therefore still fails, and so does one with
    rooms but no room_exits (fixture 21) or exits without rooms.
    """
    if not _STRUCT_ZONE_RE.search(data):
        return False
    if _INTEGRITY_ROOMS_RE.search(data) or _INTEGRITY_EXITS_RE.search(data):
        return False
    return bool(_STRUCT_ITEMS_RE.search(data) or _STRUCT_CHARACTERS_RE.search(data))


def _is_area_overlay_zone(data):
    """True for a runtime area-data overlay written by Kantele.World.AreaStore.

    A6 persistence writes ``data/area_data/<zone>.ucl`` with a `zones` metadata
    block plus top-level `areas` blocks and no rooms.  Elias parses that file
    and Kantele.World.Loader.load/1 merges its areas after the main world files,
    so it is a legitimate room-less UCL document.  The test stays narrow: no
    rooms, no room_exits, at least one top-level `areas` block, and a `zones`
    block.  A file with only `zones` still fails, as do partial room/exit pairs.
    """
    if not _STRUCT_ZONE_RE.search(data):
        return False
    if _INTEGRITY_ROOMS_RE.search(data) or _INTEGRITY_EXITS_RE.search(data):
        return False
    return bool(_STRUCT_AREAS_RE.search(data))


def _is_roomless_zone(data):
    """True for either sanctioned room-less document: object-only or area overlay."""
    return _is_object_only_zone(data) or _is_area_overlay_zone(data)


# Chars: horizontal whitespace [ \t], NOT \s (that was the .exs defect).
_CHARS_DOUBLE_BRACE_RE = re.compile(rb'^[ \t]*}[ \t]*}', re.MULTILINE)
_CHARS_TRAILING_COMMA_RE = re.compile(rb',[ \t]*}', re.MULTILINE)

# Raw Python repr leaking into UCL values, e.g. accept = [{'kind': 'item_name'}].
# UCL always writes `key = value` with double quotes, so a single-quoted token
# directly after `[` or `{`, or a `'key': 'value'` pair, can only be str(dict)/str(list).
_PY_REPR_RE = re.compile(rb"[\[{]\s*'|'[^'\n]*'\s*:\s*'")


# A quoted value elias 0.2.8 cannot lex: a digit sitting immediately before a
# comma.  elias's Word regex omits the comma from its exclusion set, so leex
# normally swallows "a," into one word token, but a digit terminates the word
# and the comma then becomes a standalone `comma` token, which the grammar's
# `words` rules cannot consume.  Elias.parse/1 then fails with
# `syntax error before: ', ['","']`, and the whole world fails to boot.
# Measured: "(: a, 'b' :)" and "(: a_b, 'c' :)" parse; "(: a1, 'b' :)" and
# "(: ask_me_1, 'b' :)" do not.
_ELIAS_UNLEXABLE_RE = re.compile(rb'"[^"\n]*[0-9],[^"\n]*"')


# Bare-word alternative lists such as `id = [a.items.b.id, a.items.c.id]` are
# rejected by elias 0.2.8: its Word regex includes `,` and excludes whitespace,
# so `a.items.b.id,` (with a space after the comma) becomes ONE word token and
# the next identifier has no `comma` token before it -> `syntax error before:
# ['"a.items.c.id,"']`.  The converter/loader expects NO space after each comma
# (`[a.items.b.id,a.items.c.id]`), which elias lexes as a single word whose
# comma-separated candidates are split by Loader.load_room_items/1.
_ELIAS_COMMA_SPACE_ARRAY_RE = re.compile(
    rb"\[[^\]\n]*?\b[A-Za-z_][A-Za-z_.]*,\s+[A-Za-z_][A-Za-z_.]*"
)


# A key elias cannot lex.  elias_parser.yrl only accepts
# `assignment -> word equality ...` and leex splits a key on digits
# (Word excludes 0-9; Digit = [0-9]+ is its own token), so `hole6 = rooms.b.id`
# dies with `syntax error before: ', ['"6"']`.  Values are unaffected
# (`rooms.lockroom6.id` is fine), so only assignment keys are checked.
# Measured: hole / hole_ -> OK; hole6 / hole_6 / 6hole -> all fail.
_ELIAS_BAD_KEY_RE = re.compile(rb"^\s*[A-Za-z_][A-Za-z_0-9]*[0-9][A-Za-z_0-9]*\s*=",
                               re.MULTILINE)


# A backslash immediately followed by whitespace inside a quoted value.  elias's
# `words` rules only cover `back_slash word` and `back_slash quotes`, so a
# backslash before a space (or at end of line) has no production and the parse
# aborts with `syntax error before: ', ['" "']'` - the space the backslash was
# hiding.  This bit mingjiao/miaorenbuluo.c, whose @TEXT block ends a line with
# a continuation backslash; the converter was emitting `kou\ zhong` because it
# collapsed the newline to a space before removing the continuation.
# Measured: "a\ b" and "a\" both fail; "a\bcd" and a plain space are fine.
# Note: a valid escaped quote `\"` mid-string (e.g. `说"你好"`) is legal UCL and
# loads fine in-game; only a backslash *before whitespace* (the LPC line-continuation
# bug, fixture 46) is a genuine defect.  Do NOT match trailing `\"` (escaped quote)
# or we get false positives on real-world files like liuxi.ucl / clone_lib.ucl.
_ELIAS_STRAY_BACKSLASH_RE = re.compile(rb'"[^"\n]*\\[ \t][^"\n]*"')


# ---------------------------------------------------------------------------
# Output helpers: UTF-8 bytes plus a single LF (never CRLF on Windows).
# ---------------------------------------------------------------------------
def _out(text):
    sys.stdout.buffer.write((text + "\n").encode("utf-8"))
    sys.stdout.buffer.flush()


def _err(text):
    sys.stderr.buffer.write((text + "\n").encode("utf-8"))
    sys.stderr.buffer.flush()


# ---------------------------------------------------------------------------
# 1. Encoding
# ---------------------------------------------------------------------------
def check_encoding(data):
    violations = []
    try:
        data.decode("utf-8")
    except UnicodeDecodeError:
        violations.append("not valid UTF-8")
    if data.startswith(b"\xef\xbb\xbf"):
        violations.append("UTF-8 BOM not allowed")
    if data.startswith(b"\xff\xfe"):
        violations.append("UTF-16LE BOM not allowed")
    if b"\r" in data:
        violations.append("CR found, LF-only required")

    if violations:
        return (False, "; ".join(violations))
    return (True, None)


# ---------------------------------------------------------------------------
# 2. Syntax: minimal recursive-descent UCL parser.
#
# Grammar subset (as emitted by scripts/lpc_converter.py):
#   document  := block*
#   block     := IDENT STRING? '{' members '}'
#   members   := ( IDENT '=' value )*
#   value     := STRING | NUMBER/bare-ident | array | inline-object
#   array     := '[' ( value (',' value)* ','? )? ']'
#   object    := '{' members '}'
# Comments are '#' to end of line.  A closing brace may be glued to a value.
# ---------------------------------------------------------------------------
class UCLSyntaxError(Exception):
    def __init__(self, line, message):
        super().__init__(message)
        self.line = line
        self.message = message


_WHITESPACE = " \t\r\f\v"
_SPECIAL = set('{}[]=,"#')


class _Scanner:
    def __init__(self, text):
        self.s = text
        self.i = 0
        self.n = len(text)
        self.line = 1

    def _skip_ws(self):
        while self.i < self.n:
            c = self.s[self.i]
            if c == "\n":
                self.line += 1
                self.i += 1
            elif c in _WHITESPACE:
                self.i += 1
            elif c == "#":
                while self.i < self.n and self.s[self.i] != "\n":
                    self.i += 1
            else:
                return

    def peek(self):
        self._skip_ws()
        if self.i >= self.n:
            return None
        return self.s[self.i]

    def at_end(self):
        self._skip_ws()
        return self.i >= self.n

    def expect(self, ch):
        self._skip_ws()
        if self.i >= self.n or self.s[self.i] != ch:
            raise UCLSyntaxError(self.line, "expected '%s'" % ch)
        self.i += 1

    def read_bare(self, what):
        self._skip_ws()
        start = self.i
        while self.i < self.n:
            c = self.s[self.i]
            if c == "\n" or c in _WHITESPACE or c in _SPECIAL:
                break
            self.i += 1
        if self.i == start:
            raise UCLSyntaxError(self.line, "expected %s" % what)
        return self.s[start:self.i]

    def read_string(self):
        self._skip_ws()
        if self.i >= self.n or self.s[self.i] != '"':
            raise UCLSyntaxError(self.line, "expected string")
        self.i += 1
        while self.i < self.n:
            c = self.s[self.i]
            if c == "\\":
                self.i += 1
                if self.i < self.n:
                    if self.s[self.i] == "\n":
                        self.line += 1
                    self.i += 1
                continue
            if c == '"':
                self.i += 1
                return
            if c == "\n":
                raise UCLSyntaxError(self.line, "unterminated string")
            self.i += 1
        raise UCLSyntaxError(self.line, "unterminated string")


def _parse_block(sc):
    sc.read_bare("block name")
    if sc.peek() == '"':
        sc.read_string()
    sc.expect("{")
    _parse_members(sc)
    sc.expect("}")


def _parse_members(sc):
    while True:
        ch = sc.peek()
        if ch is None:
            raise UCLSyntaxError(sc.line, "unexpected end of file, missing '}'")
        if ch == "}":
            return
        sc.read_bare("member key")
        sc.expect("=")
        _parse_value(sc)
        # Elias UCL does NOT accept commas between members of an inline mapping.
        # Only top-level block members and array elements may be comma-separated.
        # We deliberately do NOT consume a trailing ',' here.


def _parse_value(sc):
    ch = sc.peek()
    if ch is None:
        raise UCLSyntaxError(sc.line, "unexpected end of file, expected value")
    if ch == '"':
        sc.read_string()
    elif ch == "[":
        _parse_array(sc)
    elif ch == "{":
        sc.expect("{")
        _parse_members(sc)
        sc.expect("}")
    else:
        sc.read_bare("value")


def _parse_array(sc):
    sc.expect("[")
    while True:
        ch = sc.peek()
        if ch is None:
            raise UCLSyntaxError(sc.line, "unexpected end of file, missing ']'")
        if ch == "]":
            sc.expect("]")
            return
        _parse_value(sc)
        ch = sc.peek()
        if ch == ",":
            sc.expect(",")
        elif ch == "]":
            sc.expect("]")
            return
        else:
            raise UCLSyntaxError(sc.line, "expected ',' or ']'")


def _parse_document(text):
    sc = _Scanner(text)
    # A leading UTF-8 BOM decodes to U+FEFF; Elias parses such files, so accept it.
    if sc.i < sc.n and sc.s[sc.i] == "\ufeff":
        sc.i += 1
    while not sc.at_end():
        _parse_block(sc)


def _line_of_offset(data, offset):
    return data[:offset].count(b"\n") + 1


def check_syntax(data):
    try:
        text = data.decode("utf-8")
    except UnicodeDecodeError as exc:
        line = _line_of_offset(data, exc.start)
        return (False, "cannot decode as UTF-8 (line %d)" % line)

    try:
        _parse_document(text)
    except UCLSyntaxError as exc:
        return (False, "%s (line %d)" % (exc.message, exc.line))
    except RecursionError:
        return (False, "nesting too deep (line 1)")
    except Exception as exc:  # never leak a traceback
        return (False, "parse error: %s" % exc)
    return (True, None)


# ---------------------------------------------------------------------------
# 3. Structure
# ---------------------------------------------------------------------------
def check_structure(data):
    if _is_roomless_zone(data):
        # A room-less zone: only the `zones` block is required.
        return (True, None)
    missing = []
    if not _STRUCT_ZONE_RE.search(data):
        missing.append("zones")
    if not _STRUCT_ROOMS_RE.search(data):
        missing.append("rooms")
    if not _STRUCT_EXITS_RE.search(data):
        missing.append("room_exits")
    if missing:
        return (False, "missing " + ", ".join(missing))
    return (True, None)


# ---------------------------------------------------------------------------
# 4. Integrity
# ---------------------------------------------------------------------------
def check_integrity(data):
    rooms = len(_INTEGRITY_ROOMS_RE.findall(data))
    exits = len(_INTEGRITY_EXITS_RE.findall(data))
    if _is_roomless_zone(data):
        return (True, None)
    if rooms == exits and rooms > 0:
        return (True, None)
    if rooms == 0:
        return (False, "no rooms defined")
    return (False, "rooms(%d) != room_exits(%d)" % (rooms, exits))


# ---------------------------------------------------------------------------
# 5. Chars + Elias-compatibility
# ---------------------------------------------------------------------------
def check_chars(data):
    issues = []
    # 无 room 的文档（zones + items/characters 的纯物件库区，或 zones + areas 的
    # 运行期 area overlay）豁免两条启发式规则，因为它们描述的是「转换器输出布局」：
    #   1. `} }` / `} },`：内联对象作为数组元素时的合法收尾，例如
    #        inquiries = [
    #          { key = "x" value = {
    #            kind = "a"
    #          } },
    #        ]
    #      clone_lib.ucl 有 358 处（300 带逗号 + 58 不带）。实测 Elias.parse/1
    #      接受（顶层键 = [:characters, :items, :zones]），本校验器自己的 Syntax
    #      检查也接受；只有这条字符级启发式会误报。
    #   2. `$N` / `$n`：ex 引擎仍在一等使用这些 LPC 占位符 ——
    #      RoomActions.Helpers.broadcast_vision/3 做 String.replace(template,
    #      "$N", "{npc}")，Combat.Messages.interpolate/2 同时替换 $N/$n。
    #      clone_lib 的 msg_one 是照抄 LPC masterd.c 的演示文案，不是转换器泄漏。
    roomless = _is_roomless_zone(data)
    if not roomless and _CHARS_DOUBLE_BRACE_RE.search(data):
        issues.append("double closing brace")
    if _CHARS_TRAILING_COMMA_RE.search(data):
        issues.append("trailing comma before }")
    if data.count(b'"') % 2 != 0:
        issues.append("unpaired double quote")
    # Elias parser issues that Python validator doesn't catch but elias chokes on:
    # - $N / $n placeholders not replaced by converter (must be {npc} / {name})
    # - [ ] inside quoted strings (elias chokes; converter should emit ( ) )
    if not roomless and b'$N' in data:
        issues.append("raw $N placeholder (should be {npc})")
    if not roomless and b'$n' in data:
        issues.append("raw $n placeholder (should be {name})")
    # Check for [ ] inside quoted strings (elias parser error "syntax error before: [")
    if _has_brackets_in_strings(data):
        issues.append("square brackets inside strings (elias parser rejects them)")
    # Check for duplicate keys in room_exits blocks (elias merges them into arrays,
    # causing String.split to fail on arrays like ["rooms.a.id", "rooms.b.id"])
    dup = _find_duplicate_exit_keys(data)
    if dup:
        for room, keys in dup.items():
            for k in keys:
                issues.append("duplicate exit key '%s' in room_exits '%s'" % (k, room))
    # Check for raw Python repr leaking into UCL (e.g. accept = [{'kind': 'item_name'}]).
    # UCL objects always use `key = value` with double quotes; a single-quoted token
    # right after `[`/`{`, or a `'k': 'v'` pair, can only come from str(dict)/str(list).
    code_only = _strip_comments(data)
    if _PY_REPR_RE.search(code_only):
        line, snippet = _find_python_repr(data)
        issues.append("raw Python repr inside UCL value at line %s (converter leaked "
                      "str(dict)/str(list)): %s" % (line, snippet))
    # Check for a quoted value that elias cannot lex.  elias 0.2.8 lexes with
    #     Word = [^0-9{}\*\/#\n\[\]=\s'":\;\\-]+
    # which does NOT exclude a comma, so leex's longest match swallows "a," into
    # one word token.  A digit breaks that run, the comma then lexes as its own
    # `comma` token, and elias_parser.yrl has no `words -> comma ...` rule, so
    # Elias.parse/1 dies with `syntax error before: ', ['","']`.  This bit
    # xiangyang/wuxiuwen.c, whose inquiry values are "(: ask_me_1, 'weibo' :)".
    if _ELIAS_UNLEXABLE_RE.search(code_only):
        line, snippet = _find_elias_unlexable(data)
        issues.append("elias-unlexable value at line %s (digit immediately before a "
                      "comma inside a quoted value): %s" % (line, snippet))
    # Space after comma inside a bare-word alternative list ([a.id, b.id]).
    # Elias 0.2.8 swallows the trailing comma into the preceding word token.
    m = _ELIAS_COMMA_SPACE_ARRAY_RE.search(code_only)
    if m:
        issues.append("elias-unlexable bare-word array at line %s (remove spaces "
                      "after commas inside [...]): %s" %
                      (_line_of_offset(data, m.start()), m.group(0).strip()))
    # Check for an assignment key elias cannot lex.  elias_parser.yrl only accepts
    # `assignment -> word equality ...` and leex splits keys on digits (Word
    # excludes 0-9, Digit = [0-9]+ is a separate token), so `hole6 = rooms.b.id`
    # dies with `syntax error before: ', ['"6"']`.  This bit huashan/s.c, whose
    # exits are literally named "hole1".."hole6".  Values are unaffected
    # (`rooms.lockroom6.id` parses), so only keys are checked.
    if _ELIAS_BAD_KEY_RE.search(code_only):
        line, snippet = _find_elias_bad_key(data)
        issues.append("elias-unlexable key at line %s (a UCL key may not contain a "
                      "digit; elias lexes it as word+digit): %s" % (line, snippet))
    if _ELIAS_STRAY_BACKSLASH_RE.search(code_only):
        line, snippet = _find_elias_stray_backslash(data)
        issues.append("stray backslash before whitespace at line %s (LPC line "
                      "continuation not folded; elias cannot lex it): %s" % (line, snippet))
    if issues:
        return (False, "; ".join(issues))
    return (True, None)


def _find_elias_bad_key(data):
    """Return (line, snippet) for the first digit-bearing UCL key, else None."""
    m = _ELIAS_BAD_KEY_RE.search(_strip_comments(data))
    if not m:
        return None
    return (_line_of_offset(data, m.start()), m.group(0).strip())


def _find_elias_stray_backslash(data):
    """Return (line, snippet) for the first backslash-before-space value."""
    m = _ELIAS_STRAY_BACKSLASH_RE.search(_strip_comments(data))
    if not m:
        return None
    return (_line_of_offset(data, m.start()), m.group(0).strip())


def _find_elias_unlexable(data):
    """Return (line, snippet) for the first elias-unlexable value, else None."""
    m = _ELIAS_UNLEXABLE_RE.search(_strip_comments(data))
    if not m:
        return None
    return (_line_of_offset(data, m.start()), m.group(0).strip())


def check_elias_strings(data):
    """Reject double-quoted strings that Elias' lexer/grammar cannot accept.

    The hand-written ``read_string`` above is deliberately lenient (it treats
    ``\\`` as a generic escape and even allows a backslash-newline line
    continuation).  ``elias_lexer.xrl`` + ``elias_parser.yrl`` are stricter:

      * ``BackSlash`` is its own token and ``Word`` excludes it, so the only
        legal in-string uses are ``back_slash quotes`` (\\" or \\') and
        ``back_slash word`` (\\n, \\t, ...).  A *double* backslash therefore
        has no matching production -> syntax error.
      * ``words`` has no ``newline`` production, so a real newline inside a
        double-quoted string is a syntax error.  A backslash immediately
        followed by a newline is the same failure (``back_slash`` then
        ``newline``), and it is how a botched ``\\\\n`` -> newline rewrite
        shows up on disk.
      * ``Word`` also excludes ``[`` and ``]``, and ``words`` has no
        ``array_open`` / ``array_close`` production -> a literal bracket
        inside a string is a syntax error too.
      * Arrays cannot end with a comma: ``array_inner -> array_value comma
        array_inner`` requires another value after the comma, so ``, ]``
        has no production.

    All of these made ``data/world/hengyang.ucl`` fail world load on
    2026-10-21 while this validator stayed green, so the rules live here too.

    ``#`` line comments and ``/* */`` block comments are skipped, and a ``#``
    inside a string is *not* a comment (Elias allows ``pound`` in ``words``,
    e.g. suzhou's ASCII-art ``lian``).
    """
    i, n, line = 0, len(data), 1
    in_string = False
    last_significant = b""
    while i < n:
        c = data[i:i + 1]
        if in_string:
            if c == b'"':
                in_string = False
                last_significant = c
                i += 1
                continue
            if c == b"\\":
                nxt = data[i + 1:i + 2]
                if nxt == b"\n":
                    return (False, "line %d: backslash at end of line inside string "
                                   "(elias has no line continuation)" % line)
                if nxt == b"\\":
                    return (False, "line %d: double backslash inside string "
                                   "(elias lexer rejects '\\\\\\\\')" % line)
                if nxt == b"\r":
                    return (False, "line %d: CR after backslash inside string" % line)
                i += 2
                continue
            if c == b"\n":
                return (False, "line %d: raw newline inside double-quoted string" % line)
            if c == b"\r":
                return (False, "line %d: raw CR inside double-quoted string" % line)
            if c in (b"[", b"]", b";"):
                return (False, "line %d: literal '%s' inside double-quoted string "
                               "(elias lexer treats it as a bracket/semicolon token, "
                               "which the string grammar has no production for)"
                        % (line, c.decode()))
            i += 1
            continue

        # outside a string
        if c == b'"':
            in_string = True
            last_significant = c
            i += 1
            continue
        if c == b"#":
            j = data.find(b"\n", i)
            i = n if j < 0 else j
            continue
        if c == b"/" and data[i + 1:i + 2] == b"*":
            j = data.find(b"*/", i + 2)
            if j < 0:
                return (False, "line %d: unterminated block comment" % line)
            line += data.count(b"\n", i, j)
            i = j + 2
            continue
        if c == b"]" and last_significant == b",":
            return (False, "line %d: trailing comma before ']' "
                           "(elias array grammar needs a value after every comma)" % line)
        if c == b"\n":
            line += 1
            i += 1
            continue
        if c not in (b" ", b"\t", b"\r"):
            last_significant = c
        i += 1
    if in_string:
        return (False, "line %d: unterminated double-quoted string" % line)
    return (True, None)


def _strip_comments(data):
    """Blank out `#` comment tails while preserving byte offsets and line numbers.

    The converter documents skipped/unparseable constructs with `#` comments that
    quote the very text it refused to emit, so a text-level scan must not look at
    comment content.  Each stripped byte becomes a space, so every offset and
    1-based line number still refers to the original data.
    """
    out = bytearray(data)
    # 用累加偏移而不是 data.find(line)：同一行注释在文件里出现多次时
    # find 只会命中第一处，后面的同名行不会被剥离（误报 elias-unlexable）。
    offset = 0
    for line in data.split(b"\n"):
        hash_at = line.find(b"#")
        if hash_at != -1:
            for pos in range(offset + hash_at, offset + len(line)):
                if out[pos] != 0x0A:
                    out[pos] = 0x20
        offset += len(line) + 1
    return bytes(out)


def _find_python_repr(data):
    """Return (line, snippet) for the first raw Python repr leak, else None."""
    m = _PY_REPR_RE.search(_strip_comments(data))
    if not m:
        return None
    return (_line_of_offset(data, m.start()), m.group(0).strip())


def _has_brackets_in_strings(data):
    """Return True if any quoted string contains [ or ] not part of array/object syntax.

    We scan through the file tracking whether we're inside a string literal.
    Only brackets inside string literals are problematic for elias.
    """
    i = 0
    n = len(data)
    in_string = False
    brace_depth = 0
    bracket_depth = 0
    while i < n:
        c = data[i]
        if c == 0x22:  # "
            if not in_string:
                in_string = True
                i += 1
                continue
            # potential end of string
            # check if escaped
            if i > 0 and data[i-1] == 0x5c:  # \
                # check if the backslash itself is escaped
                j = i - 2
                escaped = False
                while j >= 0 and data[j] == 0x5c:
                    escaped = not escaped
                    j -= 1
                if escaped:
                    in_string = False
            else:
                in_string = False
            i += 1
            continue
        if in_string:
            if c == 0x5b or c == 0x5d:  # [ or ]
                return True
        else:
            # Track bracket/brace depth for array/object context (not strictly needed
            # since we only care about in_string, but kept for clarity)
            pass
        i += 1
    return False


def _find_duplicate_exit_keys(data):
    """Return dict of room_id -> list of duplicate exit direction keys found in room_exits blocks.

    Returns empty dict if no duplicates found.
    """
    text = data.decode("utf-8", errors="replace")
    lines = text.split("\n")
    duplicates = {}
    in_exits = False
    current_room = None
    keys = {}

    for line in lines:
        m = re.match(r'\s*room_exits\s+"([^"]+)"', line)
        if m:
            if current_room and keys:
                # check for duplicates before starting new room
                dups = [k for k, v in keys.items() if v > 1]
                if dups:
                    duplicates[current_room] = dups
            current_room = m.group(1)
            keys = {}
            continue
        if current_room:
            m = re.match(r'\s*(\S+)\s*=', line)
            if m:
                key = m.group(1).strip()
                keys[key] = keys.get(key, 0) + 1
            if '}' in line and '{' not in line:
                # closing brace of room_exits block
                dups = [k for k, v in keys.items() if v > 1]
                if dups:
                    duplicates[current_room] = dups
                current_room = None
                keys = {}
    return duplicates


# ---------------------------------------------------------------------------
# Runner
# ---------------------------------------------------------------------------
def _run_checks(data):
    # Structure/Integrity/Chars search line-anchored patterns; a leading UTF-8
    # BOM would sit before `zones` on line 1 and hide it.  The BOM itself is
    # still reported by the Encoding check, so strip it for the others.
    body = data[3:] if data.startswith(b"\xef\xbb\xbf") else data

    checks = [
        ("Encoding", check_encoding, data),
        ("Syntax", check_syntax, data),
        ("Structure", check_structure, body),
        ("Integrity", check_integrity, body),
        ("Chars", check_chars, body),
    ]
    failures = []
    for name, fn, payload in checks:
        try:
            ok, detail = fn(payload)
        except Exception as exc:  # a check must never crash the tool
            ok, detail = False, "internal error: %s" % exc
        if not ok:
            failures.append((name, detail))
    # Elias-string incompatibilities (backslash-EOL, double backslash, raw CR/NF/
    # bracket inside a quoted string, ...) are folded into the Chars check.  They
    # are character-level string-content issues; the contracted 5-check contract
    # names only Encoding/Syntax/Structure/Integrity/Chars, so they must not be
    # reported under a sixth, undocumented name.  Coverage is preserved.
    try:
        elias_ok, elias_detail = check_elias_strings(body)
    except Exception as exc:
        elias_ok, elias_detail = False, "internal error: %s" % exc
    if not elias_ok:
        merged = False
        for idx, (name, detail) in enumerate(failures):
            if name == "Chars":
                failures[idx] = (name, detail + "; " + elias_detail)
                merged = True
                break
        if not merged:
            failures.append(("Chars", elias_detail))
    return failures


def main(argv):
    if len(argv) != 1:
        _err("usage: python scripts/validate_ucl.py <file.ucl>")
        return 2

    path = argv[0]
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        _err("\u274c IO: cannot read %s" % path)
        return 1

    failures = _run_checks(data)

    if not failures:
        _out("\u2705 All checks passed: %s" % path)
        return 0

    for name, detail in failures:
        _out("\u274c %s: %s" % (name, detail))
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
