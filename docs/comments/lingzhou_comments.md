# lingzhou 区 .comments.txt 迁移记录

来源文件：`data/world/lingzhou.comments.txt`
Zone：`lingzhou`（共 12 个 LPC 源文件块）

迁移说明：本批把灵州区（车马店、边门、皇宫大门、大将军府、一品堂接引堂等 12 个 LPC 房间/NPC/物品）的
`valid_leave()` 门禁、`delete_temp` 副作用、`do_join` 房间动作，以及物品 `create` 全部落地为可执行 Elixir/UCL，
并逐条记录判定与差异。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/lingzhou/biangate.c（`valid_leave()` — 西边门卫拦截）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/biangate.c`
- **原注释内容**：
  - `if (dir == "west" && objectp(present("wei shi", environment(me))))` → 阻断，文案「卫士对你大吼一声：放肆！那不是你能进去的地方。」
- **ex 实现位置**（已有，零新增）：
  - `data/world/lingzhou.ucl:60-67`：`rooms "biangate"` `valid_leave`，`condition = "dir == 'west' && objectp(present('wei shi',environment(me)))"`，`direction = "west"`，`message = "卫士对你大吼一声：放肆！那不是你能进去的地方。"` ✅
- **判定**：与 LPC 逐条对齐 ✅（`dir` 限定、`present` + `objectp` 双条件，`LpcCondition.enforceable?/1` 通过，由 `room.ex:1518` `check_exit_vetoes/4` 执行）

---

## 块 2：d/lingzhou/chema.c（`valid_leave()` — 客店付房租门禁）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/chema.c`
- **原注释内容**：
  - `if (!me->query_temp("rent_paid") && dir == "up")` → 阻断，文案「店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！」
  - `if (me->query_temp("rent_paid") && dir == "west")` → 阻断，文案「店小二跑到门边拦住：客官已经付了银子，怎麽不住店就走了呢！旁人还以为小店伺候不周呢！」
- **ex 实现位置**（已有，零新增）：
  - `data/world/lingzhou.ucl:148-161`：`rooms "chema"` `valid_leave` 两条，分别对应 `up` / `west` 方向的 `rent_paid` 门禁 ✅
  - `lib/kantele/npc/xiaoer.ex`：`accept_object` 中 `rent_paid = 1` 标记（付款后置 temp）✅（既有）
- **判定**：与 LPC 逐条对齐 ✅

---

## 块 3：d/lingzhou/chema2.c（`valid_leave()` — 离开二楼清 rent_paid）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/chema2.c`
- **原注释内容**：
  - `if (dir == "out") me->delete_temp("rent_paid")` → 仅副作用，不阻断；`return ::valid_leave(me, dir)`
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_leave_handlers.ex:39-44`：`@specs["lingzhou:chema2"]`，`delete_temp_on_exit: %{"down" => ["rent_paid"]}` —— LPC 无 `"out"` 出口，实际离开方向为 `"down"`，故映射 `down` → 删除 `rent_paid` ✅
  - `lib/kantele/character/events/move_event.ex`：`MoveEvent.commit/2` 在移动完成后按 `{旧房间 id, 出口方向}` 调用 `RoomLeaveHandlers.run/3` ✅（既有）
- **判定**：与 LPC 逐条对齐（副作用等价；LPC 的 `"out"` 在 ex 中对应实际可用的 `"down"` 出口）✅

---

## 块 4：d/lingzhou/gonggate.c（`valid_leave()` — 皇宫大门卫士拦截）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/gonggate.c`
- **原注释内容**：
  - `if (dir == "north" && objectp(present("wei shi", environment(me))))` → 阻断，文案「卫士对你大吼一声：放肆！那不是你能进去的地方。」
- **ex 实现位置**（已有，零新增）：
  - `data/world/lingzhou.ucl:373-380`：`rooms "gonggate"` `valid_leave`，`condition = "dir == 'north' && objectp(present('wei shi',environment(me)))"`，`direction = "north"`，`message = "卫士对你大吼一声：放肆！那不是你能进去的地方。"` ✅
- **判定**：与 LPC 逐条对齐 ✅

---

## 块 5：d/lingzhou/jiangjungate.c（`valid_leave()` — 大将军府南门复杂门禁）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/jiangjungate.c`
- **原注释内容**：
  - `wei = present("xiao wei", environment(me))`；`if (dir != "south" || ! objectp(wei) || ! living(wei))` → 放行
  - `if (me->query("weiwang") >= 10000)` → `message_vision` 尊敬文案 + 放行
  - `if (me->query("special_skill/trick"))` → `message_vision` 鬼计文案 + 放行
  - 否则 `notify_fail("校尉上前挡住你，朗声说道：这位请回吧。老爷不见客。")` → 阻断
