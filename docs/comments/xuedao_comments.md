# xuedao 区 .comments.txt 迁移记录

来源文件：`data/world/xuedao.comments.txt`
Zone：`xuedao`

迁移说明：该文件共 7 个 LPC 源文件块（shandong2.c、sroad7.c、sroad8.c、sroad9.c、npc/yangzong.c、npc/zhuoma.c、obj/dachang.c）。全部逻辑已在 ex 中实现（其中 sroad7.c 雪崩 valid_leave 为新补齐的缺口，见下）。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/xuedao/shandong2.c（valid_leave — 守门 NPC 宝箱）

- **LPC 源文件**：`C:/files/git/mud/d/xuedao/shandong2.c`
- **原注释内容**：
  - `valid_leave(me, dir)`：若 `dir == "west"` 直接放行；否则若房间内有活着的 `bao xiang`（宝箱/守卫），拦截并提示，`return 0`（不能离开）。
- **ex 实现位置**：
  - `data/world/xuedao.ucl`：`rooms "shandong2"` 块中 `behavior = "guarded_exit"` + `behavior_config = %{guard_npc = "bao xiang", exempt_directions = ["west"], permit_module = "Kantele.Npc.Guarder", permit_function = "permit_pass"}` ✅
  - `lib/kantele/npc/guarder.ex` `permit_pass/3`：family / born_family / carried / master_bypass / exp / skill 门控，返回 `{:allow}` / `{:deny, msg}` ✅
- **判定**：`valid_leave`（守门宝箱，豁免 west）已全部实现 ✅

---

## 块 2：d/xuedao/sroad7.c（valid_leave — 雪崩陷阱）★ 新补齐

- **LPC 源文件**：`C:/files/git/mud/d/xuedao/sroad7.c`
- **原注释内容**：
  - `valid_leave(me, dir)`：非玩家放行；若向 `southdown`（LPC 原文误写为 "southup"，实际出口为 southdown → 原为死代码）触发雪崩：
    1. 房间广播 `message_vision`「突然轰隆一声巨响，$N脚下踏了个空，竟然是雪崩了！」；
    2. `query_dex()/2 + random(query_dex()) < 13` → `receive_damage("qi", 70)` + `receive_wound("qi", 70)`；
    3. `tell_object` 提示积雪奔腾而下、赶紧逃命；
    4. `query_dex()/2 + random(query_dex()) >= 15` → `move` 到 sroad8（逃命）；否则 `move` 到 sroad5（埋没）；`return -1` 取消本次移动。
- **ex 实现位置**（新补齐，原 ex 无此陷阱）：
  - `lib/kantele/world/trap/xuedao_avalanche.ex` `evaluate/3`：仅在 `southdown` 触发，两次独立掷骰（对应 LPC 两次 `random()`），`damage_roll < 13` 产生 `{:damage, :qi, 70}` + `{:wound, :qi, 70}`，`escape_roll >= 15` 强制传送 `xuedao:sroad8`，否则 `xuedao:sroad5`，返回 `{:block, msg, effects}` 取消普通移动 ✅
  - `lib/kantele/world/trap.ex`：`trap_condition/1` 新增 `String.contains?(c, "xuedao_avalanche(") -> :xuedao_avalanche`；`run/3` 新增 `:xuedao_avalanche` 分支调用 `XuedaoAvalanche.evaluate/3` ✅
  - `data/world/xuedao.ucl`：`rooms "sroad7"` 块新增 `valid_leave = [{ condition = "xuedao_avalanche(me, dir)" }]` ✅
  - 副作用由 `lib/kantele/character/events/trap_event.ex` 执行（`{:damage}`/`{:wound}`/`{:vision}`/`{:force_move}`）✅
- **判定**：雪崩 valid_leave 已全部实现 ✅（原为 ex 缺口，现已补齐）

---

## 块 3：d/xuedao/sroad8.c（do_get / do_enter — 中平枪谱 + 血刀门秘道）

- **LPC 源文件**：`C:/files/git/mud/d/xuedao/sroad8.c`
- **原注释内容**：
  - `do_get(arg)`：从零碎(mash)中取「中平枪谱」，满足条件（arg 匹配且 ob 存在）后广播并给予物品，设置标记；
  - `do_enter(arg)`：进入 mash，若非血刀门门人拒绝；血刀门门人广播后传送到 xdmidao1（密道）。
- **ex 实现位置**：
  - `lib/kantele/world/room_actions/lonely_book.ex`：`xuedao:sroad8` 的 `do_get`（取 zhongping qiangpu，`SingletonItems.claim` + `give_item` + 设 mark）与 `do_enter`（血刀门 family 检查 → `force_move` 到 `city:xdmidao1`）✅
  - `lib/kantele/world/room_action_handlers.ex`：`"xuedao:sroad8"` 注册 `do_get`/`do_enter` → `LonelyBook` ✅
  - `data/world/xuedao.ucl`：`rooms "sroad8"` 块 `actions = %{enter = "do_enter", get = "do_get"}` + `item_desc`（mash/zhongping/qiangpu 三档 `room_temp_tiers`）✅
- **判定**：`do_get`/`do_enter` 已全部实现 ✅

---

## 块 4：d/xuedao/sroad9.c（valid_leave — 守门 NPC 生敌）

- **LPC 源文件**：`C:/files/git/mud/d/xuedao/sroad9.c`
- **原注释内容**：
  - `valid_leave(me, dir)`：若 `dir == "east"` 且房间内有 `sheng di`（生敌） NPC，拦截，`return 0`。
