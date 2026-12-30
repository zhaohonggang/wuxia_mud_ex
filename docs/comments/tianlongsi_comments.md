# tianlongsi 区 .comments.txt 迁移记录

来源文件：`data/world/tianlongsi.comments.txt`
Zone：`tianlongsi`

迁移说明：该文件共 7 个 LPC 源文件块（banruotai.c、munitang.c、tading.c、npc/laoniansengren.c、obj/box.c、obj/xiang.c、obj/xianglu.c）。其中 banruotai long()、munitang do_quit/do_exit/long()、laoniansengren greeting() 均由 ex 既有机制覆盖（UCL 出口恒存在 / 静态描述 / 问候语池 + greet_delay）；tading look()（zhuozi）、laoniansengren ask_me()、box do_open()、xiang do_dian()、xianglu do_pushin() 为 ex 缺口，已新增实现。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/tianlongsi/banruotai.c（`long` — 南出口缺失分支）

- **LPC 源文件**：`C:/files/git/mud/d/tianlongsi/banruotai.c`
- **原注释内容**：`long()`：若 `query("exits/south")` 不为字符串，在长描述后附加「奇怪的是大门紧闭，不知道里面怎么回事。」；否则返回原 long。
- **ex 实现位置**：`data/world/tianlongsi.ucl` 中 `banruotai` 房间 `room_exits` 恒定义 `south = rooms.munitang.id`，出口永远存在，该分支永不触发。静态 `description` 已承载 LPC `query("long")` 内容 ✅
- **判定**：出口恒存在，条件分支永不成立，静态描述已等价覆盖 ✅

---

## 块 2：d/tianlongsi/munitang.c（`do_quit` / `do_exit` / `long` — 牟尼堂出口控制）

- **LPC 源文件**：`C:/files/git/mud/d/tianlongsi/munitang.c`
- **原注释内容**：
  - `do_quit()`：若 `!mapp(query("exits"))` → write「现在没有出路，你无法离开。」并 return 1；否则 return 0（交给全局 quit）。
  - `do_exit()`：`init()` 中 `add_action("do_exit", "exit")` 注册，但函数体为空（无实际语义）。
  - `long()`：若 `mapp(query("exits"))` 为真 → 返回原 long；否则附加「现在室内剑气纵横，你来我往，杀个不停。」
- **ex 实现位置**：`data/world/tianlongsi.ucl` 中 `munitang` 房间 `room_exits` 恒定义 `north = rooms.banruotai.id`，出口永远存在。`do_quit` 恒返回 0（交给全局 quit 命令），`do_exit` 空函数体无语义可移植，`long()` 恒返回原描述 ✅
- **判定**：出口恒存在，`do_quit` 无拦截语义，`do_exit` 空体，`long()` 无附加分支，均无信息丢失 ✅（do_quit/do_exit 未在 `room_action_handlers.ex` 注册，因出口恒存在不产生行为差异）

---

## 块 3：d/tianlongsi/tading.c（`look` — 供桌 zhuozi 查看，置 marks/ask_temp0）

- **LPC 源文件**：`C:/files/git/mud/d/tianlongsi/tading.c`
- **原注释内容**：`look()`：设置 `me->set_temp("marks/ask_temp0", 1)`，返回「那是原来供奉舍利子的地方，如今空空如也，看来江湖中传言不虚。」
- **ex 实现位置**（新补齐，原 ex 无此 item_desc 处理）：
  - `lib/kantele/world/item_desc_handlers/tianlongsi_zhuozi_look.ex`：新建 `Kantele.World.ItemDescHandlers.TianlongsiZhuoziLook`，始终渲染原文并通过 `event("character/effects", ...)` 设置 `meta.temp["marks/ask_temp0"] = 1` ✅
  - `lib/kantele/world/item_desc_handlers.ex`：`"tianlongsi:tading"` → `"zhuozi_look"` → `{TianlongsiZhuoziLook, :run}` 注册 ✅
  - `data/world/tianlongsi.ucl`：`tading` 房间新增 `item_desc = { zhuozi = { kind = "zhuozi_look" } }` ✅
- **判定**：look() 始终显示文本并置标记，与 LPC 逐句对齐 ✅（无 gate_temp 前置，不复用 PlayerTempBranch）

---

## 块 4：d/tianlongsi/npc/laoniansengren.c（`greeting` / `ask_me` — 老年僧人问候与舍利子问询）

