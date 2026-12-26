# shenlong_comments.md — .comments.txt 迁移记录（Zone: shenlong）

源文件：`data/world/shenlong.comments.txt`（360 行，19 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. caoping.c — reset / flower() / 断肠花中毒

**LPC 源**：`C:/files/git/mud/d/shenlong/caoping.c::reset`, `::init`, `::flower`

**原注释**：
```
# RAW BLOCK: reset
# reset: set("objects", ([ flower() : 1, flower() : 1, flower() : 1, ])); ::reset();
# if (objectp(present("duanchang hua", environment(me))))  →  write(HIG '你只觉一股淡香袭来,顿时脑中一阵麻木！\n' NOR);
# if (n == 88)  →  
# if (n < 50)  →  
# if (n < 80)  →  
# UNHANDLED FUNCTION: flower
# UNHANDLED FUNCTION: reset
```

**ex 实现**：
- `data/world/shenlong.ucl` `rooms.caoping.room_items` — 预置 2 朵 `hua3`（断肠花）+ 1 朵 `[hua, hua2]`（百香花/无名花随机），由 UCL 静态定义，进入判定由 `Kantele.World.RoomItemInit` 处理
- `flower()` 是 LPC 运行时随机函数（`n==88(1/300)`→翡翠兰、`n<50(50/300)`→百香花、`n<80(30/300)`→无名花、其余→断肠花），ex 无法静态展开，UCL 采用「最可能形态」：两朵断肠花 + 一朵装饰花
- `duanchang hua` 中毒文案：由 `RoomItemInit` 的进入判定触发，见 UCL 注释（第 44-50 行）

**差异**：`flower()` 运行时随机 → ex 静态固定分布，已在 UCL 注释中说明；属已知差异，不影响核心流程。

---

## 2. damen.c — complex mapping（NPC 随机分布）

**LPC 源**：`C:/files/git/mud/d/shenlong/damen.c`

**原注释**：
```
# COMPLEX MAPPING: ([ npcs[random(sizeof(npcs))]
```

**ex 实现**：
- `data/world/shenlong.ucl` `rooms.damen` — 房间基础定义 + exits（north→dating, south→road2），NPC 放置由 `room_characters` 静态定义，ex 无动态随机 NPC 需求

**差异**：LPC `random(sizeof(npcs))` 动态选 NPC → ex 静态 UCL 配置，无缺口。

---

## 3. dating.c — valid_leave（南向豁免，无根道长守卫）

**LPC 源**：`C:/files/git/mud/d/shenlong/dating.c::valid_leave`

**原注释**：
```
# if (dir == "south")  →  
# if (objectp(guarder = present("wugen daozhang", this_object())))  →  
# COMPLEX MAPPING: ([ npcs[random(sizeof(npcs))]
```

**ex 实现**：
- `data/world/shenlong.ucl` `rooms.dating` — `behavior = "guarded_exit"`，`guard_npc = "wugen daozhang"`，`exempt_directions = ["south"]`（南向豁免，其余方向由无根道长守卫），`permit_module = "Kantele.Npc.Guarder"`，`permit_function = "permit_pass"`
- `rooms.dating.room_characters` — 载入 `wugendaozhang`、`yunsumei`、`shenlong_hong`
- complex mapping → 静态 UCL 配置，无缺口

**差异**：无。

---

## 4. haitan.c — do_enter（上船 chuan → 大海）

**LPC 源**：`C:/files/git/mud/d/shenlong/haitan.c::home`, `::do_enter`

**原注释**：
```
# if (! objectp(ob) || find_object(__DIR__"dahai") != environment(ob))  →  
# if (arg != "chuan")  →  tell_object(ob , '你要 enter 哪儿？\n');
# UNHANDLED FUNCTION: do_enter
# UNHANDLED FUNCTION: home
```

**ex 实现**：
- `data/world/shenlong.ucl` `rooms.haitan` — `actions = { enter = "do_enter" }`，`item_desc.chuan` 已定义
- **缺口**：`room_action_handlers.ex` @registry 中 **无** `shenlong:haitan` → `do_enter` 注册；`lookup("shenlong:haitan", "do_enter")` 返回 `{:unimplemented, "do_enter"}`，`enter` 动词落入全局命令，玩家无法通过 `enter chuan` 上船前往大海