- **ex 实现位置**：
  - `data/world/xuedao.ucl`：`rooms "sroad9"` 块 `behavior = "guarded_exit"` + `guard_npc = "sheng di"` + `guard_directions = ["east"]` ✅
  - `lib/kantele/npc/guarder.ex` `permit_pass/3` ✅
- **判定**：`valid_leave`（守门生敌，拦 east）已全部实现 ✅

---

## 块 5：d/xuedao/npc/yangzong.c（init / greeting）

- **LPC 源文件**：`C:/files/git/mud/d/xuedao/npc/yangzong.c`
- **原注释内容**：
  - `init()`：`add_action`（greeting 相关）；
  - `greeting(ob)`：`interactive(ob) && !is_fighting()` 时 `say` 一句固定台词。
- **ex 实现位置**：
  - `data/world/xuedao.ucl`：`characters "yangzong"` 块 `init = %{greet_delay = 1}` + 静态 `greetings` 池 ✅
  - `lib/kantele/character/events/move_event.ex` `greet/2`（line ~415）：先 `fighting?(npc)` 守卫（LPC `!is_fighting()`），再 `NpcGreeting.greet/2`，命中 handler 或 `:skip` 后回落到静态 `npc.meta.greetings` 池随机一条 ✅
- **判定**：`init`/`greeting` 已通过 UCL `init` + 静态问候池 + `move_event.ex` 战斗守卫等价实现 ✅（无需单独注册 NPC 专属 greeting handler，与 LPC 仅 say 固定台词语义一致）

---

## 块 6：d/xuedao/npc/zhuoma.c（init / greeting）

- **LPC 源文件**：`C:/files/git/mud/d/xuedao/npc/zhuoma.c`
- **原注释内容**：与 yangzong.c 相同，`greeting(ob)`：`interactive(ob) && !is_fighting()` 时 `say` 一句固定台词。
- **ex 实现位置**：同块 5（yangzong），`characters "zhuoma"` 块 `init = %{greet_delay = 1}` + 静态 `greetings` 池 + `move_event.ex` `greet/2` 战斗守卫 ✅
- **判定**：`init`/`greeting` 已全部实现 ✅

---

## 块 7：d/xuedao/obj/dachang.c（create / clonep）

- **LPC 源文件**：`C:/files/git/mud/d/xuedao/obj/dachang.c`
- **原注释内容**：`create()` 中 `if (clonep())` → `set_default_object(__FILE__)`；否则（master 对象）设置 long/unit/value/item_origin/material_attrib/material_name/armor/armor_prop 等属性。
- **ex 实现位置**：
  - `data/world/xuedao.ucl`：`items "dachang"` 块，所有属性（name、aliases、description、value、weight、unit、material、armor、armor_prop 等）直接在原型中定义，无需 clonep 分支（ex 按 UCL 原型实例化）✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 合计

| 块 | LPC 源文件 | 核心逻辑 | ex 实现位置 | 判定 |
|---|-----------|---------|------------|------|
| 1 | `d/xuedao/shandong2.c` | valid_leave 守门宝箱（豁免 west） | `xuedao.ucl`（shandong2 guarded_exit）+ `guarder.ex:permit_pass/3` | ✅ |
| 2 | `d/xuedao/sroad7.c` | valid_leave 雪崩陷阱（气伤/气创 70 + 强制传送） | 新建 `trap/xuedao_avalanche.ex:evaluate/3` + `trap.ex` dispatch + `xuedao.ucl`（sroad7 valid_leave 条件） | ✅（新补齐） |
| 3 | `d/xuedao/sroad8.c` | do_get / do_enter 中平枪谱 + 血刀门密道 | `room_actions/lonely_book.ex` + `room_action_handlers.ex`（xuedao:sroad8）+ `xuedao.ucl`（actions/item_desc） | ✅ |
| 4 | `d/xuedao/sroad9.c` | valid_leave 守门生敌（拦 east） | `xuedao.ucl`（sroad9 guarded_exit）+ `guarder.ex:permit_pass/3` | ✅ |
| 5 | `d/xuedao/npc/yangzong.c` | init / greeting（非战斗 say 固定台词） | `xuedao.ucl`（yangzong init + greetings 池）+ `move_event.ex:greet/2` | ✅ |
| 6 | `d/xuedao/npc/zhuoma.c` | init / greeting（非战斗 say 固定台词） | `xuedao.ucl`（zhuoma init + greetings 池）+ `move_event.ex:greet/2` | ✅ |
| 7 | `d/xuedao/obj/dachang.c` | create / clonep 大肠属性 | `xuedao.ucl`（items dachang 原型） | ✅ |

差异说明（非缺口）：
- `sroad7.c` LPC 原文判断 `dir == "southup"`，但房间实际只声明了 `southdown` 出口，该分支在 LPC 中为死代码（大概是笔误）。ex 中以实际出口 `southdown` 触发，符合原意；此处按意图移植而非按笔误原样复现，不构成信息丢失。
- `yangzong`/`zhuoma` `greeting()`：LPC 中是 NPC 函数，ex 中用 UCL `init.greet_delay` + 静态 `greetings` 池，由 `move_event.ex` `greet/2` 在非战斗时随机落一条，等价且无需单独注册 handler。
- `dachang.c` `clonep()` → `set_default_object(__FILE__)`：ex 中按 UCL 原型实例化，无独立 clone 销毁/默认对象分支，等价 LPC 语义。

`xuedao.comments.txt` 已清空。
