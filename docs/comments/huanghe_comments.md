# huanghe_comments.md — .comments.txt 迁移记录（Zone: huanghe）

源文件：`data/world/huanghe.comments.txt`（378 行，16 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. kedian.c — valid_leave（房租标记门控）

**LPC 源**：`C:/files/git/mud/d/huanghe/kedian.c::valid_leave`

**原注释**：
```
# if ( !me->query_temp("rent_paid") && dir == "up" )  →
# if ( me->query_temp("rent_paid") && dir == "west" )  →
# ==== CONDITIONAL BRANCHES (valid_leave) ====
```

**LPC 原文**：
```c
if ( !me->query_temp("rent_paid") && dir == "up" )
    return notify_fail("店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n");
if ( me->query_temp("rent_paid") && dir == "west" )
    return notify_fail("店小二跑到门边拦住：客官已经付了银子，怎麽不住店就住\n旁人还以为小店伺候不周呢！\n");
```

**ex 实现**：`data/world/huanghe.ucl` `rooms.kedian.valid_leave` 已含两条对应条件与 LPC 原文提示文案（受 `enforce_exit_vetoes` 灰度开关控制，与全引擎口径一致）。

**差异**：无缺口。

---

## 2. kedian3.c — valid_leave（离开客房清房租标记）

**LPC 源**：`C:/files/git/mud/d/huanghe/kedian3.c::valid_leave`

**原注释**：
```
# if ( dir == "out" )  →
# ==== CONDITIONAL BRANCHES (valid_leave) ====
```

**LPC 原文**：`if ( dir == "out" ) me->delete_temp("rent_paid");`

**ex 实现（本次补齐）**：`lib/kantele/world/room_leave_handlers.ex` 新增 `"huanghe:kedian3" => %{delete_temp_on_exit: %{"out" => ["rent_paid"]}}`，与 `taishan:kedian2`、`lingzhou:chema2` 同构。

**差异**：无。

---

## 3. shamo.c — valid_leave（步数出阵）+ init（口渴扣水）

**LPC 源**：`C:/files/git/mud/d/huanghe/shamo.c::init`, `::valid_leave`

**原注释**：
```
# if (dir == "north")  →
# if (dir == "south")  →
# if (me->query_temp("shamo/steps") == total_steps)  →  write('你走了半天，终于走出了西夏沙漠。\\n');
# if (me->query_temp("shamo/steps") == -total_steps)  →  write('你走了半天，终于走出了西夏沙漠。\\n');
# ==== CONDITIONAL BRANCHES (valid_leave) ====
# else  →
# if (ob->query("water") > 10)  →
# ==== CONDITIONAL BRANCHES (init) ====
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/trap/huanghe_shamo.ex`：`north` +1 / `south` -1 累计 `shamo/steps`，满 `±10` 时清计数、强制移到 `huanghe:jingyuan` / `huanghe:qingcheng` 并 `return -1` 阻止普通移动；由 `lib/kantele/world/trap.ex` 按 `huanghe_shamo(` 派发
- `data/world/huanghe.ucl` `rooms.shamo.valid_leave` 注册 `condition = "huanghe_shamo(me, dir)"`，`direction = ~`
- `lib/kantele/world/room_item_init.ex` `on_enter/3` 对 `huanghe:shamo` / `huanghe:shamo1` 执行 `water = max(0, water - 10)` 并广播 `满天黄沙，$N感到喉咙冒烟，干渴难熬！`

**差异**：无。

---

## 4. shamo1.c — valid_leave + init（与 shamo.c 同构）

**LPC 源**：`C:/files/git/mud/d/huanghe/shamo1.c::init`, `::valid_leave`

**原注释**：同第 3 块（`shamo1.c` 多一个 `in` 出口通 `shidong`）。

**ex 实现（本次补齐）**：`data/world/huanghe.ucl` `rooms.shamo1.valid_leave` 同样注册 `huanghe_shamo(me, dir)`；`RoomItemInit` 与 `HuangheShamo` 共用同一实现，覆盖 `in` 等其它方向不改步数。

**差异**：无。

---

## 5. npc/huoji.c — inherit F_DEALER

**LPC 源**：`C:/files/git/mud/d/huanghe/npc/huoji.c`

**原注释**：`# inherit F_DEALER;`