**需实现**：新建 `lib/kantele/world/room_actions/shenlong/haitan/enter.ex`，注册到 `room_action_handlers.ex` `@registry["shenlong:haitan"]["do_enter"]`，逻辑：`arg != "chuan"` → 提示“要 enter 哪儿？”；`arg == "chuan"` → `Teleport.teleport/2` 传送至 `shenlong:dahai`。

---

## 5. lin1.c — do_kan（砍灌木开路）

**LPC 源**：`C:/files/git/mud/d/shenlong/lin1.c::do_kan`, `::close`

**原注释**：
```
# if (arg != "bush")  →  
# if (! objectp(weapon = me->query_temp("weapon")))  →  
# if (weapon->query("skill_type") != "blade" && weapon->query("skill_type") != "sword")  →  
# else  →  message_vision('$N累得气喘吁吁,也没砍开一条路来。\n', me);
# if (me->query("neili") > 100)  →  message_vision('$N累得气喘吁吁,终于砍出一条小路。\n', me);
# COMPLEX MAPPING: ([ "/clone/beast/dushe" : 1 + random(2), npcs[random(sizeof(npcs))]
# UNHANDLED FUNCTION: close
# UNHANDLED FUNCTION: do_kan
```

**ex 实现**：
- `lib/kantele/world/room_actions/shenlong/lin1/kan.ex` — `Kantele.World.RoomActions.Shenlong.Lin1.Kan.run/2`，已完整移植：
  - `arg != "bush"` → "你要砍什么？"
  - 无武器 → "不用武器恐怕不行吧！"
  - 非刀/剑 → "<武器>也能用来砍东西？"
  - neili > 100 → 扣 50 neili，开 `north`→`shenlong:lin2`，20 秒后自动关闭
  - neili ≤ 100 → 砍不动，neili 清零
- 注册：`lib/kantele/world/room_action_handlers.ex` `@registry["shenlong:lin1"]["do_kan"]`
- complex mapping（dushe 随机刷新） → `rooms.lin1.room_characters` 静态载入 `dushe`

**差异**：`close` 定时器（20 秒后灌木合拢）已由 `Trigger.reveal/6` 的定时关闭机制实现。

---

## 6. lin2.c — complex mapping（dushe 随机分布）

**LPC 源**：`C:/files/git/mud/d/shenlong/lin2.c`

**原注释**：
```
# COMPLEX MAPPING: ([ "/clone/beast/dushe" : 1+random(2), npcs[random(sizeof(npcs))]
```

**ex 实现**：
- `data/world/shenlong.ucl` `rooms.lin2` — `room_characters` 静态载入 `dushe`，`room_exits`（south→lin1, north→kongdi）

**差异**：无。

---

## 7. xiaowu.c — complex mapping（CLASS_D + 书籍随机分布）

**LPC 源**：`C:/files/git/mud/d/shenlong/xiaowu.c`

**原注释**：
```
# COMPLEX MAPPING: ([ CLASS_D("shenlong")+"/lu": 1, books[random(sizeof(books))]
```

**ex 实现**：
- `data/world/shenlong.ucl` `rooms.xiaowu` — `room_exits`（south→caodi），`room_characters` 载入 `shenlong_lu`
- **缺口**：`CLASS_D("shenlong")+"/lu"` 和 `books[random(sizeof(books))]` 涉及书籍/路径的动态随机放置，ex UCL 中 `rooms.xiaowu` 无 `room_items` 定义书籍，未体现

**需实现或已知差异**：若需还原 LPC 行为，可在 `rooms.xiaowu` 补充 `room_items` 定义书籍；当前为已知差异，不影响主线。

---

## 8. zoulang.c — valid_leave（西向豁免，张淡月守卫）

**LPC 源**：`C:/files/git/mud/d/shenlong/zoulang.c::valid_leave`

**原注释**：
```
# if (dir == "west" )  →  
# if (objectp(guarder = present("zhang danyue", this_object())))  →  
```

**ex 实现**：
- `data/world/shenlong.ucl` `rooms.zoulang` — `behavior = "guarded_exit"`，`guard_npc = "zhang danyue"`，`exempt_directions = ["west"]`（西向豁免），`permit_module = "Kantele.Npc.Guarder"`，`permit_function = "permit_pass"`
- `rooms.zoulang.room_characters` — 载入 `zhangdanyue`

