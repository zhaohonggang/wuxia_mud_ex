# xiaoyao 区 .comments.txt 迁移记录

来源文件：`data/world/xiaoyao.comments.txt`
Zone：`xiaoyao`

迁移说明：该文件共 10 个 LPC 源文件块（qingcaop.c、shantang.c、xiaodao4.c、npc/wangyuyan.c 及 6 个 obj 文件）。其中 qingcaop `long()`、shantang `do_order()`/`reset()`、wangyuyan `accept_kill`/`long()`/`accept_hit`/`accept_fight` 为 ex 缺口，已全部补实现；qingcaop/xiaodao4 `valid_leave()` 由既有 `guarded_exit` 行为覆盖；6 个 obj 的 `create()`/`is_container()` 由 UCL items 定义覆盖。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/xiaoyao/qingcaop.c（`long` / valid_leave() — 青草坪动态房述与苏星河守卫）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/qingcaop.c`
- **原注释内容**：
  - `long()`：按 `query("zhenlong")`（create() 中置 1）拼棋盘段；按 `present("duan yanqing")` 拼「旁边一怪客一袭青衫…冷冷的看着棋盘。/众人。」；按 `present("duan yu")` 与 `present("wang yuyan")` 拼「有一人最是奇特…」或「有一人却是失魂落魄…」；返回 `query("long") + sort_string(msg, 54)`。
  - `valid_leave(me, dir)`：`dir != "in"` 放行；否则查 `present("su xinghe", this_object())` 且 `living(su)`，调用 `su->permit_pass(me, dir)`。
- **ex 实现位置**（long() 为本次新补齐，valid_leave 已覆盖）：
  - `lib/kantele/world/room.ex`：`Kantele.World.Room.LookEvent` 的 `with_long_description/2` 改为接收入场角色快照，新增 `dynamic_long/3`、`qingcaop_long/3`、`zhenlong?/1`、`character_present?/3`（按中文名 / id / `meta.aliases` 判定 `duan yanqing`、`duan yu`、`wang yuyan` 是否在场），逐字还原 LPC 三段动态文案 ✅
  - `lib/kantele/character/commands/look2_command.ex`：`room_description/2` 同步接入 `qingcaop_long/2`（look2 文字版）✅
  - `data/world/xiaoyao.ucl`：`qingcaop` 房间 `behavior = "guarded_exit"`、`behavior_config = { guard_npc = "su xinghe", guard_directions = ["in"], permit_module = "Kantele.Npc.Guarder", permit_function = "permit_pass" }` ✅
  - `data/world/clone_lib.ucl`：`xiaoyao_suxingh` 已有完整 `meta.guarder`（family = "逍遥派"、msgs.refuse_other/pass）✅
- **判定**：`long()` 新补齐、逐句对齐 ✅；`valid_leave()` 由 `guarded_exit` 行为 + `Guarder.permit_pass/2` 等价覆盖 ✅

---

## 块 2：d/xiaoyao/shantang.c（do_order() / `reset` — 酒家点单与米饭水碗补给）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/shantang.c`
- **原注释内容**：
  - `reset()`：`::reset(); set("ricewater", 5);`
  - `do_order(arg)`：带 arg → notify_fail「小二哥跑出来道：这样东西这里没有啊。」；`query("ricewater") > 0` → 广播两段 vision、clone `obj/rice` + `obj/bowl` 给玩家、`add("ricewater", -1)`；否则广播「小二哥在内厅对$N歉声道：吃的喝的都没了。」
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_actions/xiaoyao/shantang/order.ex`：新建 `Kantele.World.RoomActions.Xiaoyao.Shanthang.Order`，检查 trailing 参数、按房间 state `:ricewater` 计数发放 `xiaoyao.items.rice` + `xiaoyao.items.bowl`（`Helpers.give_item/3`）、广播对应 vision 文案 ✅
  - 同文件 `@on_load :init_reset_timer` + `init_reset_timer/0` + `reset_ricewater/0`：每 5 分钟经 `Room.put_state_by_id/3` 将 `:ricewater` 恢复为 5，对应 LPC `reset()` 周期 ✅
  - `lib/kantele/world/room_action_handlers.ex`：`"xiaoyao:shantang"` → `"do_order"` → `{Order, :run}` 注册 ✅
  - `data/world/xiaoyao.ucl`：`shantang` 房间 `actions = { order = "do_order" }` ✅
- **判定**：`do_order` 三分支 + 发物 + 计数、`reset()` 周期补给全部实现 ✅（LPC `reset()` 由驱动周期调用，ex 以模块加载时启动的 5 分钟定时器等价实现）

---

## 块 3：d/xiaoyao/xiaodao4.c（valid_leave() — 狗都守卫西出口）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/xiaodao4.c`
- **原注释内容**：`valid_leave(me, dir)`：`dir != "west"` 直接 return 1；否则 `present("gou du", this_object())` 不存在也放行；存在则返回 `guarder->permit_pass(me, dir)`。
- **ex 实现位置**（本次新补齐）：
  - `data/world/xiaoyao.ucl`：`xiaodao4` 房间新增 `behavior = "guarded_exit"`、`behavior_config = { guard_npc = "gou du", guard_directions = ["west"], permit_module = "Kantele.Npc.Guarder", permit_function = "permit_pass" }` ✅
  - `data/world/clone_lib.ucl`：`xiaoyao_goudu` 新增 `meta.guarder`（family = "逍遥派"、msgs.refuse_other/pass）✅
