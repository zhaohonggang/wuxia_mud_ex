# room_comments.md — .comments.txt 迁移记录（Zone: room）

源文件：`data/world/room.comments.txt`（467 行，22 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

本区是「私人宅院（独乐居 / 彩虹居 / 盘龙居）」模板与通用私宅 NPC/物品定义区，LPC 中大量 `//**` 注释掉的 `PRIVATE_ROOM` / `ROOM_OWNER` / `ROOM_ID` 占位符，转换器只保留实际生效分支与房间门/藤椅/画纸等动作。

---

## 1. qianting.c — 前庭大门 push / close / long / valid_leave

**LPC 源**：`C:/files/git/mud/d/room/qianting.c`

**原注释**：
```
# if (dir != "north" || ! objectp(ob) || ! living(ob))  →
# if (ob->is_owner(me))  →  弯腰对$n道：“请进！”
# if (ob->is_owner_permit(me))  →  即然是主人的朋友……
# ==== CONDITIONAL BRANCHES (valid_leave) ====
# if (present("lao jiaren"))  →  long()
# if (query("gate") != "open")  →  long()
# ... do_close / do_push 的 laopu 分支
```

**核验**：`qianting.c::create()` 中 `set("objects", (["/d/room/roomnpc/laopu" : 1]))` 与 `room_owner*` 全部 `//**` 注释；`room.ucl` `rooms.qianting` 也未放置 `laopu`，因此运行时 `ob = present("saodi laopu", this_object())` 恒 nil，`valid_leave` 直落 `::valid_leave`，`do_push`/`do_close` 走「无守卫」分支。`do_push`/`do_close` 的双向门状态机已由 `lib/kantele/world/room_actions/room/panlong/{qianting,zoudao}/{push,close}.ex` + `Gate` 实现，10 秒自动关门还原；`long()` 动态追加「一老家人慢慢的挥舞着扫把」与门状态文案因 `laopu` / `sort_string` 未接入而保留静态 description。

**差异**：`long()` 的 `message_sort` 折叠与 `laopu` 守卫分支不生效（LPC 源本就注释掉了 NPC 摆放，仅占位符行为）。

---

## 2. xiaoyuan.c — reset / query_room_id

**LPC 源**：`C:/files/git/mud/d/room/xiaoyuan.c`

**原注释**：
```
# RAW BLOCK: reset
# reset: ::reset(); "/adm/npc/luban"->come_here();
# if (arg && !undefinedp(room_type[arg]))  →
# UNHANDLED FUNCTION: query_room_id / reset
```

**核验**：`room_type = (["dule":"独乐居","caihong":"彩虹居","panlong":"盘龙居"])` 是 `query_room_id(arg)` 的静态映射；`room.ucl` `room_exits.xiaoyuan` 已按 `west/dule/caihong/panlong` 四向接好，`room_characters.xiaoyuan` 已放置 `jinlin`。`/adm/npc/luban` 属管理 NPC（`come_here()`）；ex 侧 `Kantele.House` 为审批建房流程，无 `reset()` 重刷 luban 的对应钩子。

**差异**：`query_room_id` 无消费端（无 LPC `query("room_id")` 调用链）；`reset()` 重刷 luban 由 `Kantele.House` 审批流程替代。

---

## 3. caihong/houyuan.c — do_sit / valid_leave（藤椅）

**LPC 源**：`C:/files/git/mud/d/room/caihong/houyuan.c`

**原注释**：
```
# if (me->query_temp("has_sit"))  →  $N掸掸尘土，站了起来。
# if (me->query_temp("has_sit"))  →  $N坐在那里摇啊摇，好不惬意。
# UNHANDLED FUNCTION: do_sit
```

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/room/sit.ex` + `room_action_handlers.ex` 注册 `"room:houyuan" => %{"do_sit" => ...}`：
- 已坐 → 房间广播「$N坐在那里摇啊摇，好不惬意。\n」
- 未坐 → `PlayerMeta.put_temp("has_sit", 1)` + `Records.save` + 广播「$N找了的地方作了下来，看上去轻松多了。\n」
- 离开：`lib/kantele/world/room_leave_handlers.ex` 为 `room:houyuan` 的 `south` 出口配置 `delete_temp_on_exit: ["has_sit"]` 与新增 `delete_temp_vision`「$N掸掸尘土，站了起来。\n」，仅当 `has_sit` 实际存在时删除并广播。

**差异**：无。

---

## 4. npc/jinlin.c — accept_ask（五行童子金临）

**LPC 源**：`C:/files/git/mud/d/room/npc/jinlin.c::accept_ask`

**原注释**：`# UNHANDLED FUNCTION: accept_ask`