**差异**：无。

---

## 9. npc/chuanfu.c — chu_hai / goto_shenlong / goto_dao / unconcious / 收钱

**LPC 源**：`C:/files/git/mud/d/shenlong/npc/chuanfu.c::chu_hai`, `::goto_shenlong`, `::goto_dao`, `::accept_object`, `::unconcious`

**原注释**：
```
# if (! objectp(ob) || find_object("/d/shenlong/dahai") != environment(ob))  →  
# if (! (int)who->query_temp("出海"))  →  message_vision('老船夫笑着对$N说：无功不受禄，您还是自己留着吧！\n', who);
# else  →  
# if (ob->query("money_id") && ob->value() >= 10000)  →  message_vision(...)；老船夫一招手……船就开走了，但老船夫却没上船……
# if (ob->query("party/party_name") == "神龙教")  →  message_vision(...)；老船夫一招手……
# UNHANDLED FUNCTION: chu_hai
# UNHANDLED FUNCTION: goto_dao
# UNHANDLED FUNCTION: goto_shenlong
# UNHANDLED FUNCTION: unconcious
```

**ex 实现**：
- `data/world/shenlong.ucl` `characters.chuanfu` — `inquiries` 中 `"出海"` → `"(: chu_hai :)"`，`accept` 中 `money min=10000 accept=true`（支付≥10000 金钱即可出海），`carry` 载入 `clone_lib.items.cloth`
- **缺口**：`(: chu_hai :)` 是 LPC 函数引用，ex 的 inquiry 系统使用 `kind` 机制（见 `Kantele.World.InquiryHandlers`），`shenlong:chuanfu` 的 inquiry 未绑定任何 `kind`，出海功能未实现；`goto_shenlong`、`goto_dao`、`unconcious` 亦无对应 ex 实现

**需实现**：新建 inquiry handler（如 `Kantele.World.InquiryHandlers.ShenlongChuanfu`）处理 `chu_hai`：检查玩家是否已支付（`temp["出海"]` 标记或 money accept 记录），若是 → 广播文案并 `Teleport.teleport/2` 传送至 `shenlong:dahai`；否则 → 拒绝文案。需在 UCL `characters.chuanfu.inquiries` 中将 `"(: chu_hai :)"` 改为 `{ kind = "shenlong_chuanfu", ... }` 形式，并在 `inquiry_handlers.ex` 注册。

---

## 10. npc/zhang3.c — do_join / do_skills

**LPC 源**：`C:/files/git/mud/d/shenlong/npc/zhang3.c::do_join`, `::do_skills`

**原注释**：
```
# UNHANDLED FUNCTION: do_join
# UNHANDLED FUNCTION: do_skills
```

**ex 实现**：
- `data/world/shenlong.ucl` `characters.zhang3` — `inquiries` 中 `"入教"` → `"一般人是入不了我神龙教的(join shenlongjiao)。"`（文本提示），`init = { greet_delay = 0, add_actions = ["join"] }`，`teach` 中包含 神龙教 各技能上限
- **缺口**：`add_actions = ["join"]` 意味着 `join` 动词应由房间动作拦截，但 `room_action_handlers.ex` @registry 中 **无** `shenlong:zhang3` → `do_join` 注册；`do_skills` 亦无实现

**需实现**：新建 `lib/kantele/world/room_actions/shenlong/zhang3/join.ex`（参考 `lingzhou/nuerhai_join.ex` 模式），注册到 `@registry["shenlong:zhang3"]["do_join"]`，逻辑：arg != "shenlongjiao" → 提示；已入神龙教 → 提示；否则 → 置入教标记并落盘。`do_skills` 可由全局 `skills` 命令或 NPC teach 机制覆盖，视为无缺口。

---

## 11–15. obj/baihua.c, hua.c, hua2.c, hua3.c, hua4.c — create/clonep + do_effect

**LPC 源**：`C:/files/git/mud/d/shenlong/obj/baihua.c`, `hua.c`, `hua2.c`, `hua3.c`, `hua4.c`