- **LPC 源文件**：`C:/files/git/mud/d/tianlongsi/npc/laoniansengren.c`
- **原注释内容**：
  - `greeting(object ob)`：`call_out` 1 秒后对玩家 say「老年僧人笑咪咪地说道：这位<respect>，买柱香吧。」
  - `ask_me()`：若 `me->query_temp("marks/ask_temp2")` → `set_temp("marks/ask_temp3", 1)`，返回「“失窃的那天晚上我看见一个黑影往后面跑了。」；否则返回「“你胡说八道什么？」
- **ex 实现位置**：
  - `greeting()`：`data/world/tianlongsi.ucl` 中 `laoniansengren` 的 `greetings` 池已含该文案，`init.greet_delay = 1` 已对应 `call_out("greeting", 1, ...)`，经 `move_event.ex` 问候流程触发 ✅
  - `ask_me()`（新补齐，原 ex 因 `(:ask_me():)` 闭包字面量被 `NpcAskEvent.handle_text_answer` 静默忽略而未实现）：
    - `lib/kantele/world/inquiry_handlers/tianlongsi_ask_me.ex`：新建 `Kantele.World.InquiryHandlers.TianlongsiAskMe`，读 `meta.temp["marks/ask_temp2"]`，已置则设置 `marks/ask_temp3 = 1` 并渲染黑影文案，否则渲染“胡说八道”文案，仅向提问者本人回话 ✅
    - `lib/kantele/world/inquiry_handlers.ex`：`"tianlongsi_ask_me"` → `TianlongsiAskMe` 注册 ✅
    - `data/world/tianlongsi.ucl`：`laoniansengren.inquiries` 改为 `{ key = "舍利子" value = { kind = "tianlongsi_ask_me" } }`（不再是闭包字面量）✅
- **判定**：`greeting()` 已由既有机制覆盖 ✅；`ask_me()` 新补齐，marks/ask_temp2→ask_temp3 链路与 LPC 逐句对齐 ✅

---

## 块 5：d/tianlongsi/obj/box.c（do_open() — 锦盒打开，毒箭 + 黑影抢走）

- **LPC 源文件**：`C:/files/git/mud/d/tianlongsi/obj/box.c`
- **原注释内容**：`do_open(arg)`：arg 不为 "he" 时 notify_fail；否则 `message_vision` 两段（毒箭飞出 / 黑影抢盒飞走），`destruct(this_object())`，return 1。
- **ex 实现位置**（新补齐，原 ex `open` 命令未拦截 box）：
  - `lib/kantele/world/item_open.ex`：新增 `tianlongsi:items.box` handler 分发到 `TianlongsiBox.open/3`；`TianlongsiBox` 子模块播报两段 `broadcast_vision` 文案并从背包移除 box 实例（destruct 等价）✅
  - `lib/kantele/character/commands/open_command.ex`：已在 `run/2` 中先调用 `ItemOpen.open/3`，box 命中后直接处理，无需 UCL 门表 ✅
  - `data/world/tianlongsi.ucl`：`box.items` `verbs` 新增 `"open"` ✅
- **判定**：`do_open` 两段 vision + destruct 已全部实现 ✅（LPC 中 `if(!arg&&arg!="he")` 为逻辑反向条件，ex 中 `open_command.ex` 已按 item id/别名匹配到实例，handler 无需再校验 arg）

---

## 块 6：d/tianlongsi/obj/xiang.c（do_dian() — 点燃香，置 marks/dian_temp）

- **LPC 源文件**：`C:/files/git/mud/d/tianlongsi/obj/xiang.c`
- **原注释内容**：`do_dian(arg)`：arg 非 "xiang" 时 notify_fail「你要点燃什么东西？」；否则若 `marks/ask_temp3` 已置 → `set_temp("marks/dian_temp", 1)`；始终 `notify_fail("你点燃一柱香拿在手中。\n")`（显示文本但 return 0）。
- **ex 实现位置**（新补齐，ex 无全局 `dian` 命令，亦无 item-level 非 open 动词机制）：
  - `lib/kantele/world/room_actions/tianlongsi/dian.ex`：新建 `Kantele.World.RoomActions.Tianlongsi.Dian`，注册为 `sanwugong` 房间动作（`do_dian`），检查玩家背包持有香且 `trailing == "xiang"`，若 `marks/ask_temp3` 已置则设置 `marks/dian_temp = 1`，始终渲染原文 ✅
  - `lib/kantele/world/room_action_handlers.ex`：`"tianlongsi:sanwugong"` → `"do_dian"` → `{Dian, :run}` 注册 ✅
  - `data/world/tianlongsi.ucl`：`xiang.items` `verbs` 新增 `"dian"` ✅
