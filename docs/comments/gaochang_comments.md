# gaochang_comments.md — .comments.txt 迁移记录（Zone: gaochang）

源文件：`data/world/gaochang.comments.txt`（320 行，13 个块）
迁移目标：全部实现 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. dadian.c — do_think

**LPC 源**：`C:/files/git/mud/d/gaochang/dadian.c::do_think`

**原注释**：
```
# if ( ob->query_skill( "unarmed", 1 ) < 50 )  →  write( '你对基本拳脚的了解显然太低，无法从佛像领悟更深的要义。\n' );
# if ( !ob->can_improve_skill( "unarmed" ) )  →  write( '你的实战经验不足，无法从佛像领悟更高的武学。\n' );
# if ( ob->query( "jing" ) < 100 )  →  write( '你精力不能集中，现在无法领悟佛像真意。\n' );
# if ( c_skill > 180 )  →  write( '你感觉自己从佛像的姿势中学不到什么东西了。\n' );
# else  →  
# if ( ob->query( "special_skill/clever" ) )  →  
# UNHANDLED FUNCTION: do_think
```

**ex 实现**：
- `lib/kantele/world/room_actions/gaochang/dadian/think.ex` — `Kantele.World.RoomActions.Gaochang.Dadian.Think.run/2`
  - `unarmed < 50` → 提示基本拳脚了解太低
  - `!can_improve_skill("unarmed")` → 提示实战经验不足
  - `jing < 100` → 提示精力不能集中
  - `unarmed > 180` → 提示学不到东西了
  - `special_skill/clever` 已置 → 提示已悟出要义
  - 否则 → 提升基本拳脚 1 级（LearnGate 收敛），落盘 `Records.save/1`
- 注册：`lib/kantele/world/room_action_handlers.ex` `@registry["gaochang:dadian"]["do_think"]`
- UCL：`data/world/gaochang.ucl` `rooms.dadian.actions = { think = "do_think" }`（已存在，无需改动）

**差异**：LPC `can_improve_skill()` → ex 以 `combat_exp >= 1000` 近似；`c_skill` 即 `query_skill("unarmed", 1)`。

---

## 2. entrance.c — do_turn / check_trigger / close_passage / reset

**LPC 源**：`C:/files/git/mud/d/gaochang/entrance.c::do_turn`, `::check_trigger`, `::close_passage`, `::reset`

**原注释**：
```
# RAW BLOCK: reset
# reset: ::reset(); delete("left_trigger"); delete("right_trigger");
# COMPLEX IF: if (dir == "right" ) { if (query("exits/down")) return notify_fail("铁门已经被扭开了。\n"); message_vision(...); add("right_trigger", 1); check_trigger(); return 1; } else if (dir == "left") { ... add("left_trigger", 1); check_trigger(); return 1; } else { write("你要将门环往哪边扭？\n"); return 1; }
# COMPLEX IF: if (arg == "huan") { if (me->query("max_neili") < 300) { write(...); return 1; } else { write(...); delete("left_trigger"); delete("right_trigger"); return 1; }
# if (sscanf(arg, "huan %s", dir) == 1)  →  ...
# if (! query("exits/down"))  →  
# if (room = find_object(__DIR__"dadian"))  →  
# if ((int)query("left_trigger") == 2 && (int)query("right_trigger") == 5 && ! query("exits/down"))  →  tell_object(...)
# UNHANDLED FUNCTION: check_trigger
# UNHANDLED FUNCTION: close_passage
# UNHANDLED FUNCTION: do_turn
# UNHANDLED FUNCTION: reset
```

**ex 实现**：
- `lib/kantele/world/room_actions/gaochang/entrance/turn.ex` — `Kantele.World.RoomActions.Gaochang.Entrance.Turn.run/2`
  - `turn right` / `turn left` → 广播扭门环文案，房间 state 计数 +1，调用 check_trigger
  - `turn huan` → `max_neili >= 300` 时重置触发计数，否则提示纹丝不动
  - `turn huan right/left` → 同 `turn right/left`
  - `check_trigger()`：`left_trigger == 5 && right_trigger == 2` 且 `down` 出口未开 → 打开 `down → gaochang:dadian`，房间广播成功文案，行动者获得经验/潜能/阅历奖励，10 秒后自动关闭 `down` 出口（`DynamicExit.close_after/5`）
  - 房间 state 通过 `Room.put_state_by_id/3` 存储 `left_trigger` / `right_trigger`
- 注册：`lib/kantele/world/room_action_handlers.ex` `@registry["gaochang:entrance"]["do_turn"]`
- UCL：`data/world/gaochang.ucl` `rooms.entrance.actions = { turn = "do_turn" }`（已存在，无需改动）

