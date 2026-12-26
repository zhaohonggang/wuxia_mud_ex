# register 区 .comments.txt 迁移记录

来源文件：`data/world/register.comments.txt`
Zone：`register`（共 13 个 LPC 源文件块）

迁移说明：本批把注册区（世外桃源、第十八层地狱、阎罗殿及 6 名 NPC）的 `valid_leave()` 副作用、
`washto`/`born` 房间动作、`register`/`decide` 邮箱注册、四名天性 NPC 的 `check_leave`/`init`、
地藏王与水笙的 `greeting`/`init`，以及 `prison.c` 的 `catch_back`/`catch_ob`/`free_ob` 全部落地为可执行
Elixir/UCL，并逐条记录判定与差异。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/register/entry.c（`valid_leave()` — 世外桃源离开补刷 + 狄云告别）

- **LPC 源文件**：`C:/files/git/mud/d/register/entry.c`
- **原注释内容**：
  - `if (! objectp(ob = present("shui sheng", this_object())))` → `new(__DIR__"npc/shuisheng")->move(this_object())`
  - `if (! objectp(ob = present("di yun", this_object())))` → `new(__DIR__"npc/diyun")->move(this_object())`
  - `message_vision(CYN "狄云对$N" CYN "一抱拳，道：人生路全靠自己走，朋友走好！\n" NOR, me);`
  - 已注释的 `registered` 邮件注册门（LPC 原文注明「已取消邮件注册」，不移植）
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_leave_handlers.ex:29-34`：`@specs["register:entry"]` 配置 `npcs: ["shuisheng", "diyun"]` 与 `leave`/`leave_self` 文案 ✅
  - 同文件 `apply_leave/4` + `ensure_npc_present/2`：按 `{room_id, exit_name}` 补刷缺失 NPC（若房间快照中无对应姓名/别名，从 NPC 原型启动实例），`broadcast_and_self/4` 用 `Room.tell_room` 排除行动者 + `render` 私有「你」文案 ✅
  - `lib/kantele/character/events/move_event.ex:56`：`MoveEvent.commit/2` 在 `broadcast_room_leave_message/3` 之后、`move(:to, ...)` 之前调用 `RoomLeaveHandlers.run(&1, old_room, event.exit_name)` ✅
  - `data/world/register.ucl:29-34`：`room_characters "entry"` 常驻 `shuisheng` + `diyun` ✅
- **判定**：与 LPC 逐条对齐（补刷两 NPC + 广播告别）；LPC 已注释的「必须注册才能离开」不启用 ✅

---

## 块 2：d/register/prison.c（`free_ob` / `catch_back` / `catch_ob` / 五个 `do_*`）

- **LPC 源文件**：`C:/files/git/mud/d/register/prison.c`
- **原注释内容**：
  - `UNHANDLED FUNCTION: catch_back` / `catch_ob` / `do_drink` / `do_drop` / `do_eat` / `do_give` / `do_suicide` / `free_ob`
  - `free_ob` 分支：`else` → `startroom = "/d/city/wumiao"`；`if (me->is_ghost())` → `startroom = "/d/death/gate"`；三段 `message_vision`/`tell_object` 文案
  - `catch_back`：两段文案（「好家伙！我让你跑...」）
  - `catch_ob`：两段文案（「站住！你犯案了，快跟我们走吧！」）
  - `init()` 五个 `add_action`：`do_eat`/`do_drink`「老实点！」、`do_suicide`「在这冥府你也想自杀，省省吧！」、`do_give`「这里不能给东西！」、`do_drop`「这里不能乱仍东西！」
- **ex 实现位置**：
  - 五个 `do_*`：`lib/kantele/world/room_actions/message_only.ex:41-45` + `lib/kantele/world/room_action_handlers.ex:118-124` + `data/world/register.ucl:48-54` ✅（既有）
  - `catch_back`/`catch_ob`/`free_ob` 本次新补齐：
    - `lib/kantele/world/register_prison.ex`：`catch_back/1`、`catch_ob/1`、`free_ob/1`、`arrival_text/1`、`free_startroom/1` 逐字落 LPC 文案与鬼魂/活人落点 ✅
    - `lib/kantele/character/events/catcher_capture_event.ex:42-54`：`CatcherCaptureEvent.run/2` 在 `Prison.capture/4` 前判 `Prison.in_prison?(name)` 区分越狱抓回（`catch_back`）与初次收押（`catch_ob`），向原房间播两段文案 ✅
    - `lib/kantele/character/npc_init_event.ex`：新增 `effects/2` 处理 `{:free_prison, name}`（三段文案 + `startroom` 落盘 + 瞬移 + 落地视讯），鬼魂读 `meta.damage.ghost` / `meta.env[:ghost]` ✅
    - `lib/kantele/character/events.ex:467-468`：`event("npc/init/effects", :effects)` 路由 ✅
    - `lib/kantele/character/commands/free_command.ex`：由占位改为完整实现 LPC `cmds/arch/free.c` + `user.c::leave_prison`：arch 权限、在线查找、禁闭校验、`Prison.release/1` 并向目标进程发 `{:free_prison, name}` ✅
- **判定**：三函数与五动作全部落地 ✅（差异：`free <玩家> <减刑分钟>` 的 `time` 参数按 LPC 解析接受，但 ex 刑期无「部分扣减」语义，释放时按整段清除；`user.c::get_into_prison`/`leave_prison` 的 rumor 频道播报属上游命令层，已有 `CatcherCaptureEvent` 不重复发）

---

## 块 3：d/register/roome.c（`valid_leave()` — 陆天抒）

- **LPC 源文件**：`C:/files/git/mud/d/register/roome.c`
- **原注释内容**：`if (! objectp(ob = present("lu tianshu", this_object())))` → `new(__DIR__"npc/lu")->move(this_object())`；`ob->check_leave(me, dir); return ::valid_leave(me, dir);`
- **ex 实现位置**：
  - `lib/kantele/world/room_leave_handlers.ex:35-45`：`@specs["register:roome"]` 补刷 `lu`，`out` 分支走 `apply_character/2` 设 `meta.character = "光明磊落"`、`meta.env["startroom"] = "city:guangchang"`、`combat/dietimes > random(3)` 授 `wrath`（愤怒之心）、广播「陆天抒对你笑道：去吧！去吧！」+ 私有特技文案；`west` 播「可惜啊可惜，光明大道岂能不走？」✅
  - `data/world/register.ucl:80-84`：`room_characters "roome"` 常驻 `lu` ✅
- **判定**：与 LPC 逐条对齐 ✅

---

## 块 4：d/register/roomn.c（`valid_leave()` — 李自成）

- **LPC 源文件**：`C:/files/git/mud/d/register/roomn.c`
- **原注释内容**：`if (!objectp(ob = present("li zicheng", this_object())))` → 补刷 `npc/li`；`ob->check_leave(me, dir)`
- **ex 实现位置**：
  - `lib/kantele/world/room_leave_handlers.ex:46-56`：`@specs["register:roomn"]` 补刷 `li`，`out` 设 `meta.character = "心狠手辣"`、`startroom = "city:guangchang"`、授 `wrath`、广播「哈哈哈！杀光那帮伪君子！」；`south` 播「胆小鬼！」✅
  - `data/world/register.ucl:104-108`：`room_characters "roomn"` 常驻 `li` ✅
- **判定**：与 LPC 逐条对齐 ✅

---

## 块 5：d/register/rooms.c（`valid_leave()` — 韦小宝）

- **LPC 源文件**：`C:/files/git/mud/d/register/rooms.c`
- **原注释内容**：`if (!objectp(ob = present("wei xiaobao", this_object())))` → 补刷 `npc/wei`；`ob->check_leave(me, dir)`
- **ex 实现位置**：
  - `lib/kantele/world/room_leave_handlers.ex:57-67`：`@specs["register:rooms"]` 补刷 `wei`，`out` 设 `meta.character = "狡黠多变"`、`startroom = "city:guangchang"`、授 `trick`（鬼话连篇）、广播「走！多捣点乱，那多有意思？」；`north` 播「不好玩儿。」✅
  - `data/world/register.ucl:128-132`：`room_characters "rooms"` 常驻 `wei` ✅
- **判定**：与 LPC 逐条对齐 ✅

---

## 块 6：d/register/roomw.c（`valid_leave()` — 花铁干）

- **LPC 源文件**：`C:/files/git/mud/d/register/roomw.c`
- **原注释内容**：`if (!objectp(ob = present("hua tiegan", this_object())))` → 补刷 `npc/hua`；`ob->check_leave(me, dir)`
- **ex 实现位置**：
  - `lib/kantele/world/room_leave_handlers.ex:68-78`：`@specs["register:roomw"]` 补刷 `hua`，`out` 设 `meta.character = "阴险奸诈"`、`startroom = "city:guangchang"`、授 `trick`、广播「上路吧。」；`east` 播「哼，没眼光！」✅
  - `data/world/register.ucl:152-156`：`room_characters "roomw"` 常驻 `hua` ✅
- **判定**：与 LPC 逐条对齐 ✅

---

## 块 7：d/register/yanluodian.c（`do_born` / `do_wash` / `is_chat_room` / `create` 复杂映射）

- **LPC 源文件**：`C:/files/git/mud/d/register/yanluodian.c`
- **原注释内容**：
  - `do_wash`：12 条参数门（`%d %d %d %d` 格式、各项 10..30、总和 80）、`str/int/con/dex` 写入、`kar/per = 5 + random(26)`、三句文案、`set_temp("washed", 1)`
  - `do_born`：`!washed && !reborn` 门、`arg[0] < 160` 中文门、`sscanf("%s %s")`、出生地查表、`dest["notice"]`、世家 `surname`/新名 2–4 汉字 + `NAME_D->invalid_new_name`、剥落非护具非天书背包物、`!reborn` → `UPDATE_D->born_player(me)`、`move(obj)`、`mud_age=0`/`age=14`/`registered=1`/`save()`、两段 `message_vision`
  - `is_chat_room() { return 1; }`
  - `create()`：`born` 6 项映射（扬州人氏→`/d/city/kedian`；欧阳/关外胡/中原苗/段氏皇族/慕容五世家各自 `born`/`surname`/`startroom`）；按「字符串优先、映射其次」两轮拼 `item_desc/paizi` 编号清单
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_actions/register/yanluodian/wash.ex`：`do_wash/3` 逐条门序、随机 `kar/per`、`Stats` 写入、`meta.temp["washed"] = 1`、`Records.save/1` ✅
  - `lib/kantele/world/room_actions/register/yanluodian/born.ex`：`do_born/2` 门序与出生地映射（复用 `SetupController.birthplace/1`）、世家改姓与 `NameD.invalid_new_name/1` + `Characters.rename_by_name/2`、`strip_inventory/1`、`BornPlayer.grant/1`、`setup_done`/`age_last_set`、两段 `Helpers.broadcast_vision/3` + `Helpers.move_to/2` ✅
  - `lib/kantele/world/room_action_handlers.ex:125-129`：`"register:yanluodian"` 注册 `"do_wash"` / `"do_born"` ✅
  - `data/world/register.ucl:161-174`：`yanluodian` 增 `flags = ["chat_room"]`（等价 `is_chat_room()`），`item_desc.paizi` 增 6 项编号出生地清单（` 1. 扬州人氏` … ` 6. 慕容世家`）✅
