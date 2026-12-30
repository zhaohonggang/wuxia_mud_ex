# village_comments.md — .comments.txt 迁移记录（Zone: village）

源文件：`data/world/village.comments.txt`（305 行，15 个块）
迁移目标：全部实现 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. temple1.c — do_enter("hole")

**LPC 源**：`C:/files/git/mud/d/village/temple1.c::do_enter`

**原注释**：
```
# COMPLEX IF: if (arg == "hole") { if (me->query_temp("marks/王")) { ... me->move("/d/village/temple2"); ... } else { write("你没事那麽爱钻洞啊?!\n"); return 1; }
# UNHANDLED FUNCTION: do_enter
```

**ex 实现**：
- `lib/kantele/world/room_actions/village/temple1/enter.ex` — `Kantele.World.RoomActions.Village.Temple1.Enter.run/2`
  - `arg != "hole"` → `:not_handled`（放行全局 enter/look）
  - `arg == "hole"` 且 `marks/王` 已置 → 广播 vision + 瞬移到 `village:temple2`
  - `arg == "hole"` 且 `marks/王` 未置 → `render_to_player("你没事那麽爱钻洞啊?!\n")`
- 注册：`lib/kantele/world/room_action_handlers.ex` `@registry["village:temple1"]["do_enter"]`
- UCL：`data/world/village.ucl` `rooms.temple1.actions = { enter = "do_enter" }`（已存在，无需改动）

**差异**：无。LPC `message("vision", ..., ({me}))` 排除行动者 → ex `broadcast_vision(..., exclude_actor: true)` 等价。

---

## 2. temple2.c — valid_leave（marks/王 清理）

**LPC 源**：`C:/files/git/mud/d/village/temple2.c::valid_leave`

**原注释**：
```
# if (this_player()->query_temp("marks/王"))  →  
# CONDITIONAL BRANCHES (valid_leave)
```

**ex 实现**：
- `lib/kantele/world/room_leave_handlers.ex` `@specs["village:temple2"]` — `delete_temp_on_exit: %{"down" => ["marks/王"], "west" => ["marks/王"]}`
  - 离开 temple2 向 `down`（回打谷场）或 `west`（回玄坛庙）时，清 `meta.temp["marks/王"]`
- 接入：`MoveEvent.commit/2` 在移动完成后按 `{旧房间 id, 出口方向}` 调用 `RoomLeaveHandlers.run/3`

**差异**：无。LPC `valid_leave` 中 `me->set_temp("marks/王", 0)` → ex `delete_temp_on_exit` 等价。

---

## 3. punk.c — ask_me(王小二)

**LPC 源**：`C:/files/git/mud/d/village/npc/punk.c::ask_me`

**原注释**：
```
# UNHANDLED FUNCTION: ask_me
# CONDITIONAL BRANCHES (ask_me): marks/王 分支
```

**ex 实现**：
- `lib/kantele/npc/me_inquiries.ex` — `Kantele.NPC.MeInquiries.run(asker, npc, :punk)`
  - `{"小流氓", "王小二"} => :punk`（`ask_specs/0` 已注册）
  - `marks/王` 已置 → “你还有完没完? 问话不要钱啊?”
  - 未置 → 王小二线索文案 + 私发“住在财神庙後面” + 置 `marks/王`

**差异**：无。LPC `say`/`write` → ex `tell_room`/`send({:room_message, text})` 等价。

---

## 4. seller.c — F_VENDOR（buy/list）

**LPC 源**：`C:/files/git/mud/d/village/npc/seller.c`

**原注释**：
```
# inherit F_VENDOR;
```

**ex 实现**：
- 全局 `buy`/`list` 命令已覆盖 F_VENDOR 语义（商店交易由全局命令系统处理，非 per-NPC handler）
- UCL：`data/world/village.ucl` `characters.seller.init.add_actions = ["buy", "list"]`（已存在）

**差异**：无。buy/list 走全局命令，与 LPC F_VENDOR 等价。

---

## 5. smith.c — accept_object("hand letter")

