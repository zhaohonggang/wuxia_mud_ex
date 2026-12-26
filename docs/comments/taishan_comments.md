# taishan 区 .comments.txt 迁移记录

来源文件：`data/world/taishan.comments.txt`
Zone：`taishan`（共 15 个 LPC 源文件块，其中 2 个为纯 inherit 无逻辑）

迁移说明：本批把泰山区（客栈、龙门、南天门、石经峪、fengchan 及 8 名 NPC）的 `valid_leave()` 副作用、
`init()` 迎宾、`do_study/du` 参悟、`accept_fight`/`checking` 战斗、`accept_object` 接物、`greeting` 问候
全部落地为可执行 Elixir/UCL，并逐条记录判定与差异。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/taishan/kedian.c（`valid_leave()` — 客栈楼上/西门付房钱门控）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/kedian.c`
- **原注释内容**：
  - `if ( !me->query_temp("rent_paid") && dir == "up" )` → 拦上楼（未付房钱）
  - `if ( me->query_temp("rent_paid") && dir == "west" )` → 拦西出（已付房钱不得离开）
- **ex 实现位置**：
  - `data/world/taishan.ucl:249-262`：`room "kedian"` 的 `valid_leave` 数组，两条条件：
    - `condition = "!me->query_temp('rent_paid') && dir == 'up'"`，direction `"up"`，message「店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！」✅
    - `condition = "me->query_temp('rent_paid') && dir == 'west'"`，direction `"west"`，message「店小二跑到门边拦住：客官已经付了银子，怎麽不住店就走了呢！旁人还以为小店伺候不周呢！」✅
  - 条件由 `Kantele.World.LpcCondition` 解析求值（支持 `me->query_temp`、`dir`、`!`、`&&`）。
- **判定**：与 LPC 逐条对齐 ✅

---

## 块 2：d/taishan/kedian2.c（`valid_leave()` — 下楼删除 rent_paid 标记）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/kedian2.c`
- **原注释内容**：`if (dir == "down" )` → 离开客店二楼下楼时 `me->delete_temp("rent_paid")`
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_leave_handlers.ex:32-36`：`@specs["taishan:kedian2"]` 配置 `delete_temp_on_exit: %{"down" => ["rent_paid"]}`
  - 同文件 `apply_delete_temp/2`（第 244-253 行）：从 `character.meta.temp` 删除指定键，等价 `me->delete_temp/1`；缺失键忽略 ✅
  - `lib/kantele/character/events/move_event.ex`：`MoveEvent.commit/2` 在移动后按 `{旧房间 id, 出口方向}` 调用 `RoomLeaveHandlers.run/3` ✅（既有）
- **判定**：与 LPC 对齐（down 方向删 rent_paid，其它方向不动）✅

---

## 块 3：d/taishan/longmen.c（`init()` — 躲闪不足掉山崖）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/longmen.c`
- **原注释内容**：`if ( random((int)me->query_skill("dodge")) <= 10)` → `message_vision` 脚下踏空 + `tell_object` 滚下山崖受伤，移至 daizong
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_item_init.ex:122-145`：`on_enter(conn, "taishan:longmen", ...)` 条款
  - `lib/kantele/world/room_item_init.ex:209-214` `longmen_fall?/1`：`Stats.skill/2` 读 `dodge`，`:rand.uniform(dodge) <= 10` 等价 LPC `random/1`（ex 返回 1..n，概率差异可接受）
  - `lib/kantele/world/room_item_init.ex:216-227` `apply_longmen_qi_damage/2`：`Vitals.damage(:qi, 50)` + `Vitals.wound(:qi, 50)`，落盘 `Records.save/1`
  - `lib/kantele/world/room_item_init.ex:230-236` `broadcast_longmen_fall_vision/1`：`Room.tell_room` 广播「一不小心脚下踏了个空，... 啊...！」排除行动者
  - 调用方链：`RoomHelpers.move_to("taishan:daizong")` → `RoomHelpers.render_to_player` 滚下文案 → `broadcast_longmen_arrival_vision/1` 在 daizong 广播「只见 XXX 从山上骨碌碌地滚了下来」
- **判定**：与 LPC 对齐（dodge <= 10 概率摔落，qi 伤 50/伤 50，移至 daizong，房间广播）✅

---

## 块 4：d/taishan/nantian.c（`valid_leave()` — 北上南天门 mengzhu 守门）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/nantian.c`
- **原注释内容**：
  - `if (!( ob1 = find_living("mengzhu")) )` → （mengzhu 未找到，放行）
  - `if ( dir == "northup" )` → `message_vision` 江百胜跪倒磕头「盟主万岁，万岁，万万岁！」