- **判定**：全部条件分支与出生地映射逐条落地 ✅（已确认差异：`HELP_CMD->main(me, "topics")` 房间启动帮助弹窗在 ex 无对应呈现层机制；`find_object`/`load_object` 在 ex 由 UCL 房间 id 直接定位；LPC 剥落背包时 `query("value")` 为真会把物品 `move(environment(me))` 留在阎罗殿，ex 统一从背包移除且保留护具与 `clone_lib:newbie_book` 天书，不额外生成房间地面物品实例）

---

## 块 8：d/register/npc/dizangwang.c（`attempt_apprentice` / `greeting` / `init`）

- **LPC 源文件**：`C:/files/git/mud/d/register/npc/dizangwang.c`
- **原注释内容**：
  - `attempt_apprentice`：`if (!ob->query("born"))` → 「你快投胎去，在这里瞎搅和什么？」；否则「滚！给我一边儿去！」
  - `greeting`：`startroom` 门；`undefinedp(me->query("born"))` → 提示 `washto` + 若无 `heros book` 则 `tell_object` 两句并塞 `/clone/misc/newbie_book`；否则巫师 `heihei`、凡人 `kick` + 「凡人跑到这里来干什么？」+ `me->move(VOID_OB)` + 跌落文案
  - `init`：`if (!objectp(me) || !userp(me)) return; greeting(me);`