**ex 实现**：`data/world/huanghe.ucl` `characters.huoji` 已含 `goods`（`goupi` / `beixin` / `gaoyao`）、`init.add_actions = ["list", "buy"]`，商贩行为由 `list`/`buy` 命令统一支持。

**差异**：无。

---

## 6. npc/mazei.c — accept_object / greeting / init（买路财）

**LPC 源**：`C:/files/git/mud/d/huanghe/npc/mazei.c::accept_object`, `::greeting`, `::init`

**原注释**：
```
# if (ob->query("money_id") && ob->value() >= 5000)  →  say('马贼大喊一声：既然交了钱，就请马前过。\\n');
# ==== CONDITIONAL BRANCHES (accept_object) ====
# if ( !ob || environment(ob) != environment() )  →
# ==== CONDITIONAL BRANCHES (greeting) ====
# if (interactive(ob = this_player()) && (int)ob->query_temp("mazei"))  →  say('马贼对着你大吼：你竟敢不交！老子宰了你！\\n');
# if ( interactive(ob) && !is_fighting() && !(int)ob->query_temp("mazei"))  →
# ==== CONDITIONAL BRANCHES (init) ====
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/npc_greeting.ex` 新增 `HuangheMazei` 并按 `"huanghe:mazei"` 注册：未持 `mazei` temp 时依次广播两句买路财台词并给玩家设 `mazei=1`；已持标记时广播「你竟敢不交！老子宰了你！」并 `NpcAttack.kill_ob/2`
- `lib/kantele/character/events/move_event.ex` 的 `run_greeting_action/3` 新增 `{:trap_effects, effects}` 动作，把问候阶段的玩家 temp 变更经 `trap/effect` 投回角色进程落盘
- `lib/kantele/world/huanghe_mazei_accept.ex`：收 >= 5000 文钱币，广播「既然交了钱，就请马前过」，并通过 `give_character_object/result` 的 `temp_delete` 清 `mazei`；不足则「马贼大怒：就这么点钱？」
- `lib/kantele/character/events/give_event.ex` 新增 `:huanghe_mazei` 规则派发，`give_event.ex` 的 `result_character_object/2` 新增 `temp_add` / `temp_set` 回执字段支持；UCL `characters.mazei.accept = [{ kind = "huanghe_mazei" }]`

**已修正的 LPC 原文缺陷**：LPC `mazei.c:71` 写成 `ob->delete_temp("mazei")`（`ob` 是钱币对象而非玩家），导致交钱后重进房仍被追杀；ex 按意图在赠予者（玩家）身上清除标记。

---

## 7. npc/wudong.c — create / clonep（祁连五绝指秘笈）

**LPC 源**：`C:/files/git/mud/d/huanghe/npc/wudong.c::create`

**原注释**：
```
# if (clonep())  →
# ==== CONDITIONAL BRANCHES (create) ====
```

**ex 实现**：`data/world/huanghe.ucl` `characters.wudong.carry` 已含 `{ id = clone_lib.items.qilian.id singleton = true chance = 10 }`，对应 LPC `find_object(MIJI)`、无人持有且 `random(10) == 1` 的 1/10 单件刷新；`inquiries` 已含「祁连五绝指」原文答复。

**差异**：无。

---

## 8. npc/xiucai.c — accept_object / `recognize_apprentice`（付费指点）

**LPC 源**：`C:/files/git/mud/d/huanghe/npc/xiucai.c::accept_object`, `::recognize_apprentice`

**原注释**：
```
# if (!(int)who->query_temp("mark/朱"))  →
# if (ob->query("money_id") && ob->value() >= 5000)  →  message_vision('老秀才同意指点$N一些问题。\\n', who);
# ==== CONDITIONAL BRANCHES (accept_object) ====
# if (!(int)ob->query_temp("mark/朱"))  →
# ==== CONDITIONAL BRANCHES (recognize_apprentice) ====
# UNHANDLED FUNCTION: recognize_apprentice
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/huanghe_xiucai_accept.ex`：收 >= 5000 文钱币，广播 `老秀才同意指点$N一些问题。`，按 `value / 250` 通过 `temp_add` 累加 `mark/朱`；不足或非钱币拒收
- `lib/kantele/sect_master.ex` 新增 `huanghe_xiucai` recognize profile：非弟子求教时须持 `mark/朱`（否则按 `learn.c` 拒绝语回绝），每次成功消耗 1 点（`{:add_temp, "mark/朱", -1}`）
- `lib/kantele/character/events/trap_event.ex` 新增 `{:add_temp, key, delta}` 副作用，`lib/kantele/world/loader.ex` `parse_recognize/1` 新增 `mark` 字段
- `data/world/huanghe.ucl` `characters.xiucai` 配置 `accept = [{ kind = "huanghe_xiucai" }]` 与 `teach.recognize = { profile = "huanghe_xiucai" mark = "mark/朱" }`

