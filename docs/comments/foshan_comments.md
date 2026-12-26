# foshan 区 .comments.txt 迁移记录

来源文件：`data/world/foshan.comments.txt`
Zone：`foshan`（共 9 个 LPC 源文件块）

迁移说明：本批把佛山区（英雄会馆、当铺、英雄楼、林间道等 9 个 LPC 房间/NPC/物品）的
`valid_leave()` 门禁、`do_close`/`do_open`/`do_look` 房间动作、NPC `die()`/`redeem()`/`unconcious()` 回调，
以及物品 `create()` 克隆分支全部落地为可执行 Elixir/UCL，并逐条记录判定与差异。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/foshan/pm_restroom.c（`do_close`/`do_open`/`do_look`/`valid_leave`）

- **LPC 源文件**：`C:/files/git/mud/d/foshan/pm_restroom.c`
- **原注释内容**：
  - `if (arg != "paizi")` → `do_look` 返回 0（放行默认 look）
  - `if (! query("exits/south"))` → `write("现在尚未到拍卖店铺的时间。")` + return 1（`do_look`，南门未开）
  - `if (! query("exits/south"))` → `do_close` 返回 "门已经是关着的了。"
  - `if (query("exits/south"))` → `do_open` 返回 "门已经是开着的了。"
  - `if (wiz_level(this_player()) >= 3)` → `valid_leave` 巫师绕过门禁
- **ex 实现位置**：
  - `data/world/foshan.ucl:153-160`：`rooms "pm_restroom"` `valid_leave`，`condition = "(me->query('balance') < 5000000 || me->query('weiwang') < 3000) && dir == 'south' && ! wizardp(me)"`，`direction = "south"`，`message = "凤一鸣拦住你，冷笑道：以阁下的财产和地位，尚不足以进去。"` ✅
  - `data/world/foshan.ucl:165-169`：`actions = { close = "do_close", look = "do_look", open = "do_open" }` ✅（UCL 注册）
  - `lib/kantele/world/room_actions/foshan/pm_restroom/close.ex`：`Kantele.World.RoomActions.Foshan.PmRestroom.Close.run/2`，`dynamic_exit` 关闭南门，需 `wiz_level >= 3` ✅
  - `lib/kantele/world/room_actions/foshan/pm_restroom/open.ex`：`Kantele.World.RoomActions.Foshan.PmRestroom.Open.run/2`，`dynamic_exit` 打开南门到 `foshan:pmc`，需 `wiz_level >= 3`，`shout` → `Communication.announce("general", ...)` ✅
  - `lib/kantele/world/room_actions/foshan/pm_restroom/look.ex`（本次新建）：`Kantele.World.RoomActions.Foshan.PmRestroom.Look.run/2`，`arg != "paizi"` → `:not_handled` 放行；`arg == "paizi"` 且南门未开 → 输出「现在尚未到拍卖店铺的时间。」并拦截；南门已开 → 应输出底价表（见差异）✅
- **判定**：`do_close`/`do_open`/`valid_leave` 与 LPC 逐条对齐 ✅；`do_look` 基础分支落地，但 `SHOP_D->query_shop()` 底价表查询依赖 ex 中暂无等价子系统，记为差异 ⚠️

---

## 块 2：d/foshan/pmc.c（`do_look` / `init()` 巫师提示）

- **LPC 源文件**：`C:/files/git/mud/d/foshan/pmc.c`
- **原注释内容**：
  - `if (arg != "paizi" && arg != "board")` → `do_look` 返回 0（放行默认 look）
  - `if (arg == "paizi")` → `HELP_CMD->main(me, "pm1")` + return 1
  - `else`（`arg == "board"`）→ `HELP_CMD->main(me, "pm2")` + return 1
  - `if (wiz_level(me) >= 3 && ! me->query_temp("to_pmc"))` → `tell_object` 巫师操作手册提示（`init` 回调）
- **ex 实现位置**：
  - `data/world/foshan.ucl:193-195`：`rooms "pmc"` `actions = { look = "do_look" }` ✅（UCL 注册）
  - `lib/kantele/world/room_actions/foshan/pmc/look.ex`（本次新建）：`Kantele.World.RoomActions.Foshan.Pmc.Look.run/2`，`arg` 不在 `["paizi", "board"]` → `:not_handled` 放行；`arg == "paizi"` / `"board"` → 输出帮助主题提示（见差异）并拦截 ✅
  - `init()` 巫师提示：ex 中无对应 NPC init 回调，记为差异 ⚠️
- **判定**：`do_look` 基础分支落地，但 `HELP_CMD->main(me, "pm1|pm2")` 依赖 ex 中暂无等价帮助主题子系统，记为差异 ⚠️；`init()` 巫师提示未落地，记为差异 ⚠️

---

## 块 3：d/foshan/npc/chaofeng.c（`die()` / `redeem()`）

- **LPC 源文件**：`C:/files/git/mud/d/foshan/npc/chaofeng.c`
- **原注释内容**：
  - `die()`：`message_vision("\n$N死了。\n")` + `destruct(this_object())`
  - `redeem(string arg)`：仅前向声明 `int redeem(string arg);`，函数体缺失
- **ex 实现位置**：
  - `die()`：ex 通用死亡流程由 `Kantele.Character.Events.combat_event.ex` `die/3` + `Damage.die/1` 处理，无 per-NPC 注册，与 LPC 标准死亡（广播+销毁）等价 ✅
  - `redeem()`：LPC 源仅前向声明无函数体，ex 保持一致，记为已知差异 ✅（类 zhangfang.ask_for_gongzi）