- **ex 实现位置**：
  - `attempt_apprentice`：`data/world/register.ucl:225-235` `apprentice.deny_msg_by_born` 双分支 ✅（历史 #1044 已落地，保留）
  - `greeting`/`init` 本次新补齐：
    - `lib/kantele/world/npc_init/register.ex`：`dizangwang/2` 按 `startroom`（缺省 `Kantele.World.born_room_id()`）与 `born` 双分支广播 + 发 `npc/init/effects` 事件（`{:give_item, "clone_lib:newbie_book"}` / 踢出与两段跌落文案）✅
    - `lib/kantele/world/npc_init.ex:73-75`：`register_init?/1` 派发注册区 NPC ✅
    - `lib/kantele/character/npc_init_event.ex`：`effects/2` 执行私有文案、发物、环境改写与瞬移 ✅
    - `data/world/register.ucl:211-242`：删除 `dizangwang.greetings` 静态随机池，避免与 `init()` 双份广播 ✅
- **判定**：`attempt_apprentice` 逐条对齐；`greeting` 双分支与发书对齐 ✅（已确认差异：ex 无 `VOID_OB` 虚空房间，已投胎凡人被踢出统一送 `city:guangchang`，保证不得滞留阎罗殿；`grin`/`ke`/`heihei` 表情按项目惯例略去或以 emote 近似）