**LPC 原文**：`message_vision("$N半答不理的说：有啥事问我师傅去，别烦我。\n", this_object()); return 1;`（忽略 topic，不扣物品）。

**ex 实现（本次补齐）**：`lib/kantele/world/inquiry_handlers/jinlin_ask.ex` + `inquiry_handlers.ex` 注册 `"jinlin_ask"`；`room.ucl` `characters.jinlin.inquiries = [ { key = "" value = { kind = "jinlin_ask" } } ]`（空串键经 `String.contains?/2` 命中任意非空 ask 关键词），由 `NpcShopEvent.handle_inquiry_script` 分发，房间广播同文案。`accept_object` 的「边儿去！东西不要给我。」已由 `accept = [{ kind = "any" accept = false }]` 承载。

**差异**：无。

---

## 5–9. obj/{advance,card,paper,super,ultracard}.c — 免费卡与宣纸

**LPC 源**：`C:/files/git/mud/d/room/obj/{advance,card,paper,super,ultracard}.c`

**原注释**：四张免费卡的 `create`/`long`/`query_autoload`；宣纸的 `create`/`do_draw`/`do_clear`/`long`/`query_autoload`/`autoload`。

### 5/6/8/9 免费卡（advance / card / super / ultracard）

**类别覆盖**：`obj/*.c`（涵盖 advance/card/super/ultracard 免费卡，与 paper 宣纸同目录下均已按类别覆盖）

**回调函数**：`long`、`query_autoload`。

**ex 实现（本次补齐）**：`room.ucl` 四张卡补齐 `long()` 文案（经 `MONEY_D->price_str` 折为「一千两黄金 / 二千五百两黄金 / 二万两黄金」）与 `meta.fee_free = 10000000 / 25000000 / 200000000 / 2000000000`；`lib/kantele/world/item.ex` `Item.Meta` 新增 `:fee_free` 字段，`lib/kantele/world/loader.ex` `parse_item_meta/2` 读取 `to_int/1`。

**差异**：`query_autoload() { return 1; }` 与住房购买时的免费额度核销消费端尚未移植（P7 只落字段，不改现有行为）；`clonep() → set_default_object(__FILE__)` 由 UCL 静态定义承载。

### 7 paper.c — 宣纸作画 / 擦除

**ex 实现（本次补齐）**：`lib/kantele/world/item_actions/paper.ex` + `item_action_handlers.ex` 注册 `"do_draw"` / `"do_clear"`，`room.ucl` `items.paper.actions` 挂 `draw` / `clear`：
- 门顺序与 LPC 逐字对齐：无参 → 「你想画什么？打算画(draw here)这里的风景么？\n」；`arg != "here"` 且无 `present(arg, environment(me))` → 「这里没有你想要画的东西。\n」；`query("draw")` → 「这张纸已经画了东西，如果想再画需要先抹去(clear)。\n」。
- 广播「$N拿出一支笔，在纸上不知道画了些什么。」（`exclude_actor: true`，对应 `message(..., ({ me }))`）。
- `drawing` 技能 `<30 / <80 / >=80` 三档：风景（`here`）、人物（`is_character`）、物品三支各自文案与 `draw/type`、`draw/content`、`draw/info`（`unknow` 或 `id` / `base_name`），并置 `no_sell = 1`、`value = 1`。
- `clear <paper>`：匹配 `Item.matches?`，未画过给「上面干干净净的什么也没有，不用再擦了。\n」；否则房间广播「$N轻轻的将纸插抹干净。」并删除 `draw/*`、`no_sell`、`value`。

**差异**：
- 画作内容持久化在**实例** `meta["draw/type"|"draw/content"|"draw/info"]`，与 LPC `set("draw/...")` 语义对应；`long()` 由 `query("draw/type") ? query("draw/content") : query("long")` 动态返回，ex 展示仍读模板 description。
- 人物高技能档对 `userp(ob)` 的衣着/裸体与 `LOOK_CMD->description(ob)` 细节简化为 NPC 通用「摊看纸来，原来上面画的是{npc}，果然传神之至，庶几破纸而出。\n」；`autoload` 的 `"type|content|info"` 反序列化尚未接线。
- `conn.private.paper_targets` 可注入可画目标，生产路径从房间角色与地上物品实例读取。

---

## 10. panlong/huayuan.c — do_sit / valid_leave（后花园藤椅）

**LPC 源**：`C:/files/git/mud/d/room/panlong/huayuan.c`

**原注释**：与 `caihong/houyuan.c` 同两条 `has_sit` 分支 + `UNHANDLED FUNCTION: do_sit`。