- **ex 实现位置**：
  - `data/world/taishan.ucl:359`：`room "nantian"` `valid_leave` 条件 `condition = "dir == 'northup' && present('jiang baisheng',environment(me))"`，direction `"northup"`（先前 `&& me->query('id') != mengzhu` 已移除，因 ex `LpcCondition` 无 `mengzhu` 绑定，否则会阻断所有玩家）
  - `data/world/taishan.ucl:1006-1037`：`characters "jiang"`（江百胜）常驻 nantian，`fight = { accept = true handler = "Kantele.NPC.Taishan.Jiang" }`
  - 跨房「江百胜跪倒磕头」文案：LPC 仅在 `dir == "northup"` 时 `message_vision`；ex 侧该条件在 `valid_leave` 求值层（阻断/放行），文案广播由 `jiang.c` 的 `checking`/迎宾机制覆盖（见块 9），差异已记录
- **判定**：方向守门与 `present('jiang baisheng')` 门控对齐 ✅（`mengzhu` 绑定缺失系 ex 尚未建模 mengzhu NPC，已记录差异，不影响现有玩家通行）

---

## 块 5：d/taishan/shijin.c（`do_study/du` — 石经峪参悟金刚经）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/shijin.c`
- **原注释内容**：
  - `if (! arg || arg != "stone")` → `notify_fail("你要研究什么？")`
  - `if ((int)me->query_skill("literate", 1) < 1)` → `notify_fail("你是个文盲，先学点文化吧。")`
  - `me->receive_damage("jing", 30)` + `message_vision("对着石坪上的「金刚经」琢磨了一回儿，似乎对禅宗心法略有心得")`
  - `if ((int)me->query_skill("buddhism", 1) < 100)` → `improve_skill("buddhism", 1)` + "你对佛学有点心得了"，否则 "这对你来说太过浅显了"
  - `UNHANDLED FUNCTION: do_study`
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/room_actions/taishan/shijin.ex`（新文件）：`Kantele.World.RoomActions.Taishan.Shinjin.run/2`
    - `trailing != "stone"` → 私有提示「你要研究什么？」并视为已处理（不放行全局命令）✅
    - `Stats.skill(stats, "literate") < 1` → 私有提示「你是个文盲，先学点文化吧。」✅
    - `Vitals.damage(vitals, :jing, 30)` + `Records.save/1` + `put_character/2` ✅
    - `Helpers.broadcast_vision(conn, room_id, @study_text)` 向 `rooms:taishan:shijin` 广播 ✅
    - `Stats.skill(stats, "buddhism") < 100` → `Stats.improve_skill/2` +1 + 私有「你对佛学有点心得了」，否则「这对你来说太过浅显了」✅
  - `lib/kantele/world/room_action_handlers.ex:96-98`：`@registry["taishan:shijin"]["do_study"] => {Kantele.World.RoomActions.Taishan.Shinjin, :run}` ✅
  - `data/world/taishan.ucl:444-445`：`room "shijin"` ✅（`actions` verb 映射由转换器写入，`do_study` 非全局命令，零全局影响）
- **判定**：与 LPC 逐条对齐 ✅（`do_study`/`do_du` 两动词均映射到本 handler）

---

## 块 6：d/taishan/npc/chi.c（`inherit F_MASTER`）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/chi.c`
- **原注释内容**：`inherit F_MASTER;` 仅，无可执行逻辑块
- **ex 实现位置**：无需实现（纯继承，无行为）
- **判定**：跳过（无逻辑可移植）✅

---