---

## 块 9：d/register/npc/hua.c（`check_leave` / `init`）

- **LPC 源文件**：`C:/files/git/mud/d/register/npc/hua.c`
- **原注释内容**：
  - `check_leave`：`dir == "east"` → `sneer` + 「哼，没眼光！」；`dir == "out"` → 「$N对$n奸笑道：上路吧。」、`character = "阴险奸诈"`、`startroom = "/d/city/guangchang"`、`combat/dietimes > random(3)` → `special_skill/trick` + 特技文案
  - `init`：`if (!objectp(me) || !userp(me)) return;` 后 `grin` + 两句 say + 阴险奸诈天性说明
- **ex 实现位置**：`lib/kantele/world/room_leave_handlers.ex:68-78`（`check_leave` ✅）、`lib/kantele/world/npc_init/register.ex:38-52` + `lib/kantele/world/npc_init.ex`（`init` 入场表情/两句 say + `tell` 天性说明 ✅）
- **判定**：与 LPC 逐条对齐（`grin`/`sneer` 以 emote 文本近似）✅

---

## 块 10：d/register/npc/li.c（`check_leave` / `init`）

- **LPC 源文件**：`C:/files/git/mud/d/register/npc/li.c`
- **原注释内容**：
  - `check_leave`：`dir == "south"` → `sneer` + 「胆小鬼！」；`dir == "out"` → 「哈哈哈！杀光那帮伪君子！」、`character = "心狠手辣"`、`startroom`、`wrath` 特技
  - `init`：`if (! objectp(me) || ! userp(me)) return;` 后 `nod` + 两句 say + 心狠手辣天性说明
- **ex 实现位置**：`lib/kantele/world/room_leave_handlers.ex:46-56`、`lib/kantele/world/npc_init/register.ex:25-37`
- **判定**：与 LPC 逐条对齐（`nod`/`sneer` 以 emote 文本近似）✅

---

## 块 11：d/register/npc/lu.c（`check_leave` / `init`）

- **LPC 源文件**：`C:/files/git/mud/d/register/npc/lu.c`
- **原注释内容**：
  - `check_leave`：`dir == "west"` → `sigh` + 「可惜啊可惜，光明大道岂能不走？」；`dir == "out"` → 「去吧！去吧！」、`character = "光明磊落"`、`startroom`、`wrath` 特技
  - `init`：`if (! objectp(me) || ! userp(me)) return;` 后 `hi` + 两句 say + 光明磊落天性说明
- **ex 实现位置**：`lib/kantele/world/room_leave_handlers.ex:35-45`、`lib/kantele/world/npc_init/register.ex:12-24`
- **判定**：与 LPC 逐条对齐（`hi`/`sigh` 以 emote 文本近似）✅

---

## 块 12：d/register/npc/shuisheng.c（`do_decide` / `do_register` / `greeting` / `init`）