**ex 实现（本次补齐）**：共用 `lib/kantele/world/room_actions/room/sit.ex`，`room_action_handlers.ex` 注册 `"room:huayuan" => %{"do_sit" => ...}`；`RoomLeaveHandlers` 为 `room:huayuan` 的 `up/down/south/east/west` 五出口删除 `has_sit` 并广播「$N掸掸尘土，站了起来。\n」。

**差异**：无。

---

## 11. panlong/shufang.c — do_sign（签发手谕）

**LPC 源**：`C:/files/git/mud/d/room/panlong/shufang.c::do_sign`

**原注释**：`# if (me->is_busy()) →` / `# UNHANDLED FUNCTION: do_sign`

**核验**：LPC `init()` 的 `add_action("do_sign", "sign")` 与 `is_room_owner(me)` 门槛均 `//**` 注释，UCL `rooms.shufang.actions = { sign = "do_sign" }` 保留了动作登记。

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/room/shufang/sign.ex` + `room_action_handlers.ex` 注册 `"room:shufang" => %{"do_sign" => ...}`：
- `Combat.busy?` → 「你现在还忙着呢。\n」
- 房间广播「$N抽过一张纸，拿起笔来，在上面画符似的写了些东西。\n」+ 私发「你写好一份手谕。\n」
- 生成 `room:pass` 实例放入背包，实例 meta 记 `"name" => "<玩家名>手谕"`、`"aliases" => ["pass", "room_owner pass"]`、`"description"`；`Combat.start_busy(4 + random(4))`（4..7 轮）并 `Records.save`。

**差异**：背包存档 `Consumable.serialize/1` 只序列化消耗余量键，故手谕重载后名称回落模板「手谕」，`"pass"` 别名仍可用；`PRIVATE_ROOM` 房主占位符未落地。

---

## 12. panlong/zhongting.c — valid_leave（中庭守卫）

**LPC 源**：`C:/files/git/mud/d/room/panlong/zhongting.c::valid_leave`

**原注释**：
```
# if (dir != "north" || ! objectp(ob) || ! living(ob))  →
# if (ob->is_owner(me))  →  弯腰对$n道：“请进！”
# if (present(query("room_owner_id") + " pass", me))  →  即然有主人的手谕……
```

**核验**：`create()` 中 `set("objects", (["/d/room/roomnpc/shouwei" : 1]))` 与 `coagents` 全部 `//**` 注释，`room.ucl` `rooms.zhongting` 也未放置 `shouwei`，故 `ob = present("shou wei", this_object())` 恒 nil，LPC 自身即直接 `return ::valid_leave(me, dir)`。

**差异**：守卫分支在 LPC 源码中亦未启用；手谕物品由 #11 `do_sign` 生成，`"<room_owner_id> pass"` 别名暂无房主 id 来源。

---

## 13. panlong/zoudao.c — do_push / do_close

**LPC 源**：`C:/files/git/mud/d/room/panlong/zoudao.c`

**原注释**：`COMPLEX IF: if (! n) ...` 与 `gate`/`n` 分支。

**ex 实现**：`lib/kantele/world/room_actions/room/panlong/zoudao/{push,close}.ex` + `Gate` 双向门状态机（与 #1 `qianting` 配对），已收录在 `room_action_handlers_test.exs`。

**差异**：无（无 `saodi laopu` 时 LPC 走同一分支；`n = 1` 定时自动关门由 10 秒 timer 还原）。

---

## 14–18. roomnpc/{laopu,puren,shouwei,teagirl,yahuan}.c — 私宅 NPC 交互

**LPC 源**：`C:/files/git/mud/d/room/roomnpc/*.c`

**原注释**：`accept_object` / `accept_fight` / `accept_hit` / `accept_kill` / `greeting` / `do_tea` / `init` 条件分支。

**核验与实现**：
- `laopu` / `shouwei`：`room.ucl` `characters.laopu` 与 `characters.shouwei` 已完整落 `accept`（`money` 收礼「对{npc}施了一礼。」、`any` 拒收）与 `engage`（`fight/hit/kill` 三句逐字拒绝/离开文案）、`init.add_actions = ["invite","show"]`、`combat` 数值与 `carry`；两 NPC 在 LPC 私宅系统里由 `PRIVATE_ROOM` 动态克隆，ex UCL 未摆进任何房间。`do_wield`/`do_unwield` 为 `F_GUARDER` 空实现。
- `puren`：`room.ucl` `characters.puren` 含全盘 `accept`，并已在 `emei`、`kunlun`、`taohua` 等区放置。
- `yahuan`：`room.ucl` `characters.yahuan` 含 `accept` / `greetings` / `greet_delay = 1`，已在 `baituo`、`changan`、`tiezhang`、`yanziwu`、`zhongzhou` 等区放置。
- `teagirl`：`room.ucl` `characters.teagirl` 含 `init.add_actions = ["tea"]`、`greetings`、`accept`；`do_tea`（生成 `/d/wudang/obj/xiangcha`、`command("say 这是您的茶。")`、give、`start_busy(5 + random(4))`）因该 NPC 未摆入房间且 `NpcActionHandlers` 无 `"tea"` 动词而暂不生效。