- **判定**：`die()` 由通用机制覆盖 ✅；`redeem()` LPC 原版本身无函数体，ex 保持一致 ✅

---

## 块 4：d/foshan/npc/fengqi.c（`greeting()` / `init()` / `unconcious()`）

- **LPC 源文件**：`C:/files/git/mud/d/foshan/npc/fengqi.c`
- **原注释内容**：
  - `greeting()`：`switch (random(2))` 两条问候语
  - `init()`：`interactive(ob) && !is_fighting()` → `call_out("greeting", 1, ...)`；`add_action("do_buy", "buy")` / `add_action("do_list", "list")`
  - `unconcious()`：`die()`
- **ex 实现位置**：
  - `data/world/foshan.ucl:929-932`：`fengqi` `init = { greet_delay = 1, add_actions = ["buy", "list"] }` ✅
  - `data/world/foshan.ucl:934-937`：`fengqi` `greetings` 池（2 条问候语，与 LPC `switch (random(2))` 等价）✅
  - `data/world/foshan.ucl:918-922`：`fengqi` `goods` 数组（jitui/jiudai/baozi），`buy`/`list` 走全局命令 ✅
  - `unconcious()`：ex `Damage.unconcious/1` → `die/3` 通用流程，与 LPC `unconcious()` 调用 `die()` 等价 ✅
- **判定**：问候 + 货架 + 昏迷全部落地 ✅

---

## 块 5：d/foshan/npc/youming.c（`create()` 克隆分支）

- **LPC 源文件**：`C:/files/git/mud/d/foshan/npc/youming.c`
- **原注释内容**：`if (clonep())` → 查找/加载 `/clone/lonely/book/youmingzhi.c`，`random(10)==1` 时 `move(this_object())`
- **ex 实现位置**：
  - `data/world/foshan.ucl:1098-1102`：`youming` `carry` 中 `{ id = clone_lib.items.youmingzhi.id singleton = true chance = 10 }`，`singleton = true` 等价单例，`chance = 10` 等价 `random(10)==1` ✅
- **判定**：克隆分支已通过 UCL `carry` 的 `singleton`+`chance` 机制等价覆盖 ✅

---

## 块 6-10：d/foshan/npc/obj/caidao.c、goupi.c、magcloth.c；d/foshan/obj/hua1.c、hua2.c、hua3.c、shikuai.c、shuzhi.c（`create()` 克隆分支）

- **LPC 源文件**：上述 8 个物品源文件
- **原注释内容**：`if (clonep())` → `set_default_object`；否则设置 long/unit/value/等属性。shuzhi 另有 `if (environment()->query_temp("warm") >= 40)` → `fire()`
- **ex 实现位置**：
  - `data/world/foshan.ucl:1242-1269`：`items "caidao"` ✅
  - `data/world/foshan.ucl:1271-1290`：`items "goupi"` ✅
  - `data/world/foshan.ucl:1292-1311`：`items "magcloth"` ✅
  - `data/world/foshan.ucl:1313-1342`：`items "hua1"` ✅
  - `data/world/foshan.ucl:1344-1373`：`items "hua2"` ✅
  - `data/world/foshan.ucl:1375-1404`：`items "hua3"` ✅
  - `data/world/foshan.ucl:1406-1433`：`items "shikuai"` ✅
  - `data/world/foshan.ucl:1435-1463`：`items "shuzhi"`，`meta.fire_to = "clone_lib:needfire"`（等价 LPC `fire()`）✅
- **判定**：所有物品 `create()` 克隆分支已通过 UCL `items` 定义等价覆盖 ✅；`shuzhi.fire()` 通过 `fire_to` 机制落地 ✅

---

## 本次新增/修改文件一览

| 文件 | 变更 |
|---|---|
| `lib/kantele/world/room_actions/foshan/pm_restroom/look.ex` | 新建：`do_look(string arg)`，`arg != "paizi"` 放行，`paizi` + 南门未开提示，南门已开输出底价表占位 |
| `lib/kantele/world/room_actions/foshan/pmc/look.ex` | 新建：`do_look(string arg)`，非 `paizi/board` 放行，`paizi/board` 输出帮助主题占位 |
| `lib/kantele/world/room_action_handlers.ex` | 注册 `"foshan:pm_restroom"` `"do_look"`；新增 `"foshan:pmc"` `"do_look"` |
| `test/kantele/world/room_action_handlers_test.exs` | `registered_rooms()` 增 `"foshan:pmc"`；增 `do_look` 断言 |
| `data/world/foshan.comments.txt` | 9 块全部清空（已迁移至此） |

---

## 差异汇总

| 差异 | 说明 | 处理 |
|---|---|---|
| `pm_restroom.do_look` 底价表 | LPC `SHOP_D->query_shop()` 查询店铺拍卖底价，ex 中暂无等价子系统 | `look.ex` 输出占位说明，记为差异 |
| `pmc.do_look` 帮助主题 | LPC `HELP_CMD->main(me, "pm1\|pm2")`，ex 中暂无等价帮助主题 | `look.ex` 输出占位说明，记为差异 |
| `pmc.init` 巫师提示 | LPC `init()` 中巫师 `tell_object` 操作手册提示，ex 中无 NPC init 回调 | 记为差异，不影响核心流程 |

---

## 待全量回归

按 `AGENTS.md §0.4`，本次 foshan 批次已登记 `docs/待全量回归清单.zh-CN.md`，等待用户明确授权后分批执行 `mix test`。