- **LPC 源文件**：`C:/files/git/mud/d/register/npc/shuisheng.c`
- **原注释内容**：
  - `do_register`：`registered` 门、空参门、`strlen(arg) > 64 || sscanf("%s@%s") != 2` 门、`set_temp("email", arg)`、`nod` + `tell_object` 不可更改信箱确认文案
  - `do_decide`：`registered` 门、无 `temp["email"]` 门、两句 say、`set("email")`/`set("registered", 1)`/`save()`
  - `greeting`（`init` 中 `call_out("greeting", 0, me)`）：未选 `character` → 两句 whisper；非巫师 → 「咦，你怎么跑到这里来了？」+ 踢出（无 `born` 送阎罗殿，有 `born` 送 `VOID_OB`）；巫师 → `look`
  - `init`：`if (! objectp(me) || ! userp(me)) return;` + `add_action("do_register", "register")`、`add_action("do_decide", "decide")`
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/npc_actions/register_email.ex`：`do_register/3`、`do_decide/2` 全部门序、确认文案与 save ✅
  - `lib/kantele/world/npc_action_handlers.ex:337-340`：`"register:entry"` 注册 `"register"` / `"decide"` → `{RegisterEmail, :run}`；`data/world/register.ucl:331-334` `shuisheng.init.add_actions` 已回填 ✅
  - `lib/kantele/world/npc_init/register.ex`：`shuisheng/1` 三分支广播/私聊/踢出 ✅
  - `lib/kantele/world/npc_actions/decide.ex`：`@todo` 更新为已移出 ✅
  - `data/world/register.ucl`：删除 `shuisheng.greetings` 静态随机池，避免与 `init()` 双份广播 ✅
- **判定**：全部函数与门序落地 ✅（差异：`shake`/`nod`/`look` 表情以 emote 近似；已投胎非巫师的 `VOID_OB` 送 `city:guangchang`；`registered` 写 `meta.env[:registered]`，`email` 写 `meta.temp["email"]`/`meta.env[:email]`，与 `SetupController` 同源；`NpcActionDispatcher` 在全局命令之前分发，故世外桃源内 `register <email>` 优先走水笙，其余房间仍走全局 arch-wizard `register` 命令）

---

## 块 13：d/register/npc/wei.c（`check_leave` / `init`）

- **LPC 源文件**：`C:/files/git/mud/d/register/npc/wei.c`
- **原注释内容**：
  - `check_leave`：`dir == "north"` → `shake` + 「不好玩儿。」；`dir == "out"` → 「走！多捣点乱，那多有意思？」、`character = "狡黠多变"`、`startroom`、`trick` 特技
  - `init`：`if (!objectp(me) || !userp(me)) return;` 后 `xixi` + 两句 say + 狡黠多变天性说明
- **ex 实现位置**：`lib/kantele/world/room_leave_handlers.ex:57-67`、`lib/kantele/world/npc_init/register.ex:38-52`
- **判定**：与 LPC 逐条对齐（`xixi`/`shake` 以 emote 文本近似）✅

---

## 本次新增/修改文件一览

| 文件 | 变更 |
|---|---|
| `lib/kantele/world/room_leave_handlers.ex` | 新建：`register` 五间房的 `valid_leave` 副作用（补刷 NPC、天性、特技、告别/挽留文案） |
| `lib/kantele/character/events/move_event.ex` | 接入 `RoomLeaveHandlers.run/3` |
| `lib/kantele/world/room_actions/register/yanluodian/wash.ex` | 新建：`washto` 全部门序 |
| `lib/kantele/world/room_actions/register/yanluodian/born.ex` | 新建：`born` 全链 + 世家改姓 + 剥落背包 |
| `lib/kantele/world/room_action_handlers.ex` | 注册 `register:yanluodian` `do_wash`/`do_born` |
| `lib/kantele/world/npc_actions/register_email.ex` | 新建：`register`/`decide` 邮箱二连 |
| `lib/kantele/world/npc_action_handlers.ex` | 注册 `register:entry` `register`/`decide` |
| `lib/kantele/world/npc_actions/decide.ex` | 更新 `@todo`（水笙已移出） |
| `lib/kantele/world/npc_init/register.ex` | 新建：6 名 register NPC 的 `init()` |
| `lib/kantele/world/npc_init.ex` | 接入 `register_init?/1` 派发 |
| `lib/kantele/character/npc_init_event.ex` | 新增 `effects/2` 与 `{:free_prison, name}` |
| `lib/kantele/character/events.ex` | 路由 `npc/init/effects` |
| `lib/kantele/world/register_prison.ex` | 新建：`catch_back`/`catch_ob`/`free_ob` 文案与落点 |
| `lib/kantele/character/events/catcher_capture_event.ex` | 接入抓回/收押两段文案 |
| `lib/kantele/character/commands/free_command.ex` | 由占位改为完整释放流程 |
| `data/world/register.ucl` | `yanluodian` `chat_room` 标记 + `paizi` 编号清单；删两处静态 `greetings` |
| `test/kantele/world/register_comments_test.exs` | 新建：#17 定向测试 |