- **ex 实现位置**（本次改造）：
  - `data/world/lingzhou.ucl:485-492`：将原 `direction = ~`（阻断全部方向）改为条件门禁：
    - `condition = "dir == 'south' && objectp(present('xiao wei', environment(me))) && living(present('xiao wei', environment(me))) && me->query('weiwang') < 10000 && !(me->query('special_skill/trick'))"`
    - `direction = "south"`，`message = "校尉上前挡住你，朗声说道：这位请回吧。老爷不见客。"` ✅
- **判定**：阻断条件与 LPC 逐条对齐（仅当 `dir == "south"` 且卫士在场且在世 且 `weiwang < 10000` 且无 `trick` 特技时拦截；北向及不满足条件的南向均放行）✅
  - **差异**：LPC 的 `message_vision` 尊敬/鬼计文案（放行时的广播）在 ex 的 `exit_vetoes` 机制中不表达（门禁只负责阻断/放行，不负责放行时的广播文案）。此为呈现层降级，不影响判定逻辑。

---

## 块 6：d/lingzhou/npc/daodianhuoji.c（`inherit F_DEALER` — 商品货架）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/npc/daodianhuoji.c`
- **原注释内容**：`inherit F_DEALER;`（无具体 `do_*` 逻辑，货架由 `goods` 数组定义）
- **ex 实现位置**（已有，零新增）：
  - `data/world/lingzhou.ucl:1312-1341`：`characters "daodianhuoji"` `goods` 数组（tudao/dagger/wandao/gangdao），`carry`（cloth），`init.add_actions = ["list", "buy"]` ✅
- **判定**：`list`/`buy` 为全局命令，由 UCL `goods` 驱动，与 LPC `F_DEALER` 货架等价 ✅

---

## 块 7：d/lingzhou/npc/nuerhai.c（`init()` / `do_join` / `ask_me`）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/npc/nuerhai.c`
- **原注释内容**：
  - `init()`：`add_action("do_join", "join")`；`interactive(ob) && !is_fighting()` → `call_out("greeting", 1, ...)`
  - `do_join(arg)`：`arg != "yipintang"` → 「你要加入什么组织？」；`yipin/joined` → 「你已经是堂中人了。」；`combat_exp < 1000` → 「你算什么材料？」；否则 `gongxi` + `message_vision("努儿海冲着$N笑道：那好，咱们现在就是一殿之臣，一家人了！")` + `set("yipin/joined", 1)`
  - `ask_me()`：返回「诚招天下豪杰。你想加入我一品堂(join yipintang)吗？」
- **ex 实现位置**（本次新补齐 `do_join`）：
  - `data/world/lingzhou.ucl:1540-1543`：`nuerhai` `init.greet_delay = 1`，`init.add_actions = ["join"]` ✅（既有）
  - `data/world/lingzhou.ucl:1274-1277`：`yipinjieyin` 房间 `actions = { join = "do_join" }` ✅（本次新增）
  - `lib/kantele/world/room_actions/lingzhou/nuerhai_join.ex`：新建 `Kantele.World.RoomActions.Lingzhou.Nuerhai.Join.run/2`，按 arg/joined/combat_exp 三级门序，fail 私发文案，成功广播 `message_vision` 等价 + 置 `meta.env["yipin/joined"] = 1` 并 `Records.save/1` ✅
  - `lib/kantele/world/room_action_handlers.ex:719-722`：`"lingzhou:yipinjieyin"` 注册 `"do_join"` → `{Nuerhai.Join, :run}` ✅
  - `data/world/lingzhou.ucl:1604-1607`：`nuerhai.greetings` 静态随机池（2 条问候语）✅（既有，由 NPC 问候系统播放）
- **判定**：`do_join` 全部门序与文案落地 ✅；`ask_me()` 为纯字符串返回，无 ex 对应命令层（无 `ask` 交互命令），记为已知差异，不影响核心流程；`greeting` 由 UCL `greetings` 池实现，与 LPC `call_out("greeting")` 等价 ✅

---

## 块 8：d/lingzhou/npc/xiaoer.c（`init()` / `greeting()` / `accept_object()`）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/npc/xiaoer.c`
- **原注释内容**：
  - `init()`：`interactive(ob) && !is_fighting()` → `call_out("greeting", 1, ...)`
  - `greeting()`：`switch (random(2))` 两条问候语
  - `accept_object(ob, who)`：`ob->query("money_id") && ob->value() >= 1000` → `tell_object` 感谢文案 + `set_temp("rent_paid", 1)` + `return 1`；否则 `return 0`
- **ex 实现位置**（已有，零新增）：
  - `data/world/lingzhou.ucl:1587-1613`：`xiaoer` `init.greet_delay = 1`；`greetings` 池（2 条问候语）✅
  - `data/world/lingzhou.ucl:1609-1612`：`accept` 数组（`kind = "money" min = 1000 accept = true` + `kind = "any" accept = false`）✅
  - `lib/kantele/npc/xiaoer.ex`：`accept_object` 处理 `rent_paid = 1` 标记 ✅（既有）
- **判定**：问候 + 收钱付房租标记全部落地 ✅

---

