#!/usr/bin/env python3
"""
审计 UCL 世界数据声明的 action 与 Elixir 注册表之间的缺口。

对照真实分派语义：
  - RoomActionDispatcher: UCL room.actions 的 handler 名 -> RoomActionHandlers.@registry[room_id][handler]
                          未命中时若 verb 命中 CommandVerbs 全局命令仍有兜底，否则落到 "What?"
  - NpcActionDispatcher:  UCL npc.meta.init.add_actions 的 verb -> NpcActionHandlers.@registry[room_id][verb]
                          未命中时还有 @global_verbs 与 CommandVerbs 全局命令兜底
  - ItemActionDispatcher: UCL item.meta.actions 的 handler 名 -> ItemActionHandlers.@registry[handler]

世界数据 JSON 由 MIX_ENV=test 下 Kantele.World.Loader.load() 导出，结构：
  {"rooms": [{"id", "actions": {verb: handler}}],
   "characters": [{"room_id", "name", "add_actions": [verb], "ask_topics", "ask_handler"}],
   "items": [{"id", "name", "actions": {verb: handler}}]}
"""

import argparse
import json
import re
import sys
from collections import defaultdict
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))

from analyze_registry_stats import (  # noqa: E402
    extract_block,
    strip_attr_prefix,
    parse_map_entries,
    extract_module_name,
)

ROOM_REGISTRY = REPO_ROOT / "lib/kantele/world/room_action_handlers.ex"
NPC_REGISTRY = REPO_ROOT / "lib/kantele/world/npc_action_handlers.ex"
ITEM_REGISTRY = REPO_ROOT / "lib/kantele/world/item_action_handlers.ex"
COMMANDS = REPO_ROOT / "lib/kantele/character/commands.ex"


def parse_flat_map(path, attr_name):
    """解析形如 @registry %{ "key" => {Mod, :run} } 的扁平注册表。"""
    content = path.read_text(encoding="utf-8")
    block = strip_attr_prefix(extract_block(content, attr_name))
    return {key: extract_module_name(value) for key, _, value in parse_map_entries(block)}


def parse_room_registry(path):
    """解析 RoomActionHandlers.@registry，展开 @pig_actions / @qiyuan_actions 引用。"""
    content = path.read_text(encoding="utf-8")
    sub_maps = {}
    for sub in ("pig_actions", "qiyuan_actions"):
        block = strip_attr_prefix(extract_block(content, sub))
        sub_maps[sub] = {
            key: extract_module_name(value)
            for key, _, value in parse_map_entries(block)
        }

    block = strip_attr_prefix(extract_block(content, "registry"))
    result = {}  # (room_id, handler) -> module
    for room_id, key_ref, value in parse_map_entries(block):
        if value.startswith("@"):
            handlers = sub_maps[value[1:]]
        elif key_ref is not None:
            handlers = sub_maps[key_ref]
        else:
            handlers = {
                h_key: extract_module_name(h_value)
                for h_key, _, h_value in parse_map_entries(value)
            }
        for handler, mod in handlers.items():
            result[(room_id, handler)] = mod
    return result


def parse_npc_registry(path):
    content = path.read_text(encoding="utf-8")
    result = {}  # (room_id, verb) -> module
    for room_id, _, value in parse_map_entries(strip_attr_prefix(extract_block(content, "registry"))):
        for verb, _, mod in parse_map_entries(value):
            result[(room_id, verb)] = extract_module_name(mod)
    global_verbs = {
        verb: extract_module_name(mod)
        for verb, _, mod in parse_map_entries(strip_attr_prefix(extract_block(content, "global_verbs")))
    }
    return result, global_verbs