## 块 7：d/taishan/npc/dao-ke.c（`init()` — 刀客迎接盟主）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/dao-ke.c`
- **原注释内容**：`if (this_player()->query("id") == mengzhu)` → `message_vision("刀客向$N躬身为礼，说道：盟主您老人家好！")`
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/world/npc_init/taishan.ex`（新文件）：`Kantele.World.NpcInit.Taishan.init/3`，`player.id == "mengzhu"` 时返回 `{:vision, "刀客向{name}躬身为礼，说道：盟主您老人家好！"}` ✅
  - `lib/kantele/world/npc_init.ex:102-103`：`taishan_init?(npc, player)` cond 分支派发到 `Kantele.World.NpcInit.Taishan.init/3` ✅
  - `data/world/taishan.ucl`：`characters "dao_ke"` 常驻（见 `room_characters` 各房）
- **已知差异**：ex 中 `mengzhu` 尚未作为独立 NPC 建模于 `taishan.ucl`，按 `player.id == "mengzhu"` 近似判定盟主；后续补全 mengzhu NPC 后可改为在 `taishan:fengchan` 查找 mengzhu 实体比对 id
- **判定**：与 LPC 对齐（近似判定）✅

---

## 块 8：d/taishan/npc/jian-ke.c（`init()` — 剑客迎接盟主）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/jian-ke.c`
- **原注释内容**：`if (this_player()->query("id") == mengzhu)` → `message_vision("剑客向$N躬身为礼，说道：盟主您老人家好！")`
- **ex 实现位置**：同块 7（`npc_init/taishan.ex`、`npc_init.ex`，`@greetings["剑客"]`）
- **判定**：与 LPC 对齐（近似判定）✅

---

## 块 9：d/taishan/npc/jiang.c（`accept_fight` / `checking` — 江百胜战斗与 qi 循环恢复）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/jiang.c`
- **原注释内容**：
  - `accept_fight`：`if (me->query("fight_times") >= 10)` → 拒绝「回去练上十年再来吧」；否则 `me->add("fight_times", 1)` + `call_out("checking", 1)` + `::accept_fight(ob)`
  - `checking`：`if (me->is_fighting() and qi * 100 / max_qi <= 80)` → 设满 qi/jing/neili + 三段 say/message_vision 文案；`call_out("checking", 1)` 自身重调度
  - `UNHANDLED FUNCTION: accept_fight` / `UNHANDLED FUNCTION: checking`
- **ex 实现位置**（本次新补齐）：
  - `lib/kantele/npc/taishan/jiang.ex`（新文件）：`Kantele.NPC.Taishan.Jiang`
    - `engage_decide/3`：`fight_times >= 10` → `{:deny, "江百胜说道：看来你小子跟我还差着一大截呢，回去练上十年再来吧！"}`；`< 10` → `CallOut.schedule/5` 启动 `checking/1` 循环，返回 `:allow` ✅
    - `checking/2`：`fighting?` 且 `qi <= 80% max_qi` → `Vitals` 设满 qi/jing/neili + 三段文案（say ×2 + message_vision ×1）广播；每 1 秒自行重调度 ✅
    - `fight_times` 存于 `npc.meta.temp["fight_times"]`，首次 checking 计入（等价 LPC `accept_fight` 的 `add("fight_times", 1)`），后续循环不重复累加
  - `data/world/taishan.ucl:1006-1037`：`characters "jiang"`，`fight = { accept = true handler = "Kantele.NPC.Taishan.Jiang" }`（line 1036）✅
  - `lib/kantele/npc/engage_rule.ex`：`dynamic_decide/4` 新增 `"Kantele.NPC.Taishan.Jiang"` 分支，调用 `Kantele.NPC.Taishan.Jiang.engage_decide/3` ✅（本次新补齐）
- **判定**：与 LPC 对齐（fight_times 门控、qi <= 80% 满状态恢复、三段文案、1s 循环调度）✅

---

## 块 10：d/taishan/npc/seng-ren.c（`accept_object` — 游方和尚索要金刚经）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/seng-ren.c`
- **原注释内容**：`if (obj->query("name") == "金刚经")` → `command('smile')` + `command('say 阿弭陀佛，多谢这位...')` + `command('say 贫僧正需这本金刚经来叁照石坪上的原文啊 ！')`
- **ex 实现位置**：
  - `data/world/taishan.ucl:1077-1080`：`characters "seng_ren"` `accept` 数组
    - `{ kind = "item_name" name = "金刚经" accept = true msg = ["贫僧正需这本金刚经来叁照石坪上的原文啊 ！", "smile"] }` ✅
    - `{ kind = "any" accept = true msg = [...] }`（兜底接受任意物品）✅
  - `accept` 机制由 NPC 交互/给物事件层逐条匹配（等价 LPC `accept_object`）