**差异**：`is_owner(who)` / `owner_is_present()` 依赖私宅房主字段（LPC 中亦由 `PRIVATE_ROOM` 注入），ex 侧统一按「非房主」分支；`teagirl.do_tea` 与 `laopu/shouwei` 动态摆放待私宅房主系统接入。

---

## 19–22. roomobj/{mantou,pass,rice,soup}.c — 私宅通用食物/手谕/汤碗

**LPC 源**：`C:/files/git/mud/d/room/roomobj/*.c`

**原注释**：均为 `if (clonep()) set_default_object(__FILE__); else { ... }`。

**ex 实现（本次补齐）**：`room.ucl` 四物品静态定义；`mantou`/`rice` 补 `meta.food_remaining = 4`（对应 LPC `food_remaining = 4` + `food_supply = 30`，后者由 `food = 30` 承载），`eat_command.ex` 与 `Item.Consumable` 支持逐口扣减；`soup` 带 `max_liquid = 4` 与 `liquid` 块（`remaining = 6`、`drunk_supply = 30`）；`pass` 为 #11 `do_sign` 的手谕模板。

**差异**：`set_default_object(__FILE__)` 由 UCL 静态定义承载；`F_LIQUID` 的饮用走通用 `drink_command.ex`。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/room.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（含新增 `test/kantele/world/room_comments_test.exs` 6 项） | 14 tests, 0 failures ✅ |
| `room.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 3、10 | `caihong/houyuan.c`、`panlong/huayuan.c::do_sit/valid_leave` | 藤椅坐下/起身 `has_sit` | `room_actions/room/sit.ex` + `room_action_handlers.ex` + `room_leave_handlers.ex`（新增 `delete_temp_vision`） |
| 4 | `npc/jinlin.c::accept_ask` | 任意话题半答不理广播 | `inquiry_handlers/jinlin_ask.ex` + `inquiry_handlers.ex` + `room.ucl` |
| 5–9 | `obj/{advance,card,paper,super,ultracard}.c` | 免费卡 `long`/`fee_free`；宣纸 `do_draw`/`do_clear` | `item.ex`/`loader.ex` + `item_actions/paper.ex` + `item_action_handlers.ex` + `room.ucl` |
| 11 | `panlong/shufang.c::do_sign` | 签发手谕 + busy 4..7 | `room_actions/room/shufang/sign.ex` + `room_action_handlers.ex` |
| 19–20 | `roomobj/{mantou,rice}.c` | `food_remaining = 4` 逐口食物 | `room.ucl` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 1、12–13 | `qianting.c`、`zhongting.c`、`zoudao.c` | `laopu` / `shouwei` 守卫分支、`long()` 的 `message_sort` | LPC 源本就 `//**` 注释掉 NPC 摆放，UCL 亦未放置；门状态机已覆盖 |
| 2 | `xiaoyuan.c::reset/query_room_id` | 管理 NPC luban 重刷与房型查询 | `Kantele.House` 审批流程替代，`query_room_id` 无消费端 |
| 5–6、8–9 | `obj/{advance,card,super,ultracard}.c` | `fee_free` 无住房购买核销消费端、`query_autoload` | 字段与文案已落库（P7），待住房购买系统接线 |
| 7 | `obj/paper.c::long/autoload` | 人物高技能衣着细节与 `"type|content|info"` 反序列化 | 画作内容存实例 meta，展示读模板 description |
| 11 | `panlong/shufang.c::do_sign` | 手谕自定义名称不进背包存档 | `Consumable.serialize/1` 仅存余量键，重载回落模板「手谕」 |
| 14–18 | `roomnpc/*.c` | `is_owner` / `owner_is_present` / `teagirl.do_tea` / 动态克隆 | 依赖尚未移植的私宅房主系统；`puren`/`yahuan` 在各区已生效 |
| 19–22 | `roomobj/*.c` | `set_default_object(__FILE__)` | UCL 静态定义承载 |