def parse_command_verbs(path):
    verbs = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r'^\s*parse\(\s*"([^"]+)"', line)
        if m:
            verbs.add(m.group(1))
    return verbs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--world", default=str(REPO_ROOT / "tmp_registry_audit_world.json"))
    ap.add_argument("--markdown", action="store_true", help="输出可直接粘贴到文档的 Markdown 表格")
    args = ap.parse_args()

    world = json.loads(Path(args.world).read_text(encoding="utf-8"))
    room_reg = parse_room_registry(ROOM_REGISTRY)
    npc_reg, npc_global = parse_npc_registry(NPC_REGISTRY)
    item_reg = parse_flat_map(ITEM_REGISTRY, "registry")
    cmd_verbs = parse_command_verbs(COMMANDS)

    # ---- 1. Room actions ----
    ucl_rooms = {}  # (room_id, handler) -> verb
    for room in world["rooms"]:
        actions = room.get("actions") or {}
        if isinstance(actions, dict):
            for verb, handler in actions.items():
                ucl_rooms[(room["id"], handler)] = verb

    room_missing = sorted(
        (rid, handler, ucl_rooms[(rid, handler)])
        for rid, handler in ucl_rooms
        if (rid, handler) not in room_reg
    )
    room_missing_true = [(r, h, v) for r, h, v in room_missing if v not in cmd_verbs]
    room_missing_fallback = [(r, h, v) for r, h, v in room_missing if v in cmd_verbs]
    room_extra = sorted(set(room_reg) - set(ucl_rooms))

    # ---- 2. NPC add_actions ----
    ucl_npc = defaultdict(set)  # (room_id, verb) -> {npc names}
    for ch in world["characters"]:
        rid = ch.get("room_id")
        if not rid:
            continue
        for verb in ch.get("add_actions") or []:
            ucl_npc[(rid, verb)].add(ch.get("name") or ch.get("id"))

    # RoomActionDispatcher 先于 NpcActionDispatcher 执行：若同房间同 verb 已由
    # RoomActionHandlers 注册，NPC 侧未注册不构成实际缺口（如 lingzhou:yipinjieyin join）。
    room_verb_to_handler = {(rid, verb): handler for (rid, handler), verb in ucl_rooms.items()}
    npc_covered_by_room = sorted(
        (rid, verb, ", ".join(sorted(names)), room_verb_to_handler[(rid, verb)])
        for (rid, verb), names in ucl_npc.items()
        if (rid, verb) not in npc_reg
        and verb not in npc_global
        and verb not in cmd_verbs
        and (rid, verb) in room_verb_to_handler
        and (rid, room_verb_to_handler[(rid, verb)]) in room_reg
    )
    npc_missing = sorted(
        (rid, verb, ", ".join(sorted(names)))
        for (rid, verb), names in ucl_npc.items()
        if (rid, verb) not in npc_reg
        and verb not in npc_global
        and verb not in cmd_verbs
        and (rid, verb) not in {(r, v) for r, v, _, _ in npc_covered_by_room}
    )
    npc_fallback_global_cmd = sum(
        1 for (rid, verb) in ucl_npc
        if (rid, verb) not in npc_reg and verb not in npc_global and verb in cmd_verbs
    )
    npc_extra = sorted(set(npc_reg) - set(ucl_npc))

    # ---- 3. Item meta.actions ----
    ucl_item_handlers = set()
    for item in world["items"]:
        actions = item.get("actions") or []
        if isinstance(actions, dict):
            ucl_item_handlers.update(actions.values())
        elif isinstance(actions, list):
            for action in actions:
                if isinstance(action, dict):
                    handler = action.get("handler")
                    if handler:
                        ucl_item_handlers.add(handler)
                elif isinstance(action, str):
                    ucl_item_handlers.add(action)

    item_missing = sorted(ucl_item_handlers - set(item_reg))
    item_extra = sorted(set(item_reg) - ucl_item_handlers)

    # ---- Report ----
    print("=== 1. Room actions (handler 级) ===")
    print(f"UCL (room,handler): {len(ucl_rooms)} / {len({r for r, _ in ucl_rooms})} rooms")
    print(f"Registry (room,handler): {len(room_reg)} / {len({r for r, _ in room_reg})} rooms")
    print(f"未注册: {len(room_missing)}  (全局命令兜底 {len(room_missing_fallback)}, 完全无兜底 {len(room_missing_true)})")
    print(f"注册表多余/失效: {len(room_extra)}")
    print()
    print("--- ROOM_MISSING_TRUE ---")
    for rid, handler, verb in room_missing_true:
        print(f"| `{rid}` | `{handler}` | {verb} |")
    print()
    print("--- ROOM_MISSING_WITH_GLOBAL_FALLBACK ---")
    for rid, handler, verb in room_missing_fallback:
        print(f"| `{rid}` | `{handler}` | {verb} | {verb} |")
    print()
    print("--- ROOM_REGISTRY_EXTRA ---")
    for rid, handler in room_extra:
        print(f"| `{rid}` | `{handler}` |")

    print()
    print("=== 2. NPC add_actions (verb 级) ===")
    print(f"UCL (room,verb): {len(ucl_npc)}; Registry pairs: {len(npc_reg)}; @global_verbs: {sorted(npc_global)}; 全局命令: {len(cmd_verbs)}")
    print(f"未注册但命中全局命令: {npc_fallback_global_cmd}")
    print(f"未注册但由 RoomActionHandlers 先期拦截: {len(npc_covered_by_room)}")
    print(f"TRUE GAP (无注册表/@global_verbs/全局命令/房间handler): {len(npc_missing)}")
    print(f"注册表多余/漂移: {len(npc_extra)}")
    print()
    print("--- NPC_COVERED_BY_ROOM_HANDLER ---")
    for rid, verb, names, handler in npc_covered_by_room:
        print(f"| `{rid}` | {verb} | {names} | {handler} |")
    print()
    print("--- NPC_MISSING_TRUE ---")
    for rid, verb, names in npc_missing:
        print(f"| `{rid}` | {verb} | {names} |")
    print()
    print("--- NPC_REGISTRY_EXTRA ---")
    for rid, verb in npc_extra:
        print(f"| `{rid}` | {verb} |")

    print()
    print("=== 3. Item meta.actions (handler 级) ===")
    print(f"UCL handlers: {len(ucl_item_handlers)}; Registry: {len(item_reg)}")
    print(f"未注册: {item_missing}")
    print(f"注册表多余: {item_extra}")


if __name__ == "__main__":
    main()