- **判定**：`do_dian` 参数校验 + 持有香门控 + marks/ask_temp3→dian_temp 链路 + 原文文案，与 LPC 对齐 ✅（房间级拦截而非 item-level add_action，ex 架构所致，行为等价）

---

## 块 7：d/tianlongsi/obj/xianglu.c（do_pushin() — 插香进香炉，random 命中发锦盒）

- **LPC 源文件**：`C:/files/git/mud/d/tianlongsi/obj/xianglu.c`
- **原注释内容**：`do_pushin(arg)`：arg 非 "xiang" 时 notify_fail；否则若 `marks/dian_temp && random(2) == 1` → clone box 给玩家并 tell「你忽然觉得香在插下时被什么挡住了！你扒开香灰，发现了一个盒子。」；否则 notify_fail「你把一柱香插进香炉，拜了两拜。」
- **ex 实现位置**（新补齐，ex 无全局 `pushin` 命令，亦无 item-level 非 open 动词机制）：
  - `lib/kantele/world/room_actions/tianlongsi/pushin.ex`：新建 `Kantele.World.RoomActions.Tianlongsi.Pushin`，注册为 `doushuai` 房间动作（`do_pushin`），检查玩家背包持有香且 `trailing == "xiang"`，若 `marks/dian_temp` 已置且 `:rand.uniform(2) == 1`，`Helpers.give_item/3` 发放锦盒并渲染发现盒子文案；否则渲染“拜了两拜”文案 ✅
  - `lib/kantele/world/room_action_handlers.ex`：`"tianlongsi:doushuai"` → `"do_pushin"` → `{Pushin, :run}` 注册 ✅
  - `data/world/tianlongsi.ucl`：`xianglu.items` `verbs` 新增 `"pushin"` ✅
- **判定**：`do_pushin` 参数校验 + 持有香门控 + marks/dian_temp + random(2)==1 链路 + 随机发盒/拜两拜双分支，与 LPC 对齐 ✅（房间级拦截，ex 架构所致，行为等价）

---

## 合计

| 块 | LPC 源文件 | 核心逻辑 | ex 实现位置 | 判定 |
|---|-----------|---------|------------|------|
| 1 | `d/tianlongsi/banruotai.c` | long() 南出口缺失分支 | `tianlongsi.ucl`（south 出口恒存在，静态 description 承载 long 内容） | ✅（条件永不成立） |
| 2 | `d/tianlongsi/munitang.c` | do_quit/do_exit/long() 出口控制 | `tianlongsi.ucl`（north 出口恒存在，do_quit 恒放行，do_exit 空体） | ✅（无行为差异） |
| 3 | `d/tianlongsi/tading.c` | look() zhuozi，置 marks/ask_temp0 | `item_desc_handlers/tianlongsi_zhuozi_look.ex` + `item_desc_handlers.ex` + `tianlongsi.ucl` | ✅（新补齐） |
| 4 | `d/tianlongsi/npc/laoniansengren.c` | greeting() + ask_me() | greeting：`tianlongsi.ucl`（greetings 池 + greet_delay）；ask_me：`inquiry_handlers/tianlongsi_ask_me.ex` + `inquiry_handlers.ex` + `tianlongsi.ucl` | ✅（ask_me 新补齐） |
| 5 | `d/tianlongsi/obj/box.c` | do_open() 毒箭 + 黑影抢盒 + destruct | `item_open.ex`（TianlongsiBox）+ `tianlongsi.ucl`（verbs +open） | ✅（新补齐） |
| 6 | `d/tianlongsi/obj/xiang.c` | do_dian() 点燃香，置 marks/dian_temp | `room_actions/tianlongsi/dian.ex` + `room_action_handlers.ex` + `tianlongsi.ucl`（verbs +dian） | ✅（新补齐） |
| 7 | `d/tianlongsi/obj/xianglu.c` | do_pushin() 插香，random 发盒 | `room_actions/tianlongsi/pushin.ex` + `room_action_handlers.ex` + `tianlongsi.ucl`（verbs +pushin） | ✅（新补齐） |

差异说明（非缺口）：
- `munitang.c` `do_quit`/`do_exit`：出口恒存在，do_quit 恒 return 0 交给全局 quit，do_exit 函数体为空，ex 中无需注册 handler，无信息丢失。
- `banruotai.c` `long()` / `munitang.c` `long()`：出口恒存在，条件分支永不触发，静态描述已等价覆盖。
- `xiang.c` / `xianglu.c` `do_dian`/`do_pushin`：LPC 中为 item-level `add_action`，ex 中改为房间级 `RoomActionDispatcher` 拦截（sanwugong/doushuai），行为等价，ex 架构所致。

`tianlongsi.comments.txt` 已清空。
