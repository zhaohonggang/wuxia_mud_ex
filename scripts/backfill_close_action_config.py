#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
数据驱动试点（close）backfill：把 5 个 `do_close` handler 的配置（含全部中文文案）
从 `.ex` 表下沉到 `data/world/*.ucl` 的房间 `action_config` 字段。

对应房间 / 字段：
  guanwai:xiuxishi   d/guanwai/xiuxishi.c   do_close（双向门，立即关）
  huashan:xiuxishi   d/huashan/xiuxishi.c   do_close（双向门，立即关）
  foshan:pm_restroom d/foshan/pm_restroom.c do_close（wiz_level>=3，单向）
  lingxiao:gate      d/lingxiao/gate.c      do_close（吊桥，2 秒后关）
  shaolin:smdian     d/shaolin/smdian.c     do_close（山门，2 秒后关）

UCL 形状（房间块内，字段说明见 `Kantele.World.RoomActions.CloseAction`）：
  action_config = {
    close = {
      args = ["men", "door"]          # 缺省 = 不校验参数
      check = "arg_first"             # 或 "open_first"（LPC 守卫顺序）
      dir = "north"
      already_closed = "..."
      wrong_arg = "..."
      wiz_level = 3                   # 可选
      mode = "now"                    # 或 "after"
      vision = "..."                  # mode=now
      neighbor_room / neighbor_dir / neighbor_notice   # 可选（mode=now）
      delay_ms = 2000                 # mode=after
      timer_key = "exit_timer:..."
      called = "..."
      callbacks = [ { room = "..." dir = "..." notice = "..." } ... ]
    }
  }

门禁：dry-run → 备份 → 写盘(newline="") → validate_ucl → 幂等复跑 0 待改。

用法：
  python scripts/backfill_close_action_config.py          # dry-run
  python scripts/backfill_close_action_config.py --apply  # 真正写盘