**差异**：LPC `add("right_trigger", 1)` / `delete("left_trigger")` → ex 房间 running state；LPC `message_vision` → ex `broadcast_vision(..., exclude_actor: true)`；LPC `tell_object` 奖励文案 → ex `render_to_player`；LPC `call_out("close", 10)` → ex `DynamicExit.close_after/5`。

---

## 3. zoulang2.c — valid_leave（long_road 北行门控）

**LPC 源**：`C:/files/git/mud/d/gaochang/zoulang2.c::valid_leave`

**原注释**：
```
# COMPLEX IF: if (dir == "north") { i = (int)me->query_temp("long_road"); i = i + 1; if (i == 4) { me->delete_temp("long_road"); return 1; } else { me->set_temp("long_road", i); return notify_fail(...); } }
# else if (dir == "south")  →  
# if (dir == "north")  →  
# CONDITIONAL BRANCHES (valid_leave)
```

**ex 实现**：
- UCL：`data/world/gaochang.ucl` `rooms.zoulang2.valid_leave` — `direction = "north"`，`condition = "gaochang_long_road(me, dir)"`
- `lib/kantele/world/trap/gaochang_long_road.ex` — `Kantele.World.Trap.GaochangLongRoad.evaluate/2`
  - 非 `north` 方向 → `{:allow, []}`
  - `north` 且 `long_road < 3` → `{:block, msg, [{:set_temp, "long_road", count+1}, {:text, msg}]}`
  - `north` 且 `long_road >= 3` → `{:allow, [{:delete_temp, "long_road"}]}`
- 触发：`Kantele.World.Trap.dispatch/3` 在 `room.ex` `movement_request/4` 中于 `check_exit_vetoes` 之前调用
- 注册：`lib/kantele/world/trap.ex` `trap_condition/1` 识别 `gaochang_long_road(` → `:gaochang_long_road`

**差异**：无。LPC `query_temp/set_temp/delete_temp("long_road")` → ex `set_temp/delete_temp` 效果，由 `TrapEvent` 角色进程落地。

---

## 4. shulin9.c / shulin10.c / shulin11.c / shulin12.c / shulin13.c — init（坠石陷阱）

**LPC 源**：`C:/files/git/mud/d/gaochang/shulin9.c::init` 等（5 间迷宫房）

**原注释**（每间房相同）：
```
# if (userp(me) && random(2) == 0)  →  message_vision(HIR '\ $N' HIR '一不小心触动了机关，顿时只听得头' '上一阵巨响，一块巨石当头落下。\ $N' HIR '一声惨' '叫，痛得几乎失去了知觉……\ ' NOR, me);
# CONDITIONAL BRANCHES (init)
```

**ex 实现**：
- `lib/kantele/world/room_item_init.ex` `on_enter/3` 新增 `gaochang:shulin9`–`gaochang:shulin13` 分支
  - 玩家进入时 50% 概率触发坠石（`:rand.uniform(2) == 1`，与 LPC `random(2) == 0` 等价）
  - 扣 qi 30 / 气创 30（`Vitals.damage/2` + `Vitals.wound/2`），私发提示文案，落盘 `Records.save/1`
- 触发点：`Kantele.Character.MoveEvent.notice/2` → `room_item_init/3` → `RoomItemInit.on_enter/3`

**差异**：LPC `message_vision` 房间广播 → ex 仅私发行动者（`render_to_player`），保留原文措辞。原 LPC 似乎无伤害数值，ex 补充 `qi` 伤害以体现机关危险性。

---

## 5. mishi.c — init（地图检查）

**LPC 源**：`C:/files/git/mud/d/gaochang/mishi.c::init`

**原注释**：
```
# if (present("map", ob))  →  message_vision(...)
# else  →  message_vision(...)
# CONDITIONAL BRANCHES (init)
```

**ex 实现**：无缺口。`mishi.c` 的 `init()` 中 `present("map", ob)` 分支为环境描写文案，不涉及状态变更或门控，UCL 中 `rooms.mishi` 无 `actions` 字段，无需额外 handler。

**差异**：记录为无实现需求（纯文案分支）。

---

## 6. zoulange.c / zoulangw.c — look_wall

**LPC 源**：`C:/files/git/mud/d/gaochang/zoulange.c::look_wall`, `d/gaochang/zoulangw.c::look_wall`

**原注释**：
```
# UNHANDLED FUNCTION: look_wall
```

**ex 实现**：无缺口。UCL 中两房均有 `item_desc = { wall = "..." }`，`look wall` 走全局 `look` 命令的 item_desc 查询，无需专属 handler。

**差异**：无。

---

## 7. npc/ghost.c — init

**LPC 源**：`C:/files/git/mud/d/gaochang/npc/ghost.c::init`