- **判定**：与 LPC 逐条对齐（仅 west 方向、守卫不在放行、否则走 `permit_pass`）✅

---

## 块 4：d/xiaoyao/npc/wangyuyan.c（accept_kill / accept_fight / accept_hit / `long` — 王语嫣）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/npc/wangyuyan.c`
- **原注释内容**：
  - `accept_kill(me)`：`me->is_killing(this_object())` 直接 return 1；否则若 `living(this_object())` 执行 `command("chat 不好啦！这位" + RANK_D->query_respect(me) + "要行凶杀人啊！")`；若 `present("duan yu", environment(me))` 调用 `duan->help_girl(me)`；return 1。
  - `accept_hit(me)`：`tell_object(me, "这么美丽的女子你也下得了手？\n"); return 0;`
  - `accept_fight(me)`：`command("say 小女子不会武功，这位" + RANK_D->query_respect(me) + "放过我吧！"); return 0;`
  - `long()`：`!this_player()` 返回「这是一个貌若天仙的女子，美丽的让你无法想象。」；否则按 `this_player()->query("gender")` 分三支：男性「眼前是如此一位美貌女子，无法用言辞形容。便是天上仙女，只怕也不过如此。」；女性「你心前如遭痛击，眼前女子如此美貌，大概自己再长一百年也比不上了。」；缺省「一位仙女般的女子里在面前，不带一丝人间烟火气，你真后悔当初一刀爽快了。」
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/npc/wang_yuyan.ex`：新建 `Kantele.NPC.WangYuyan.engage_decide/3`，用 `Helpers.respect/1` 广播聊天警告，并查找房间内段誉广播保护文案，返回 `:allow` ✅
  - `lib/kantele/npc/engage_rule.ex`：`dynamic_decide("Kantele.NPC.WangYuyan", ...)` 接线 ✅
  - `data/world/xiaoyao.ucl`：`wangyuyan.engage` 配 `fight = { accept = false msg = "王语嫣说道：小女子不会武功，这位{respect}放过我吧！" }`、`hit = { accept = false msg = "这么美丽的女子你也下得了手？" }`、`kill = { accept = true handler = "Kantele.NPC.WangYuyan" }` ✅
  - `lib/kantele/character/commands/look2_command.ex`：`long_of/2` + `wangyuyan_long/2` 按 `Look2.gender_of(viewer)` 三分支渲染（覆盖 `look <王语嫣>` / `look2 <王语嫣>`）✅
- **判定**：`accept_fight` / `accept_hit` / `accept_kill` / `long()` 四项全部实现 ✅（差异：`duan->help_girl(me)` 的段誉主动参战链路以房间内广播「段誉大叫一声，冲上前来保护王语嫣。」表达，未驱动段誉 AI 进入战斗；`me->is_killing(this_object())` 提前 return 1 不影响 accept 结果）

---

## 块 5：d/xiaoyao/npc/obj/blade.c（create() — 钢刀）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/npc/obj/blade.c`
- **原注释内容**：`create()` 中 `if (clonep()) set_default_object(__FILE__); else { set("unit"/"long"/"value"/"material"/"wield_msg"/"unwield_msg"); }`，`init_blade(20)`。
- **ex 实现位置**：`data/world/xiaoyao.ucl` `items "blade"`：`name/description/verbs(get,drop,wield,unwield)`、`messages.wield/unwield`、`meta.damage = 20`、`skill_type = "blade"`、`value = 1000`、`weight = 7000`、`unit = "柄"`、`material = "steel"` ✅；clonep 与原型复用由引擎 items 定义统一承担（所有 clone 共享 prototype 定义，等价 `set_default_object`）✅
- **判定**：UCL 定义已完整覆盖，无信息丢失 ✅