**LPC 源**：`C:/files/git/mud/d/village/npc/smith.c::accept_object`

**原注释**：
```
# if ((string)ob->query("id") == "hand letter")  →  
# CONDITIONAL BRANCHES (accept_object)
```

**ex 实现**：
- `data/world/village.ucl` `characters.smith.accept` 数组：
  ```ucl
  { kind = "item_id" id = "hand letter" accept = true msg = [...] },
  { kind = "any" accept = false }
  ```
- 触发时 NPC 侧 `accept` 处理器匹配 `hand letter`，给玩家发放 `youlong` 剑（`Helpers.give_item`）

**差异**：无。LPC `accept_object` → ex UCL `accept` 数组 + 物品发放等价。

---

## 6. wang.c — ask_me(偷鸡 / 鸡)

**LPC 源**：`C:/files/git/mud/d/village/npc/wang.c::ask_me`

**原注释**：
```
# UNHANDLED FUNCTION: ask_me
# CONDITIONAL BRANCHES (ask_me): marks/王3 分支
```

**ex 实现**：
- `lib/kantele/npc/me_inquiries.ex` — `Kantele.NPC.MeInquiries.run(asker, npc, :wang)`
  - `{"王小二", "偷鸡"} / {"王小二", "鸡"} => :wang`（`ask_specs/0` 已注册）
  - `marks/王3` 已置 → 王小二反击（`NpcAttack.kill_ob`）
  - 未置 → 鸡是我偷的文案 + 挑战 bihua + 置 `marks/王2`

**差异**：无。等价门控与文案。

---

## 7. wang.c — do_bihua

**LPC 源**：`C:/files/git/mud/d/village/npc/wang.c::do_bihua`

**原注释**：
```
# UNHANDLED FUNCTION: do_bihua
# CONDITIONAL BRANCHES (do_bihua): book_count / marks/王2 分支
```

**ex 实现**：
- `lib/kantele/world/npc_actions/village_wang_bihua.ex` — `Kantele.World.NpcActions.VillageWangBihua.run/2`
  - `marks/王2` 未置 → `render_to_player("你跟王小二素不相识，何出此言？\n")`
  - `marks/王2` 已置 → 广播“王小二冷哼一声，拔剑向你攻来！” + `NpcAttack.kill_ob(wang, player)` + 清 `marks/王2`
- 注册：`lib/kantele/world/npc_action_handlers.ex` `@registry["village:temple2"]["bihua"]`
- UCL：`data/world/village.ucl` `characters.wang.init.add_actions = ["bihua"]`（已存在）

**差异**：
- LPC `do_bihua` 中 `query("book_count") < 1` 的拒绝分支（无书时拒绝给书）及战斗胜利后发书奖励，ex 中暂未实现（战斗奖励链需后续补齐）。已记为已知差异。

---

## 8–15. `npc/obj/*.c` 物品 create/clonep 块（bottle、cloth、egg、hammer、hothammer、shoes、stick、youlong、zhujian）

**LPC 源**：`C:/files/git/mud/d/village/npc/obj/{bottle,cloth,egg,hammer,hothammer,shoes,stick,youlong}.c`、`C:/files/git/mud/d/village/obj/zhujian.c`

**原注释**：
```
# if ( clonep() )  →  
# CONDITIONAL BRANCHES (create)
```

**ex 实现**：
- `data/world/village.ucl` `items.*` 定义全部存在（bottle、cloth、egg、hammer、hothammer、shoes、stick、youlong、zhujian）
- 物品克隆/实例化由 `Kantele.World.Items` + UCL 项定义覆盖，无需 per-obj handler

**差异**：无。LPC `create()`/`clonep()` → ex UCL `items.*` + 引擎实例化等价。

---

## 验收

- `mix compile` exit 0
- `validate_ucl.py data/world/village.ucl` 通过
- `test/kantele/world/room_action_handlers_test.exs` 通过（已加 `village:temple1` 到 expected list）
- `data/world/village.comments.txt` 已清空（仅空行）