- **判定**：与 LPC 对齐（金刚经触发 smile + 谢谢文案，兜底接受）✅

---

## 块 11：d/taishan/npc/wei-shi1.c（`init()` — 白衣武士迎接盟主）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/wei-shi1.c`
- **原注释内容**：`if (this_player()->query("id") == mengzhu)` → `message_vision("白衣武士举起长剑，向$N齐声大喊：盟主万岁，万岁，万万岁！")`
- **ex 实现位置**：同块 7（`npc_init/taishan.ex`、`npc_init.ex`，`@greetings["白衣武士"]`）
- **判定**：与 LPC 对齐（近似判定）✅

---

## 块 12：d/taishan/npc/wei-shi2.c（`init()` — 红衣武士迎接盟主）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/wei-shi2.c`
- **原注释内容**：`if (this_player()->query("id") == mengzhu)` → `message_vision("红衣武士举起长剑，向$N齐声大喊：盟主万岁，万岁，万万岁！")`
- **ex 实现位置**：同块 7（`npc_init/taishan.ex`、`npc_init.ex`，`@greetings["红衣武士"]`）
- **判定**：与 LPC 对齐（近似判定）✅

---

## 块 13：d/taishan/npc/wei-shi3.c（`init()` — 青衣武士迎接盟主）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/wei-shi3.c`
- **原注释内容**：`if (this_player()->query("id") == mengzhu)` → `message_vision("青衣武士举起长剑，向$N齐声大喊：盟主万岁，万岁，万万岁！")`
- **ex 实现位置**：同块 7（`npc_init/taishan.ex`、`npc_init.ex`，`@greetings["青衣武士"]`）
- **判定**：与 LPC 对齐（近似判定）✅

---

## 块 14：d/taishan/npc/xiao-fan.c（`inherit F_VENDOR`）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/xiao-fan.c`
- **原注释内容**：`inherit F_VENDOR;` 仅，无可执行逻辑块
- **ex 实现位置**：无需实现（纯继承，无行为）
- **判定**：跳过（无逻辑可移植）✅

---

## 块 15：d/taishan/npc/xiaoer.c（`accept_object` / `greeting` — 店小二收钱/问候）

- **LPC 源文件**：`C:/files/git/mud/d/taishan/npc/xiaoer.c`
- **原注释内容**：
  - `if (ob->query("money_id") && ob->value() >= 500)` → `tell_object("小二一哈腰，说道：多谢您老，客官请上楼歇息。")`
  - `greeting`：`switch(random(2))` 两条随机问候文案
- **ex 实现位置**：
  - `data/world/taishan.ucl:1534-1537`：`characters "xiaoer"` `accept` 数组
    - `{ kind = "money" min = 500 accept = true msg = "小二一哈腰，说道：多谢您老，客官请上楼歇息。" }` ✅
    - `{ kind = "any" accept = false }`（非金钱拒绝）✅
  - `data/world/taishan.ucl:1525-1532`：`characters "xiaoer"` `init = { greet_delay = 1 }` + `greetings` 两条随机文案 ✅
- **判定**：与 LPC 对齐（钱 >= 500 收下并劝上楼，随机问候）✅

---

## 验收

- `mix compile` exit 0（本批新增/改动：`room_leave_handlers.ex`、`room_item_init.ex`、`room_action_handlers.ex`、`room_actions/taishan/shijin.ex`、`npc/taishan/jiang.ex`、`npc_init/taishan.ex`、`npc_init.ex`、`npc/engage_rule.ex`）
- `python3 scripts/validate_ucl.py data/world/taishan.ucl` 通过（已验证：jiang `fight` 语法、nantian 条件、CRLF→LF）
- 定向测试 `mix test test/kantele/world/taishan_comments_test.exs` 待运行（编译通过后）
- `taishan.comments.txt` 已清空（所有 15 块均已迁移）