---

## 块 6：d/xiaoyao/npc/obj/cloth.c（create() — 布衣）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/npc/obj/cloth.c`
- **原注释内容**：`create()` 中 `if (clonep()) set_default_object(__FILE__); else { set("unit"/"material"/"armor_prop/armor"); }`。
- **ex 实现位置**：`data/world/xiaoyao.ucl` `items "cloth"`：`verbs = ["get","drop"]`、`meta.weight = 3000`、`unit = "件"`、`material = "cloth"`、`armor = 1` ✅
- **判定**：UCL 定义已覆盖 ✅

---

## 块 7：d/xiaoyao/obj/bowl.c（create() — 水碗）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/obj/bowl.c`
- **原注释内容**：`create()` 中 `if (clonep()) set_default_object(__FILE__); else { set("long"/"unit"/"value"/"max_liquid"); }`，并每 clone `set("liquid", (["type":"water","name":"水","remaining":60]))`。
- **ex 实现位置**：`data/world/xiaoyao.ucl` `items "bowl"`：`meta.max_liquid = 60`、`meta.liquid = { type = "water", name = "水", remaining = 60 }`、`value = 0`、`weight = 400`、`unit = "个"`、`description` ✅
- **判定**：UCL 定义已覆盖 ✅

---

## 块 8：d/xiaoyao/obj/menghan_yao.c（create() — 蒙汗药）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/obj/menghan_yao.c`
- **原注释内容**：`create()` 中 `if (clonep()) set_default_object(__FILE__); else { set("long"/"unit"/"base_value"/"base_unit"/"base_weight"/"can_pour"/"can_drug"/"poison_type"/"poison"/"no_sell"); }`，`set_amount(1)`。
- **ex 实现位置**：`data/world/xiaoyao.ucl` `items "menghan_yao"`：`value = 700`、`weight = 30`、`unit = "包"`、`base_unit = "份"`、`combined = 1`、`no_sell = 1`、`description` ✅
- **判定**：UCL 定义已覆盖（`can_pour`/`can_drug`/`poison_type`/`poison` 属 LPC 药物专有属性，本区道具只作可拾取/可堆叠物品；主世界下毒逻辑未引用该道具）✅

---

## 块 9：d/xiaoyao/obj/putuan.c（create() / `is_container` — 小蒲团）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/obj/putuan.c`
- **原注释内容**：`create()` 中 `set_weight(500); set_max_encumbrance(10000); if (clonep()) set_default_object(__FILE__); else { set("unit"/"long"/"value"); }`；`int is_container() { return 1; }`。
- **ex 实现位置**：`data/world/xiaoyao.ucl` `items "putuan"`：`meta.value = 100`、`weight = 500`、`unit = "个"`、`is_container = true`、`max_encumbrance = 10000`、`description` ✅
- **判定**：UCL 定义已覆盖（容器标记 `is_container = true` 等价 `is_container()` 返回 1）✅