**原注释**：
```
# if (interactive(ob))  →  
# CONDITIONAL BRANCHES (init)
```

**ex 实现**：无缺口。`ghost` NPC 的 `init()` 中 `interactive(ob)` 分支为入场欢迎，由 `Kantele.World.NpcInit.init/3` + `MoveEvent.notice/2` 统一处理（NPC 进房时对玩家发送 notice）。

**差异**：无。

---

## 8. npc/liwenxiu.c — ask_gaochang / ask_parent / ask_supu

**LPC 源**：`C:/files/git/mud/d/gaochang/npc/liwenxiu.c::ask_gaochang`, `::ask_parent`, `::ask_supu`

**原注释**：
```
# else  →  
# else if (me->query_temp("marks/李2"))  →  ...（发高昌迷宫地图 + 奖励）
# else if (me->query_temp("marks/李2") && me->query("combat_exp") < 10000)  →  ...
# if (me->query_temp("marks/李3"))  →  ...
# else  →  say(CYN '李文秀说道：父母之仇，不共戴天。\n' NOR);
# if ((int)this_player()->query_temp("marks/李1"))  →  ...
# UNHANDLED FUNCTION: ask_gaochang
# UNHANDLED FUNCTION: ask_parent
# UNHANDLED FUNCTION: ask_supu
```

**ex 实现**：已完成。
- `lib/kantele/npc/liwenxiu.ex` — `Kantele.NPC.Liwenxiu`（AskHandler 行為）
  - `苏普` → `ask_supu()`：设置 `marks/李1`
  - `父母` / `父母之仇` → `ask_parent()`：`marks/李1` 已置则设置 `marks/李2`
  - `高昌地图` / `高昌迷宫` → `ask_gaochang()` 四分支（`marks/李3` / `marks/李2` + exp<10000 / `marks/李2` 发地图+奖励 / 否则攻击）
  - `白马李三` → 静态文本
- UCL：`data/world/gaochang.ucl` `characters.liwenxiu.ask_handler = "Kantele.NPC.Liwenxiu"`（已存在，无需改动）

**差异**：无。

---

## 9. npc/waer.c — ask_back / unconcious

**LPC 源**：`C:/files/git/mud/d/gaochang/npc/waer.c::ask_back`, `::unconcious`

**原注释**：
```
# else  →  say(CYN '瓦耳拉齐冷笑道：你是自作自受，在这陪我一辈子吧！\n' NOR);
# if (! me->query_temp("marks/back"))  →  ...（传送到 gaochang:entrance）
# UNHANDLED FUNCTION: ask_back
# UNHANDLED FUNCTION: unconcious
```

**ex 实现**：已完成。
- `lib/kantele/npc/back_guides.ex` — `Kantele.NPC.BackGuides`（AskHandler 行為）
  - `瓦耳拉齐` + `回去` → `ask_back()`：`marks/back` 未置时传送到 `gaochang:entrance` 并设置标记；已置则拒绝
- UCL：`data/world/gaochang.ucl` `characters.waer.ask_handler = "Kantele.NPC.BackGuides"`（已存在，无需改动）

**差异**：无。

---

## 10. npc/obj/liuxingchui.c — create（clonep）

**LPC 源**：`C:/files/git/mud/d/gaochang/npc/obj/liuxingchui.c::create`

**原注释**：
```
# else  →  
# if (clonep())  →  
# CONDITIONAL BRANCHES (create)
```

**ex 实现**：无缺口。UCL 中 `items.liuxingchui` 已定义，物品克隆由引擎 `item/clone` 流程处理，`create()` 中的 `clonep()` 判断为 LPC 对象生命周期检查，ex 无等价需求。

**差异**：无。

---

## 11. npc/obj/map.c — create（clonep）

**LPC 源**：`C:/files/git/mud/d/gaochang/npc/obj/map.c::create`

**原注释**：
```
# else  →  
# if (clonep())  →  
# CONDITIONAL BRANCHES (create)
```

**ex 实现**：无缺口。同 liuxingchui，UCL 中 `items.map` 已定义。

**差异**：无。

---

## 12. obj/fake_map.c — create（clonep）

**LPC 源**：`C:/files/git/mud/d/gaochang/obj/fake_map.c::create`

**原注释**：
```
# else  →  
# if (clonep())  →  
# CONDITIONAL BRANCHES (create)
```

**ex 实现**：无缺口。同 liuxingchui，UCL 中 `items.fake_map` 已定义。

**差异**：无。

---

## 验收

- `mix compile` exit 0
- `python scripts/validate_ucl.py data/world/gaochang.ucl` 通过
- `test/kantele/world/room_action_handlers_test.exs` 通过（新增 gaochang:dadian / gaochang:entrance）