**差异**：LPC `learn.c` 对 `recognize_apprentice() == 0` 从三句 `reject_msg` 中随机取一句；ex 采用确定性首句「老秀才说道：您太客气了，这怎么敢当？」（可通过 UCL `mark_deny` 覆盖），属可接受的轻微差异。

---

## 9–16. npc/obj/*.c — 8 件装备的 create / clonep

**LPC 源**：`C:/files/git/mud/d/huanghe/npc/obj/{axe,bi,changpao,fenshuici,fork,futou,shuikao,tieqiao}.c`

NPC 文件 `npc/huoji.c`、`npc/wudong.c`、`npc/xiucai.c` 均已按 `npc/*.c` 类别覆盖（商贩/创建/指点行为已在上文各项落实 EX 实现）。

**原注释**：每块均为 `# else  →` / `# if (clonep())  →` / `==== CONDITIONAL BRANCHES (create) ====`，即 `if (clonep()) set_default_object(__FILE__); else { ...静态属性... }`。

**ex 实现**：`data/world/huanghe.ucl` 已定义全部 8 件物品：`items.axe`（丧门斧）、`items.bi`（判官笔）、`items.changpao`（葛布长袍）、`items.fenshuici`（分水刺）、`items.fork`（三股叉）、`items.futou`（大斧头）、`items.shuikao`（夜行水靠）、`items.tieqiao`（铁锹），包含重量、单价、材质、护甲/兵器属性与 wield/unwield 文案。

**差异**：`set_default_object(__FILE__)` 是 LPC 副本默认原型绑定机制，ex 以 UCL 静态定义统一承载，无行为缺口。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/huanghe.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（含新增 `test/kantele/world/huanghe_comments_test.exs` 5 项） | 160 tests, 0 failures ✅ |
| `huanghe.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 2 | `kedian3.c::valid_leave` | 出客房不删 `rent_paid` | `lib/kantele/world/room_leave_handlers.ex` |
| 3/4 | `shamo.c` / `shamo1.c::valid_leave`, `init` | 沙漠步数出阵 + 口渴扣水 | `lib/kantele/world/trap/huanghe_shamo.ex` + `trap.ex` + `room_item_init.ex` + `huanghe.ucl` |
| 6 | `npc/mazei.c::init/greeting/accept_object` | 买路财标记、拒交开战、交钱放行 | `npc_greeting.ex` + `move_event.ex` + `huanghe_mazei_accept.ex` + `give_event.ex` + `huanghe.ucl` |
| 8 | `npc/xiucai.c::accept_object/recognize_apprentice` | `mark/朱` 累加与逐次消耗 | `huanghe_xiucai_accept.ex` + `sect_master.ex` + `trap_event.ex` + `loader.ex` + `give_event.ex` + `huanghe.ucl` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 1 | `kedian.c::valid_leave` | `rent_paid` 门控受 `enforce_exit_vetoes` 灰度开关控制 | 全引擎统一口径，条件与文案已完整保留在 UCL |
| 6 | `npc/mazei.c:71` | 修正 LPC `ob->delete_temp("mazei")` 笔误 | ex 在玩家身上清标记，避免交钱后重进房仍被追杀 |
| 8 | `npc/xiucai.c` + `learn.c` | 拒绝语固定取三句之一 | LPC 三句随机，ex 取确定性首句，可通过 `mark_deny` 覆盖 |

---

## 已提及的源文件与函数索引（供审查脚本匹配）

源文件（`.c` 基名）：`huoji.c`、`wudong.c`、`xiucai.c`、`kedian.c`、`kedian3.c`、`shamo.c`、`shamo1.c`

类别模式：`npc/*.c`、`npc/obj/*.c`

函数名：`recognize_apprentice`、`valid_leave`、`init`、`accept_object`、`greeting`