## 块 9：d/lingzhou/npc/xiaoer2.c（`init()` / `greeting()` / `vendor_goods`）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/npc/xiaoer2.c`
- **原注释内容**：
  - `init()`：`add_action("buy", ...)` / `add_action("list", ...)` + `call_out("greeting", 1, ...)`
  - `greeting()`：`switch (random(2))` 两条问候语
  - `vendor_goods()`： kaoyangtui / paomo / nang / hu / yangrou
- **ex 实现位置**（已有，零新增）：
  - `data/world/lingzhou.ucl:1618-1655`：`xiaoer2` `init.greet_delay = 1`，`init.add_actions = ["buy", "list"]`；`greetings` 池（2 条问候语）✅
  - `data/world/lingzhou.ucl:1632-1638`：`xiaoer2.goods` 数组（kaoyangtui/paomo/nang/hu/yangrou）✅
- **判定**：`buy`/`list` 为全局命令，由 UCL `goods` 驱动；问候语由 UCL `greetings` 池实现 ✅

---

## 块 10：d/lingzhou/npc/zhangfang.c（`ask_for_gongzi` — 未实现函数）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/npc/zhangfang.c`
- **原注释内容**：`UNHANDLED FUNCTION: ask_for_gongzi` —— LPC 源仅 `int ask_for_gongzi();` 前向声明，函数体缺失
- **ex 实现位置**：无（LPC 原版本身即未实现函数体）
- **判定**：已知缺口，与 LPC 原版保持一致（均无实现）。`zhangfang` NPC 本体已在 `data/world/lingzhou.ucl:1861-1886` 定义（姓名/别名/描述/属性/携带 cloth）✅
  - **建议**：若后续 LPC 源补齐 `ask_for_gongzi` 函数体，可在 ex 中对应新增 `room_action` handler 或 `npc_action` handler。

---

## 块 11：d/lingzhou/npc/obj/kaoyangtui.c（`create()` — 烤羊腿物品）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/npc/obj/kaoyangtui.c`
- **原注释内容**：`create()`：`clonep()` → `set_default_object`；否则 `set long/unit/value/food_remaining/food_supply`
- **ex 实现位置**（已有，零新增）：
  - `data/world/lingzhou.ucl:1891-1907`：`items "kaoyangtui"`，`name = "烤羊腿"`，`aliases = ["kao yangtui", "yangtui", "leg"]`，`description = "一条香喷喷的烤羊腿。"`，`verbs = ["get", "drop", "eat"]`，`meta = %{value: 100, weight: 500, unit: "碗", food: 30}` ✅
- **判定**：UCL `meta.food = 30` 等价 LPC `food_remaining`/`food_supply`，`verbs` 含 `"eat"` 可被食用命令处理 ✅

---

## 块 12：d/lingzhou/npc/obj/paomo.c（`create()` — 羊肉泡馍物品）

- **LPC 源文件**：`C:/files/git/mud/d/lingzhou/npc/obj/paomo.c`
- **原注释内容**：`create()`：`clonep()` → `set_default_object`；否则 `set long/unit/value/food_remaining/food_supply`
- **ex 实现位置**（已有，零新增）：
  - `data/world/lingzhou.ucl:1912-1928`：`items "paomo"`，`name = "羊肉泡馍"`，`aliases = ["yangrou paomo", "yangrou", "paomo"]`，`description = "一碗香喷喷的羊肉泡馍。"`，`verbs = ["get", "drop", "eat"]`，`meta = %{value: 150, weight: 300, unit: "碗", food: 40}` ✅
- **判定**：UCL `meta.food = 40` 等价 LPC `food_remaining`/`food_supply`，`verbs` 含 `"eat"` 可被食用命令处理 ✅

---

## 本次新增/修改文件一览

| 文件 | 变更 |
|---|---|
| `lib/kantele/world/room_leave_handlers.ex` | 新增 `@specs["lingzhou:chema2"]`：`down` 方向 `delete_temp ["rent_paid"]` |
| `lib/kantele/world/room_actions/lingzhou/nuerhai_join.ex` | 新建：`do_join("join yipintang")` 全部门序 + 成功广播 + `meta.env["yipin/joined"] = 1` 落盘 |
| `lib/kantele/world/room_action_handlers.ex` | 注册 `"lingzhou:yipinjieyin"` `"do_join"` → `{Nuerhai.Join, :run}` |
| `data/world/lingzhou.ucl` | `jiangjungate` `valid_leave` 由 `direction = ~` 改为条件门禁（仅南向拦截）；`yipinjieyin` 增 `actions = { join = "do_join" }` |
| `test/kantele/world/room_action_handlers_test.exs` | `registered_rooms()` 预期列表增 `"lingzhou:yipinjieyin"` |
| `data/world/lingzhou.comments.txt` | 12 块全部清空（已迁移至此） |

---

## 待全量回归

按 `AGENTS.md §0.4`，本次 lingzhou 批次已登记 `docs/待全量回归清单.zh-CN.md`，等待用户明确授权后分批执行 `mix test`。