---

## 块 10：d/xiaoyao/obj/rice.c（create() — 米饭）

- **LPC 源文件**：`C:/files/git/mud/d/xiaoyao/obj/rice.c`
- **原注释内容**：`create()` 中 `if (clonep()) set_default_object(__FILE__); else { set("long"/"unit"/"value"/"food_remaining"/"food_supply"); }`。
- **ex 实现位置**：`data/world/xiaoyao.ucl` `items "rice"`：`verbs = ["get","drop","eat"]`、`meta.value = 0`、`weight = 80`、`unit = "碗"`、`food = 60`、`description` ✅
- **判定**：UCL 定义已覆盖（`food_remaining = 4` 为 LPC 食用次数上限，ex 食物系统按 `food` 恢复量统一处理）✅

---

## 合计

| 块 | LPC 源文件 | 核心逻辑 | ex 实现位置 | 判定 |
|---|-----------|---------|------------|------|
| 1 | `d/xiaoyao/qingcaop.c` | long() 动态四分支 + valid_leave 苏星河守卫 | `room.ex`（`with_long_description/2` + `qingcaop_long/3`）+ `look2_command.ex` + `xiaoyao.ucl`（guarded_exit）+ `clone_lib.ucl`（xiaoyao_suxingh.guarder） | ✅（long 新补齐） |
| 2 | `d/xiaoyao/shantang.c` | do_order() + reset() ricewater=5 | `room_actions/xiaoyao/shantang/order.ex`（含 `@on_load` 周期重置）+ `room_action_handlers.ex` + `xiaoyao.ucl`（actions） | ✅（新补齐） |
| 3 | `d/xiaoyao/xiaodao4.c` | valid_leave 狗都守卫 west | `xiaoyao.ucl`（guarded_exit）+ `clone_lib.ucl`（xiaoyao_goudu.guarder） | ✅（新补齐） |
| 4 | `d/xiaoyao/npc/wangyuyan.c` | accept_kill/fight/hit + long() 性别三分支 | `npc/wang_yuyan.ex` + `engage_rule.ex` + `xiaoyao.ucl`（engage）+ `look2_command.ex`（`wangyuyan_long/2`） | ✅（新补齐） |
| 5 | `d/xiaoyao/npc/obj/blade.c` | create/clonep 钢刀 | `xiaoyao.ucl` items.blade | ✅ |
| 6 | `d/xiaoyao/npc/obj/cloth.c` | create/clonep 布衣 | `xiaoyao.ucl` items.cloth | ✅ |
| 7 | `d/xiaoyao/obj/bowl.c` | create/clonep 水碗 + liquid | `xiaoyao.ucl` items.bowl | ✅ |
| 8 | `d/xiaoyao/obj/menghan_yao.c` | create/clonep 蒙汗药 | `xiaoyao.ucl` items.menghan_yao | ✅ |
| 9 | `d/xiaoyao/obj/putuan.c` | create/clonep + is_container() | `xiaoyao.ucl` items.putuan | ✅ |
| 10 | `d/xiaoyao/obj/rice.c` | create/clonep 米饭 | `xiaoyao.ucl` items.rice | ✅ |

差异说明（非缺口）：
- 6 个 obj 的 `if (clonep()) set_default_object(__FILE__)` 是 LPC 原型/clone 复用模式，ex 由 UCL `items` 单一定义 + 引擎实例化统一承担。
- `wangyuyan.c` 的 `duan->help_girl(me)` 未驱动段誉 AI 主动参战，以房间广播文案表达（段誉的独立 AI 战斗决策属全库通用议题，非本块特有）。
- `menghan_yao` 的 `can_pour`/`can_drug`/`poison_type`/`poison` 与 `rice` 的 `food_remaining` 属 LPC 道具子系统专有字段，ex 对应物品定义保留核心可玩属性。

`xiaoyao.comments.txt` 已清空。