"""
import os
import re
import shutil
import subprocess
import sys
from datetime import datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA_WORLD = os.path.join(ROOT, "data", "world")
VALIDATE = os.path.join(ROOT, "scripts", "validate_ucl.py")

# 注意：Python 普通字符串里 \\n 才是写进 UCL 的两个字符 `\n`（elias 转义）。
BLOCKS = {
    "guanwai.ucl": [
        (
            "xiuxishi",
            r'''  action_config = {
    close = {
      args = ["men", "door"]
      check = "arg_first"
      dir = "north"
      already_closed = "门已经是关着的了。\n"
      wrong_arg = "你要关什么？\n"
      mode = "now"
      vision = "{npc}轻手轻脚的把门关上了。\n"
      neighbor_room = "guanwai:jingxiu"
      neighbor_dir = "south"
      neighbor_notice = "门被人从里面关上了了。\n"
    }
  }''',
        )
    ],
    "huashan.ucl": [
        (
            "xiuxishi",
            r'''  action_config = {
    close = {
      args = ["men", "door"]
      check = "arg_first"
      dir = "west"
      already_closed = "门已经是关着的了。\n"
      wrong_arg = "你要关什么？\n"
      mode = "now"
      vision = "{npc}一伸手，把门关上了。\n"
      neighbor_room = "huashan:xiaolu2"
      neighbor_dir = "east"
      neighbor_notice = "门被人从里面关上了。\n"
    }
  }''',
        )
    ],
    "foshan.ucl": [
        (
            "pm_restroom",
            r'''  action_config = {
    close = {
      check = "open_first"
      dir = "south"
      wiz_level = 3
      already_closed = "门已经是关着的了。\n"
      mode = "now"
      vision = "{npc}顺手一带，将通向拍卖后厅的小门关上了。\n"
    }
  }''',
        )
    ],
    "lingxiao.ucl": [
        (
            "gate",
            r'''  action_config = {
    close = {
      args = ["bridge", "south"]
      check = "open_first"
      dir = "south"
      already_closed = "吊桥已经是关着的了。\n"
      wrong_arg = "你要关什么？\n"
      mode = "after"
      delay_ms = 2000
      timer_key = "exit_timer:close_bridge"
      called = "{npc}朝凌霄弟子招了一下手，几位弟子点了点头，上前将吊桥吊了上去。\n"
      callbacks = [
        { room = "lingxiao:gate" dir = "south" notice = "几位凌霄弟子上前把吊桥关了起来。\n" },
        { room = "lingxiao:shanya" dir = "north" notice = "只听“嘎嘎嘎嘎”几声，吊桥又被关了起来。\n" }
      ]
    }
  }''',
        )
    ],
    "shaolin.ucl": [
        (
            "smdian",
            r'''  action_config = {
    close = {
      args = ["gate", "south"]
      check = "open_first"
      dir = "south"
      already_closed = "大门已经是关着的了。\n"
      wrong_arg = "你要关什么？\n"
      mode = "after"
      delay_ms = 2000
      timer_key = "exit_timer:close_gate"
      called = "{npc}朝着僧兵点了点头。\n"
      callbacks = [
        { room = "shaolin:smdian" dir = "south" notice = "僧兵上前把大门关了起来。\n" },
        { room = "shaolin:guangchang1" dir = "north" notice = "只听乒地一声，里面有人把大门关上了。\n" }
      ]
    }
  }''',
        )
    ],
}


def _strip_strings(line):
    """去掉双引号字符串（含转义），避免文案里的 { } 影响括号计数。"""
    return re.sub(r'"(?:\\.|[^"\\])*"', '""', line)


def find_room_block(lines, room_key):
    """返回 `rooms "<room_key>" {` 的起始行号与块尾 `}` 的行号（0-based）。

    用**括号深度**定位块尾，不能找「4 空格缩进的 `}`」：部分房间块内嵌的
    `behavior_config = { weapon_gate = { ... } }` 结束行也是 4 空格缩进
    （如 lingxiao:gate），按缩进找会插进内层 map 里。
    """
    header = '    rooms "%s" {' % room_key
    start = None
    for i, line in enumerate(lines):
        if line.rstrip("\r\n") == header:
            start = i
            break
    if start is None:
        raise SystemExit("找不到房间块：%s" % room_key)

    depth = 0
    for j in range(start, len(lines)):
        clean = _strip_strings(lines[j]).split("#", 1)[0]
        depth += clean.count("{") - clean.count("}")
        if j > start and depth == 0:
            return start, j
    raise SystemExit("房间块 %s 括号不闭合" % room_key)


def process(apply):
    changed = 0
    for fname, items in BLOCKS.items():
        path = os.path.join(DATA_WORLD, fname)
        with open(path, "r", encoding="utf-8", newline="") as f:
            text = f.read()
        lines = text.split("\n")
        for room_key, block in items:
            start, end = find_room_block(lines, room_key)
            body = "\n".join(lines[start:end])
            if "action_config = {" in body:
                print("[skip] %s %s 已有 action_config" % (fname, room_key))
                continue
            print("[%s] %s %s: 在块尾插入 action_config（%d 行）" % (
                "apply" if apply else "dry-run", fname, room_key, block.count("\n") + 1))
            changed += 1
            if apply:
                lines[end:end] = block.split("\n")
                # 重新定位后续房间（行号已变化，重新解析）
                start, end = find_room_block(lines, room_key)
        if apply and changed:
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write("\n".join(lines))
            rc = subprocess.call([sys.executable, VALIDATE, path])
            if rc != 0:
                raise SystemExit("validate_ucl 失败：%s" % path)
    print("待改房间数：%d" % changed)


if __name__ == "__main__":
    apply = "--apply" in sys.argv
    if apply:
        stamp = datetime.now().strftime("%Y%m%d%H%M%S")
        for fname in BLOCKS:
            src = os.path.join(DATA_WORLD, fname)
            shutil.copy2(src, src + ".bak." + stamp)
        print("已备份到 *.ucl.bak.%s" % stamp)
    process(apply)