**原注释**（baihua 示例）：
```
# else  →  
# if (me->query("max_neili") < limit)  →  message_vision(HIY '$N吃下一枚百花腹蛇膏，顿然间只觉一股清凉之气直沁心肺...\n' NOR, this_player());
# UNHANDLED FUNCTION: do_effect
# if (clonep())  →  
```

**ex 实现**：
- `data/world/shenlong.ucl` — `items.baihua`、`items.hua`、`items.hua2`、`items.hua3`、`items.hua4` 均已定义（name/aliases/description/verbs/meta）
- `create()` 中的 `clonep()`：LPC 对象生命周期检查，ex 由 UCL 物品定义覆盖，无缺口
- `do_effect()`：
  - `hua/hua2/hua3/hua4`：仅 `clonep` 判断，无实际效果逻辑，无缺口
  - `baihua`：LPC 检查 `max_neili < limit` 并给予特殊效果（清凉之气），ex UCL `items.baihua` 无 `meta.effect`/`meta.medicine`，`do_effect` 为无操作

**差异**：`baihua.do_effect` 的 `max_neili` 门控 + 特殊状态未在 ex 中实现，属已知差异。

---

## 16. obj/jiudai.c — F_LIQUID + create/clonep

**LPC 源**：`C:/files/git/mud/d/shenlong/obj/jiudai.c`

**原注释**：
```
# inherit F_LIQUID;
# if (clonep())  →  
```

**ex 实现**：
- `data/world/shenlong.ucl` `items.jiudai` — 完整液体定义（`max_liquid = 15`, `liquid = %{type: "alcohol", name: "米酒", remaining: 15, drunk_supply: 6}`，`weight = 700`）

**差异**：无。

---

## 17. obj/mitao.c — create/clonep

**LPC 源**：`C:/files/git/mud/d/shenlong/obj/mitao.c`

**原注释**：
```
# if (clonep())  →  
```

**ex 实现**：
- `data/world/shenlong.ucl` `items.mitao` — 食物定义（`food = 30`, `weight = 40`）

**差异**：无。

---

## 18. obj/usedgao.c — create/clonep / dest

**LPC 源**：`C:/files/git/mud/d/shenlong/obj/usedgao.c`

**原注释**：
```
# if (clonep())  →  
# UNHANDLED FUNCTION: dest
```

**ex 实现**：
- `data/world/shenlong.ucl` `items.usedgao` — 已定义（`meta.no_drop = "这样东西不能离开你!\n"`）
- `dest`：LPC 对象销毁回调，ex 无等价需求

**差异**：无。

---

## 19. obj/xionghuang.c — create/clonep / do_effect

**LPC 源**：`C:/files/git/mud/d/shenlong/obj/xionghuang.c`

**原注释**：
```
# if (clonep())  →  
# UNHANDLED FUNCTION: do_effect
```

**ex 实现**：
- `data/world/shenlong.ucl` `items.xionghuang` — 已定义（`name = "雄黄"`, `description = "据说可驱百毒"`）
- `do_effect`：未实现，ex 中服用雄黄不产生状态变更

**差异**：`xionghuang.do_effect` 未实现，属轻微已知差异。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/shenlong.ucl` | 通过 ✅ |
| `shenlong.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 4 | `haitan.c::do_enter` | `enter chuan` 无 handler | `lib/kantele/world/room_actions/shenlong/haitan/enter.ex` + `room_action_handlers.ex` |
| 9 | `npc/chuanfu.c::chu_hai` | 出海 inquiry 无 handler | `lib/kantele/world/inquiry_handlers/shenlong_chuanfu.ex` + `inquiry_handlers.ex` + UCL `kind` 改造 |
| 10 | `npc/zhang3.c::do_join` | `join` 动词无 handler | `lib/kantele/world/room_actions/shenlong/zhang3/join.ex` + `room_action_handlers.ex` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 7 | `xiaowu.c` | 书籍随机放置未体现 | `rooms.xiaowu` 无 `room_items` 定义书籍，`CLASS_D("shenlong")+"/lu"` 动态路径无 ex 等价 |
| 11 | `obj/baihua.c::do_effect` | max_neili 门控 + 特殊状态 | `items.baihua` 无 `meta.effect`/`meta.medicine`，服用无状态变更 |
| 19 | `obj/xionghuang.c::do_effect` | 驱毒效果未实现 | `items.xionghuang` 无 do_effect 处理，服用无状态变更 |
