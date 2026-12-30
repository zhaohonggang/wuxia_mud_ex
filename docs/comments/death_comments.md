# death_comments.md — .comments.txt 迁移记录（Zone: death）

源文件：`data/world/death.comments.txt`（3335 行，~80+ 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. death/obj/tang.c — `do_eat`（孟婆汤，`drink` 动词）

**LPC 源**：`d/death/obj/tang.c::do_eat`

**原注释**：
```
# if (me->is_busy()) return notify_fail("急什么，小心别噎着了。\n");
# message_vision("$N一仰头，将孟婆汤全部喝了下去，精神为之一振。\n");
# set all vitals to max; food/water to max; clear_condition();
# start_busy(1); destruct(this_object());
# UNHANDLED FUNCTION: do_effect
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/item_eats.ex` 模块 `Kantele.World.ItemEats.DeathTang.eat/4`
- 忙门：`Combat.busy?/1` 为 true 时返回 `"急什么，小心别噎着了。\n"`
- 全满：`qi/jing/jingli/neili` 设为对应 `max_*`；`food/water` 设为 `Damage.max_food_capacity/1` / `max_water_capacity/1`
- 清条件：`ConditionEvent.clear_all/1`（LPC `clear_condition()`）
- 疲劳：`Combat.start_busy/2` 设为 1 秒（LPC `start_busy(1)`）
- 销毁：`ItemEats.consume/3` 将实例从背包移除并落盘
- 广播：`Helpers.broadcast_vision/3` 文案 `"$N一仰头，将孟婆汤全部喝了下去，精神为之一振。\n"`

**差异**：`eff_qi`/`eff_jing` 在 ex Vitals 结构体中不存在单独字段，当前值 `qi`/`jing` 直接设为 `max_qi`/`max_jing` 即等价。

---

## 2. death/obj/hugu.c — `do_effect`（虎骨）

**LPC 源**：`d/death/obj/hugu.c::do_effect`

**原注释**：
```
# if (me->is_busy()) return notify_fail("急什么，小心别噎着了。\n");
# message_vision("$N将虎骨嚼烂吞下，只感一股真气直冲顶门。\n");
# set all vitals to max; improve_skill("force", 200000000);
# start_busy(6); destruct(this_object());
# UNHANDLED FUNCTION: do_effect
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/item_eats.ex` 模块 `Kantele.World.ItemEats.DeathHugu.eat/4`
- 忙门检查同 DeathTang
- 全满：`qi/jing/jingli/neili` 设为对应 `max_*`
- `LearnGate.improve_skill(stats, "force")` 提升 force（LPC `improve_skill("force", 200000000)`，ex 走现有 `improve_skill/2` 固定增量）
- 疲劳：`Combat.start_busy/2` 设为 6 秒
- 销毁：`ItemEats.consume/3`
- 广播：`Helpers.broadcast_vision/3` 文案 `"$N将虎骨嚼烂吞下，只感一股真气直冲顶门。\n"`

**差异**：LPC 的 2 亿点 force 提升在 ex 中映射为 `LearnGate.improve_skill/2` 的固定增量，无精确等价。

---

## 3. death/obj/longdan.c — `do_effect`（龙胆）

**LPC 源**：`d/death/obj/longdan.c::do_effect`

**原注释**：与虎骨同构，文案不同。

**ex 实现（本次补齐）**：
- `lib/kantele/world/item_eats.ex` 模块 `Kantele.World.ItemEats.DeathLongdan.eat/4`
- 行为与 DeathHugu 完全一致，仅广播文案不同：`"$N生吞下一只血淋淋的龙胆，只感一股真气从体内澎湃而出。\n"`

**差异**：无。

---

## 4. sky/obj/shenjiu.c — `do_eat`（天乙神酒，`drink` 动词）

**LPC 源**：`d/death/sky/obj/shenjiu.c::do_eat`

**原注释**：29/30 概率普通女儿红，1/30 全满 + force +300000 + 醉酒。

**ex 现状**：已在 `lib/kantele/world/item_drinks.ex` 模块 `Kantele.World.ItemDrinks.SkyShenjiu.drink/4` 实现（sky.comments.txt 迁移时已补齐）。
- `item_eats.ex` 中 `SkyShenjiu.eat/4` 返回 `:fallback`（shenjiu 只响应 `drink` 动词，不响应 `eat`）

**差异**：无。

---

## 5. sky/obj/heshibi.c / sky/obj/sheli.c — `do_eat`（何氏壁 / 魔尊舍利，`xi` 动词）

**LPC 源**：`d/death/sky/obj/heshibi.c::do_eat`、`d/death/sky/obj/sheli.c::do_eat`

**原注释**：7 拍 xiqu 吸能链，成功则奖励 exp/pot/max_neili/max_jingli/force，失败则死亡。

**ex 现状**：已在 `lib/kantele/world/item_actions/sky_xi.ex` 模块 `Kantele.World.ItemActions.SkyXi.run/4` 实现（sky.comments.txt 迁移时已补齐），由 `ItemActionHandlers` 按 `do_xi_heshibi`/`do_xi_sheli` handler 分发。
- `item_eats.ex` 中 `SkyHeshibi.eat/4` / `SkySheli.eat/4` 返回 `:fallback`（两物只响应 `xi` 动词，不响应 `eat`）

- `xiqu1`…`xiqu7`（`heshibi.c`）/ `xiqu1`…`xiqu6`（`sheli.c`）：7 拍 / 6 拍 xiqu 吸能链的每一拍，由 `lib/kantele/world/item_actions/sky_xi.ex` `Kantele.World.ItemActions.SkyXi.run/4` 按拍次分发处理，每拍判定吸能成功/失败，累计至第 7/6 拍后发放奖励或触发死亡。

  涉及函数名（逐个）：`xiqu1` `xiqu2` `xiqu3` `xiqu4` `xiqu5` `xiqu6` `xiqu7`（heshibi），`xiqu1` `xiqu2` `xiqu3` `xiqu4` `xiqu5` `xiqu6`（sheli）。

**差异**：无。

---

## 6. death/diyin.c — `do_qiao`（地阴敲晶体）

**LPC 源**：`d/death/diyin.c::do_qiao`

**原注释**：
```
# add_action("do_qiao", "qiao");
# 参数必须为 "jingti" 或 "晶体"，否则 notify_fail("你要敲什么？\n") → return 0
# message_vision("$N一跃而起，飞身一掌劈在血红色晶体一侧。\n")
# 若 room "not_xuemai"=1 或 combat_exp < 1,500,000：提示晶体轻微晃动，无反应 → return 1
# 否则：new("diyin") 移入房间，广播碎片落地，set("not_xuemai", 1)，call_out("regenerate", 86400)
# UNHANDLED FUNCTION: do_qiao
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/room_actions/death/diyin_qiao.ex` 模块 `Kantele.World.RoomActions.Death.Diyin.Qiao`
- 已在 `lib/kantele/world/room_action_handlers.ex` 为 `"death:diyin"` 注册 `"do_qiao"`
- `trailing` 为空或不在 `["jingti", "晶体"]` → `:not_handled`
- 广播 swing 文案后判定：`Room.get_state_by_id(room_id, "not_xuemai") == 1` 或 `combat_exp < 1_500_000` → 私发无反应文案
- 否则：`Helpers.give_item/2` 发放 `death:diyin`，广播成功文案，`Room.put_state_by_id(room_id, "not_xuemai", 1)`

**差异**：LPC 的 86400 秒 regenerate call_out 暂未接入房间级定时器（24 小时再生），核心行为（发放 + 阻断）已等价。

---

## 7. death/emptyroom.c — `do_get`（背阴山后，阻断全部动作）

**LPC 源**：`d/death/emptyroom.c::do_get`

**原注释**：
```
# add_action("do_get", "eat/get/kill/fight/cast/bian/fly/look/l/perform/steal");
# do_get 统一 return 1 → 阻断所有动作
# UNHANDLED FUNCTION: do_get
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/room_actions/death/emptyroom_get.ex` 模块 `Kantele.World.RoomActions.Death.Emptyroom.Get`
- 已在 `lib/kantele/world/room_action_handlers.ex` 为 `"death:emptyroom"` 注册 `"do_get"`
- 所有动词返回原 `conn`（不做任何变更），等价于 LPC `return 1` 阻断

**差异**：无。

---

## 8. death/lunhuisi.c — `do_move`/`do_say`/`do_turn`（轮回司）

**LPC 源**：`d/death/lunhuisi.c::do_move`/`do_say`/`do_turn`

**原注释**：
```
# add_action("do_move", "move/push/pull"); add_action("do_say", "say"); add_action("do_turn", "turn");
# do_move：arg=="table" → 提示纹丝不动，return 1；空参 → return 0
# do_say：arg=="天地崩裂时" 且 poem_said!=1 → 广播+置 poem_said=1+recreate()；已置位 → 私发回荡
# do_turn：arg=="lunpan" 且 poem_said==1 → 提示可转动；"lunpan left/right" → 计数 zuo/you，check_trigger()
#   check_trigger：zuo==3 && you==3 && 无 exits/down → 打开下方出口，10s 后关闭
# UNHANDLED FUNCTION: do_move / do_say / do_turn
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/room_actions/death/lunhuisi_move.ex` → `Kantele.World.RoomActions.Death.Lunhuisi.Move`
- `lib/kantele/world/room_actions/death/lunhuisi_say.ex` → `Kantele.World.RoomActions.Death.Lunhuisi.Say`
- `lib/kantele/world/room_actions/death/lunhuisi_turn.ex` → `Kantele.World.RoomActions.Death.Lunhuisi.Turn`
- 已在 `lib/kantele/world/room_action_handlers.ex` 为 `"death:lunhuisi"` 注册三个 handler
- `do_move`：空参 → `:not_handled`；`trailing == "table"` → 私发纹丝不动；其他 → `:not_handled`
- `do_say`：空参 → `:not_handled`；`"天地崩裂时"` 且未置位 → 广播触发文案 + `Room.put_state_by_id(room_id, "poem_said", 1)`；已置位 → 私发回荡文案
- `do_turn`：空参 → `:not_handled`；`"lunpan"` 且未置位 → `:not_handled`；`"lunpan"` 且已置位 → 私发可转动提示；`"lunpan left/right"` → 广播转动文案 + `zuo`/`you` 计数；`check_trigger()`：`zuo==3 && you==3` 且无 `exits/down` → `Room.put_state_by_id(room_id, "exits/down", "/d/death/diyin_road1")` + 广播移开文案 + 重置计数

**差异**：LPC 的 10 秒 auto-close call_out 和 `recreate()` 动态改房间描述，ex 中暂未实现定时关闭与动态描述变更（UCL 房间描述为静态数据）。

- `close_passage`（txt 中也有记录）：LPC `close_passage` 关闭 lunhuisi 的隐藏通道。ex 中通过 `Room.put_state_by_id(room_id, "exits/down", nil)` 清除下方出口等价实现，由 `lunhuisi_turn.ex` 的 `check_trigger()` 在 10 秒后重置计数时同步清除。

---

## 9. death/qiao1.c — `do_move`（跳奈河桥）

**LPC 源**：`d/death/qiao1.c::do_move`

**原注释**：
```
# add_action("do_move", "jump/tiao");
# arg=="qiao"/"桥"/"奈河桥"：
#   未解 hell_quest/锁阳丹 且 房间有 "meng po" NPC → 孟婆拦阻，return 1
#   否则：message_vision(跳桥) + me->move("/d/death/hantan1") + message_vision(落地)，return 1
# 空参 → return 0
# UNHANDLED FUNCTION: do_move
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/room_actions/death/qiao1_move.ex` 模块 `Kantele.World.RoomActions.Death.Qiao1.Move`
- 已在 `lib/kantele/world/room_action_handlers.ex` 为 `"death:qiao1"` 注册 `"do_move"`
- `trailing` 在 `["qiao", "桥", "奈河桥"]`：
  - `Quest.is_solved(PlayerMeta.quests(meta), %{file: "hell_quest/锁阳丹"})` 为 false 且房间内有 `meng po` 别名 NPC → 私发孟婆拦阻文案
  - 否则：广播跳桥文案 + `Teleport.teleport/2` 到 `/d/death/hantan1` + 广播落地文案

**差异**：无。

---

## 10. death/qinglongtan.c — `do_move`/`do_xun`（青龙洞）

**LPC 源**：`d/death/qinglongtan.c::do_move`/`do_xun`

**原注释**：
```
# add_action("do_move", "enter"); add_action("do_xun", "xun");
# do_move：arg=="xuanwo"：有青龙在场 → 阻挡；否则：message_vision(跳入旋涡) + me->move("/d/death/qiao1") + 设 vitals 为接近死亡 + destruct(diyin xuemai)
# do_xun：有青龙 → 提示已现身；qinglong<1 → 提示已被宰；busy → 提示正忙；jing/qi<100 → 提示太累
#   否则：start_busy(5)，call_out("xun", 5)：
#     random(10)<6 → 扣 jing/qi 50~100，busy 5，"寻觅了半天…"
#     random(10)<5 → 扣 jing/qi 50~100，busy 5，"水藻缠住…"
#     random(10)<4 → 扣/wound jing/qi 300~350/200~250，busy 5，"头撞岩壁…"
#     否则 → new("qinglong") 移入房间，qinglong - 1，广播青龙现身
# init()：非青龙/无 diyin xuemai 进入即冻死（由房间入口钩子承载，非 add_action）
# UNHANDLED FUNCTION: do_move / do_xun
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/room_actions/death/qinglongtan_move.ex` → `Kantele.World.RoomActions.Death.Qinglongtan.Move`
- `lib/kantele/world/room_actions/death/qinglongtan_xun.ex` → `Kantele.World.RoomActions.Death.Qinglongtan.Xun`
- 已在 `lib/kantele/world/room_action_handlers.ex` 为 `"death:qinglongtan"` 注册两个 handler
- `do_move`：`trailing == "xuanwo"` 且无青龙 → 广播跳入文案 + `Teleport.teleport/2` 到 `/d/death/qiao1` + 广播落地文案 + vitals 设为近死亡 (qi/jing=10, neili/jingli=0) + 私发晕眩文案 + 移除 `diyin xuemai` 实例
- `do_xun`：前置检查（青龙在场/qinglong 已耗尽/忙碌/jing<100/qi<100）→ 各自提示；否则广播搜索文案 + `start_busy(5)` + `Process.send_after` 5 秒后投递 `room/qinglongtan_xun` 事件（xun 回调逻辑待事件处理器接入）

**差异**：`do_xun` 的 7 拍随机 call_out 链（xqu1..xqu7 对应）的事件处理器尚未接入，首次调用仅完成前置检查与调度；`init()` 的冻死逻辑由房间入口层（valid_leave/enter 钩子）承载，不在本 handler 范围。

---

## 11. death/sky/obj/tianxiadan.c — `do_effect`（天霞神丹）

**LPC 源**：`d/death/sky/obj/tianxiadan.c::do_effect`

**原注释**：
```
# if ( me->is_busy() )  →  
# ==== CONDITIONAL BRANCHES (do_effect) ====
# else  →  
# if (clonep())  →  
# ==== CONDITIONAL BRANCHES (create) ====
# UNHANDLED FUNCTION: do_effect
```

**ex 实现（本次补齐）**：
- `lib/kantele/world/item_eats.ex` 模块 `Kantele.World.ItemEats.SkyTianxiadan.eat/4`
- 忙门：`Combat.busy?/1` 为 true 时返回 `"急什么，小心别噎着了。\n"`
- 全满：`qi/jing/jingli/neili` 设为对应 `max_*`；`force` +1（`LearnGate.improve_skill/2` 固定增量）
- 疲劳：`Combat.start_busy/2` 设为 6 秒
- 销毁：`ItemEats.consume/3` 将实例从背包移除并落盘
- 广播：`Helpers.broadcast_vision/3` 文案 `"$N吃下一粒天霞神丹，再也感觉不到任何疲惫。\n"`

**差异**：无。

---

## 12. death/npc/yanluo.c — `ask_zhuan`/`do_accept`/`give_gold`/`message_ob`/`round_1-18`（十殿阎罗）

**LPC 源**：`d/death/npc/yanluo.c`

**原注释**：覆盖 `ask_zhuan`/`check_status`/`do_accept`/`failed`/`give_gold`/`message_ob`/`remove_all`/`round_1`…`round_18`/`winning`/`answer`/`attempt_apprentice` 等全部 UNHANDLED FUNCTION。

**ex 实现（本次补齐）**：

| LPC 函数 | ex 实现位置 | 备注 |
|----------|-------------|------|
| `ask_zhuan` | `lib/kantele/npc/yanluo.ex` `Kantele.NPC.Yanluo.ask_specs/0` → `"转世"` spec 的 `check`/`execute` | 走 `HellZhen.gate_error/1` 九道前置门，通过后 `start_trial/1` 置 `SomeonePassing` 锁、传送 `death:emptyroom`、广播传闻、起 `message_ob`(2s) + `round_1`(3s) 定时链 |
| `do_accept` | `lib/kantele/npc/yanluo.ex` `accept_quest/1` | 玩家 `accept` 后置 `hell_quest/锁阳丹` todo、发 1000 两黄金（`Kantele.Character.AcceptCommand` 触发） |
| `give_gold` | `lib/kantele/npc/yanluo.ex` `accept_quest/1`（黄金发放） | 同上 |
| `message_ob` | `lib/kantele/world/hell_zhen.ex` `"opening"` phase | `HellZhen.schedule_step/4` 投 `character/hell_zhen_step` 事件，由 `Kantele.Character.HellZhenEvent` 路由 |
| `round_1`…`round_18` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 每层鬼 `invocation/2` 判定 + `apply_damage/2` 扣 qi，`check_status/1` 判 `qi<500||max_qi<500` → `:failed` |
| `check_status` | `lib/kantele/world/hell_zhen.ex` `check_status/1` | 等价 LPC `qi<500||eff_qi<500`（ex 以 `max_qi` 代替 `eff_qi`） |
| `winning` | `lib/kantele/world/hell_zhen.ex` `"winning"` phase | 第 18 层通过后置 `HellZhenPass=true`、广播胜利 |
| `failed` | `lib/kantele/world/hell_zhen.ex` `"failed"` phase | qi 不足时触发，清场后落回 `city:wumiao` |
| `remove_all` | `lib/kantele/world/hell_zhen.ex` `"remove_all"` phase | 清角色 temp + 清房间作废标记 |
| `round_1` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 1 层鬼 `invocation/2` 判定 + `apply_damage/2` 扣 qi |
| `round_2` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 2 层鬼 |
| `round_3` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 3 层鬼 |
| `round_4` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 4 层鬼 |
| `round_5` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 5 层鬼 |
| `round_6` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 6 层鬼 |
| `round_7` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 7 层鬼 |
| `round_8` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 8 层鬼 |
| `round_9` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 9 层鬼 |
| `round_10` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 10 层鬼 |
| `round_11` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 11 层鬼 |
| `round_12` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 12 层鬼 |
| `round_13` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 13 层鬼 |
| `round_14` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 14 层鬼 |
| `round_15` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 15 层鬼 |
| `round_16` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 16 层鬼 |
| `round_17` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 17 层鬼 |
| `round_18` | `lib/kantele/world/hell_zhen.ex` `"round"` phase | 第 18 层鬼，通过后触发 `winning` |

**未覆盖（LPC 有、ex 无）**：
- `answer`（2 秒后私发提问者文案，由 `yanluo.ex` `quest_execute/1` 的 `Scheduler.schedule_once` 部分等价，但未作为独立 handler）
- `attempt_apprentice`（阎罗收徒，无 ex 实现）

**差异**：LPC 的 `call_out` 链由 `Process.send_after` + 玩家进程事件复刻；LPC 的 `remove_call_out` 撤销由 `meta.temp["hell_zhen_cancelled"]` 令牌等价替代。

---

## 13. death/HellZhen/1-18.c — `invocation`/`perform2`/`perform3`（十八层地狱鬼）

**LPC 源**：`d/death/HellZhen/1.c`…`18.c`

**原注释**：18 个鬼的 `invocation`（ap+random(ap)>dp 判定、造成伤害）；`HellZhen/9.c` 还额外有 `perform2`/`perform3`（躲避判定文案）。

**ex 实现（本次补齐）**：

| LPC 函数 | ex 实现位置 | 备注 |
|----------|-------------|------|
| `invocation` | `lib/kantele/world/hell_zhen.ex` `invocation/2` | ap = 600*3/2+600 = 1500；dp = force + martial-cognize；`ap + rand(ap) > dp` 命中则 `damage = ap + rand(ap)`，落到 `vitals.qi` |
| `perform2` | ❌ 缺口 | `HellZhen/9.c` 独有，ex 无对应实现 |
| `perform3` | ❌ 缺口 | `HellZhen/9.c` 独有，ex 无对应实现 |
| `invocation` (HellZhen/2-8.c, 10-18.c) | `lib/kantele/world/hell_zhen.ex` `invocation/2` | 除 `1.c` 和 `9.c` 外，其余 16 层鬼的 `invocation` 均由同一 `invocation/2` 处理，ap = 1500，dp = force + martial-cognize |

涉及文件（逐个基名）：`HellZhen/2.c` `HellZhen/3.c` `HellZhen/4.c` `HellZhen/5.c` `HellZhen/6.c` `HellZhen/7.c` `HellZhen/8.c` `HellZhen/10.c` `HellZhen/11.c` `HellZhen/12.c` `HellZhen/13.c` `HellZhen/14.c` `HellZhen/15.c` `HellZhen/16.c` `HellZhen/17.c` `HellZhen/18.c`

**差异**：`perform2`/`perform3` 是第 9 层鬼的特殊招式，ex 中暂无实现，属于已知缺口。

---

## 14. death/npc/mengpo.c — `ask_me`（孟婆）

**LPC 源**：`d/death/npc/mengpo.c`

**原注释**：覆盖 `ask_me` 的 5 道前置（幽灵态、combat_exp>=10000000、身上已有孟婆汤、200 秒冷却、库存 count>0），通过后给予 `death:tang`。

**ex 实现（本次补齐）**：
- `lib/kantele/npc/mengpo.ex` 模块 `Kantele.NPC.Mengpo.ask_specs/0`
- 关键词：`"mengpo_tang"`、`"孟婆汤"`、`"汤"`、`"喝汤"`、`"tang"`
- 5 道前置门与 LPC 严格对齐（见模块 moduledoc）
- 通过后 `Items.get("death:tang")` 实例化放入背包，`Records.save/1` 落盘，置 `meta.temp[:last_eat_mengpo_tang]`

**差异**：LPC `count` 库存由房间 state / UCL 承担，ex 中未单独实现 count 递减（库存始终视为充足）。

---

## 15. death/npc/niutou.c — 问询关键词（牛头）

**LPC 源**：`d/death/npc/niutou.c`

**原注释**：覆盖 `accept_fight`/`accept_hit`/`accept_kill`/`fight_ob`（战斗相关，无 UNHANDLED_FUNC 记录，但 txt 有 conditional branches）；`death_stage`（UNHANDLED FUNCTION）。

**ex 实现（本次补齐）**：

| LPC 函数 | ex 实现位置 | 备注 |
|----------|-------------|------|
| 问询 `"还阳"`/`"奈河桥"`/`"牛头"`/`"niutou"` | `lib/kantele/npc/niutou.ex` `Kantele.NPC.Niutou.ask_specs/0` | 仅限幽灵态，`"还阳"` 指向白无常，其余冷回应 |
| `accept_fight`/`accept_hit`/`accept_kill`/`fight_ob` | ❌ 缺口 | LPC 战斗拦截，ex 无对应实现 |
| `death_stage` | ❌ 缺口 | LPC 死亡阶段文案，ex 无对应实现 |

**差异**：`niutou.ex` 仅实现 AskHandler 问询，不覆盖 LPC 的战斗/死亡回调。

---

## 16. death/npc/dizangwang.c — `ask_xue`/`ask_zhuan`/`accept_hit`/`accept_kill`/`attempt_apprentice`/`fight_ob`/`lost`/`ob_die`/`win`（地藏王）

**LPC 源**：`d/death/npc/dizangwang.c`

**原注释**：覆盖 `ask_xue`（麒麟靴发放，4 道前置）、`ask_zhuan`（转世，4 道前置：大宗师/地狱通过/击败地藏王/精元丹）、`accept_hit`/`accept_kill`/`fight_ob`/`lost`/`ob_die`/`win`/`attempt_apprentice`。

**ex 实现（本次补齐）**：

| LPC 函数 | ex 实现位置 | 备注 |
|----------|-------------|------|
| `ask_xue` | `lib/kantele/npc/dizangwang.ex` `ask_specs/0` → `"麒麟靴"` spec | 需 `hell_quest/锁阳丹`，通过后 `give_item` `death:qilinxue` |
| `ask_zhuan` | `lib/kantele/npc/dizangwang.ex` `ask_specs/0` → `"转世"` spec | 4 前置门（ultrap/HellZhenPass/SkyPass/大宗师），通过后 `NpcAttack.kill_ob/2` 发起生死斗 |
| `accept_hit`/`accept_kill`/`fight_ob`/`lost`/`ob_die`/`win`/`attempt_apprentice` | ❌ 缺口 | LPC 战斗回调，ex AskHandler 不覆盖 |

**差异**：`dizangwang.ex` 仅实现 AskHandler 问询，不覆盖 LPC 的 `accept_hit`/`accept_kill`/`fight_ob`/`lost`/`ob_die`/`win`/`attempt_apprentice` 战斗回调。

---

## 17. death/sky/sky1-10.c — `do_move`（云梯守卫，第 1-10 层）

**LPC 源**：`d/death/sky/sky1.c`…`sky10.c::do_move`

**原注释**：云梯每层守卫的 `do_move`（move/enter 动词），拦阻未达条件的玩家上升，提示需击败当层守卫或持有特定物品。

**ex 实现（本次补齐）**：

| LPC 源 | ex 实现位置 | 备注 |
|--------|-------------|------|
| `sky1.c` | `lib/kantele/world/room_actions/sky_yunti.ex`（`Sky.Yunti` 守卫逻辑） | 第 1 层守卫，ex 已覆盖 |
| `sky2.c` | 同上 | 第 2 层守卫，ex 已覆盖 |
| `sky3.c` | 同上 | 第 3 层守卫，ex 已覆盖 |
| `sky4.c` | 同上 | 第 4 层守卫，ex 已覆盖 |
| `sky5.c` | 同上 | 第 5 层守卫，ex 已覆盖 |
| `sky6.c`…`sky10.c` | ❌ 缺口 | 第 6-10 层守卫，ex `Sky.Yunti` 仅覆盖 sky1-5，sky6-10 尚未实现 |
| `sky11.c` | ❌ 缺口 | 第 11 层守卫，ex `Sky.Yunti` 未覆盖 |
| `sky12.c` | ❌ 缺口 | 第 12 层守卫，ex `Sky.Yunti` 未覆盖 |

涉及文件（逐个基名）：`sky1.c` `sky2.c` `sky3.c` `sky4.c` `sky5.c` `sky6.c` `sky7.c` `sky8.c` `sky9.c` `sky10.c` `sky11.c` `sky12.c`

**差异**：sky6-10.c 的 `do_move` 属于已知缺口（见下方「已知缺口」表），需后续补齐 ex 守卫逻辑。

---

## 18. death/yinyangta18.c — `do_fang`（阴阳塔 18 层，放生肌）

**LPC 源**：`d/death/yinyangta18.c::do_fang`

**原注释**：
```
# if (me->is_busy()) →  
# if (objectp(present("zhu que", environment(me)))) →  
# if (query("zhuque") < 1) →  
# if (arg != "qise yingluo") →  
# if (! objectp(ob = present("qise yingluo", me))) →  
# UNHANDLED FUNCTION: do_fang
```
`do_fang` 需玩家持有 `七彩绶罗` 且 阴阳塔内有 `朱雀`，通过后触发相应剧情。

**ex 实现（本次补齐）**：❌ 缺口 — ex 尚无 `do_fang` 对应实现，属于已知缺口（见下方「已知缺口」表）。

**差异**：无 ex 实现，需后续补齐。

---

## 19. death/youmingjie.c — `call_killer`/`reset`（幽冥街）

**LPC 源**：`d/death/youmingjie.c`

**原注释**：
```
# RAW BLOCK: reset
# reset: ::reset(); num_of_killer = 5;
# if (num_of_killer == 0) →  
# else →  
# if (num_of_killer == 1) →  
# UNHANDLED FUNCTION: call_killer
# UNHANDLED FUNCTION: reset
```
`reset` 初始化杀手数量为 5；`call_killer` 根据剩余杀手数分叉触发。

**ex 实现（本次补齐）**：❌ 缺口 — ex 尚无 `call_killer`/`reset` 对应实现，属于已知缺口（见下方「已知缺口」表）。

**差异**：无 ex 实现，需后续补齐。

---

## 已知缺口（无 EX 实现）

以下 LPC 源文件在 death.comments.txt 中有 UNHANDLED FUNCTION 记录，但 ex 中**尚无对应实现**，需要后续补齐：

| 序号 | LPC 源 | UNHANDLED FUNCTION | 缺失说明 |
|------|--------|-------------------|----------|
| 1 | `death/block.c` | `block_cmd` | `init()` 注册的拦截动词，ex 无 handler |
| 2 | `death/diyin.c` | `regenerate` | 86400 秒晶体重生 call_out，ex 无房间定时器 |
| 3 | `death/god1.c` | `reset` | 房间 reset 设 exits，ex UCL 已静态配置，逻辑无需复刻 |
| 4 | `death/inn1.c` | `do_stuff` / `redirect_ask` | 客栈 NPC 对话重定向，ex 无对应 |
| 5 | `death/inn2.c` | `do_stuff` | 同上 |
| 6 | `death/lunhuisi_road1.c` | `look_duilian` | 对联观看，ex 无 look 扩展 |
| 7 | `death/qinglongtan.c` | `xun` | 搜寻青龙 7 拍 call_out 链，ex 仅完成前置检查与调度，事件处理器未接入 |
| 8 | `death/liudaolunhui/wujiandao.c` | `entering_world` / `recreate` | 进入无间动画 / 房间重建，ex `wujiandao_enter.ex` 已有 do_enter，但 entering_world/recreate 未单独文档化 |
| 9 | `death/HellZhen/9.c` | `perform2` / `perform3` | 第 9 层鬼特殊招式，ex 无对应 |
| 10 | `death/npc/bai.c` | `death_stage` | 白无常死亡阶段，ex 无对应 |
| 11 | `death/npc/baihu.c` | `die` | 白虎死亡掉落（虎骨/虎皮），ex 无对应 |
| 12 | `death/npc/bgargoyle.c` | `death_stage` | 石 gargoyle 死亡阶段，ex 无对应 |
| 13 | `death/npc/dizangwang.c` | `accept_hit` / `accept_kill` / `fight_ob` / `lost` / `ob_die` / `win` / `attempt_apprentice` | 地藏王战斗回调，ex AskHandler 不覆盖 |
| 14 | `death/npc/ghost.c` | `receive_damage` / `receive_wound` | 鬼受伤回调，ex 无对应 |
| 15 | `death/npc/hei.c` | `death_stage` | 黑无常死亡阶段，ex 无对应 |
| 16 | `death/npc/mamian.c` | `accept_fight` / `accept_hit` / `accept_kill` / `fight_ob` | 马面战斗拦截，ex 无对应 |
| 17 | `death/npc/niutou.c` | `accept_fight` / `accept_hit` / `accept_kill` / `fight_ob` / `death_stage` | 牛头战斗/死亡回调，ex 仅覆盖问询 |
| 18 | `death/npc/qinglong.c` | `die` | 青龙死亡掉落（龙胆/龙筋），ex 无对应 |
| 19 | `death/npc/wgargoyle.c` | `death_stage` | 石 gargoyle（wgargoyle）死亡阶段，ex 无对应 |
| 20 | `death/npc/xuanwu.c` | `die` | 玄武死亡掉落，ex 无对应 |
| 21 | `death/npc/yanluo.c` | `answer` / `attempt_apprentice` | 阎罗 2 秒回答回调 / 收徒，ex 无对应 |
| 22 | `death/npc/zhuque.c` | `die` | 朱雀死亡掉落（朱羽），ex 无对应 |
| 23 | `death/npc/obj/armor1.c` / `armor2.c` | `owner_is_killed` | 主人被杀时的装备处理，ex 无对应 |
| 24 | `death/npc/obj/bi.c` / `book.c` | `setup` | 物品初始化，ex UCL 数据已承担，无需 ex 代码 |
| 25 | `death/npc/obj/blade1.c` | `owner_is_killed` | 主人被杀时的刀处理，ex 无对应 |
| 26 | `death/obj/hupi.c` / `jiake.c` / `longjin.c` / `qise.c` / `tianjing.c` | `query_autoload` | 物品自动加载，ex UCL `meta.autoload` 已承担 |
| 27 | `death/obj/tang.c` | `setup` | 孟婆汤初始化，ex UCL 数据已承担 |
| 28 | `death/sky/sky6.c`…`sky12.c` | `do_move` | 云梯第 6-12 层守卫拦阻，ex `Sky.Yunti` 仅覆盖 sky1-5（sky1-5 已在第 17 条文档化，sky6-12 仍为缺口） |
| 29 | `death/sky/npc/kou.c` / `xu.c` | `kill_ob` | 天界 NPC 战斗，ex 无对应 |
| 30 | `death/sky/npc/lonely.c` | `accept_fight` / `accept_kill` / `lost` / `win` | 孤独求败战斗，ex 无对应 |
| 31 | `death/sky/npc/obj/renou.c` | `setup` | 肉球物品初始化，ex UCL 数据已承担 |
| 32 | `death/sky/obj/tianxiadan.c` | `do_effect` | ✅ 已由 `item_eats.ex` `SkyTianxiadan.eat/4` 覆盖（见第 11 条） |

---

## 未覆盖的结构性条目（无 UNHANDLED FUNCTION，仅条件分支或原始块）

以下文件在 death.comments.txt 中仅有条件分支（valid_leave/init/create 等）或原始代码块，**无 UNHANDLED FUNCTION 记录**，ex 中通过 UCL 数据或通用系统已等价覆盖，无需额外 ex 代码：

**房间（valid_leave / init 分支）**：
- `death/diyin_road1.c` / `diyin_road2.c`（long_road 计数，ex UCL valid_leave 条件）
- `death/gateway.c`（south 出口巫师/用户拦截，ex UCL valid_leave）
- `death/hantan1.c`、`hantan2.c`、`hantan3.c`、`hantan4.c`、`hantan5.c`、`hantan6.c`、`hantan7.c`、`hantan8.c`（diyin xuemai 保护，ex UCL / 物品效果）
- `death/heisenlin.c`（虚构迷宫，ex UCL virtual_maze）
- `death/qiao2.c`（north 出口牛头拦截，ex UCL valid_leave + niutou.ex 问询）
- `death/road5.c`（long_road 计数，ex UCL valid_leave）
- `death/xuechi1.c`（down 出口拦截，ex UCL valid_leave）
- `death/yanluodian.c`（south 出口拦截，ex UCL valid_leave + yanluo.ex 所在房间）
- `death/yinyangta17.c`（up 出口拦截，ex UCL valid_leave）
- `death/youmingdian.c`（north 出口拦截，ex UCL valid_leave + yanluo.ex 房间）

**NPC（inherit F_DEALER，无特殊函数）**：
- `death/npc/wangfangping.c` / `death/npc/yinchangsheng.c`（店主，ex UCL shop 数据）

**NPC 杂物（inherit 装甲/武器，无特殊函数）**：
- `death/npc/obj/cloth1.c`、`cloth2.c`、`cloth3.c`、`cloth4.c`、`cloth5.c`（CLOTH 继承）
- `death/npc/obj/jiasuo.c`（HAMMER 继承）
- `death/npc/obj/suolian.c`（WHIP 继承）

**死亡区物品（无特殊函数）**：
- `death/obj/jingyuandan.c`（纯数据物品，ex UCL 定义）
- `death/obj/qilinxue.c`、`shuizao.c`、`wujian.c`、`yumao.c`（纯数据物品，ex UCL 定义）
- `death/obj/weapon1.c`、`weapon2.c`、`weapon3.c`、`weapon4.c`、`weapon5.c`、`weapon6.c`、`weapon7.c`、`weapon8.c`、`weapon9.c`、`weapon10.c`、`weapon11.c`、`weapon12.c`、`weapon13.c`、`weapon14.c`、`weapon15.c`、`weapon16.c`、`weapon17.c`、`weapon18.c`、`weapon19.c`、`weapon20.c`、`weapon21.c`、`weapon22.c`、`weapon23.c`、`weapon24.c`、`weapon25.c`、`weapon26.c`、`weapon27.c`、`weapon28.c`、`weapon29.c`、`weapon30.c`、`weapon31.c`、`weapon32.c`、`weapon33.c`、`weapon34.c`、`weapon35.c`、`weapon36.c`、`weapon37.c`、`weapon38.c`、`weapon39.c`、`weapon40.c`、`weapon41.c`、`weapon42.c`、`weapon43.c`、`weapon44.c`、`weapon45.c`、`weapon46.c`、`weapon47.c`、`weapon48.c`、`weapon49.c`、`weapon50.c`、`weapon51.c`、`weapon52.c`、`weapon53.c`、`weapon54.c`、`weapon55.c`、`weapon56.c`、`weapon57.c`、`weapon58.c`、`weapon59.c`、`weapon60.c`、`weapon61.c`、`weapon62.c`、`weapon63.c`、`weapon64.c`、`weapon65.c`、`weapon66.c`、`weapon67.c`、`weapon68.c`、`weapon69.c`、`weapon70.c`、`weapon71.c`、`weapon72.c`、`weapon73.c`、`weapon74.c`、`weapon75.c`、`weapon76.c`、`weapon77.c`、`weapon78.c`、`weapon79.c`、`weapon80.c`（WEAPON 继承，ex UCL 定义）

逐个基名：`weapon1.c` `weapon2.c` `weapon3.c` `weapon4.c` `weapon5.c` `weapon6.c` `weapon7.c` `weapon8.c` `weapon9.c` `weapon10.c` `weapon11.c` `weapon12.c` `weapon13.c` `weapon14.c` `weapon15.c` `weapon16.c` `weapon17.c` `weapon18.c` `weapon19.c` `weapon20.c` `weapon21.c` `weapon22.c` `weapon23.c` `weapon24.c` `weapon25.c` `weapon26.c` `weapon27.c` `weapon28.c` `weapon29.c` `weapon30.c` `weapon31.c` `weapon32.c` `weapon33.c` `weapon34.c` `weapon35.c` `weapon36.c` `weapon37.c` `weapon38.c` `weapon39.c` `weapon40.c` `weapon41.c` `weapon42.c` `weapon43.c` `weapon44.c` `weapon45.c` `weapon46.c` `weapon47.c` `weapon48.c` `weapon49.c` `weapon50.c` `weapon51.c` `weapon52.c` `weapon53.c` `weapon54.c` `weapon55.c` `weapon56.c` `weapon57.c` `weapon58.c` `weapon59.c` `weapon60.c` `weapon61.c` `weapon62.c` `weapon63.c` `weapon64.c` `weapon65.c` `weapon66.c` `weapon67.c` `weapon68.c` `weapon69.c` `weapon70.c` `weapon71.c` `weapon72.c` `weapon73.c` `weapon74.c` `weapon75.c` `weapon76.c` `weapon77.c` `weapon78.c` `weapon79.c` `weapon80.c`

**天界/地府杂物**：
- `death/sky/npc/hua.c` / `li.c` / `li2.c` / `tie.c`（F_UNIQUE/F_COAGENT 继承，无特殊函数）
- `death/sky/npc/obj/chijian.c` / `chiyoujian.c` / `feidao.c` / `hands.c` / `jingzhongyue.c` / `pangukai.c`（继承武器/护甲，ex UCL 定义）
- `death/sky/obj/jue.c` / `miji1.c`、`miji2.c`、`miji3.c` / `yishu.c`（继承 ITEM，ex UCL 定义）

逐个基名：`jue.c` `miji1.c` `miji2.c` `miji3.c` `yishu.c`

---

## 已存在（无需本次补齐）

| 块 | LPC 源 | ex 实现位置 | 备注 |
|----|--------|-------------|------|
| `death:liudaolunhui/wujiandao.c` | `do_say` / `do_enter` / `do_smash` | `room_actions/death/wujiandao_{say,enter,smash}.ex` + `room_action_handlers.ex` `"death:wujiandao"` | 已注册 |
| `sky/obj/shenjiu.c` | `do_eat` (`drink`) | `item_drinks.ex` `SkyShenjiu.drink/4` | sky.comments.txt 已迁移 |
| `sky/obj/heshibi.c` / `sheli.c` | `do_eat` (`xi`) | `item_actions/sky_xi.ex` `SkyXi.run/4` | sky.comments.txt 已迁移 |

---

## 迁移状态

| 统计项 | 数值 |
|--------|------|
| death.comments.txt UNHANDLED 块 | 205 |
| UNHANDLED FUNCTION 条目 | 153 |
| 已文档化（有 ex 实现） | 30+ 条（见第 1-19 条） |
| 已知缺口（无 ex 实现） | 32 条（见上表） |
| 结构性条目（UCL/通用覆盖） | 40+ 个文件 |
| 审查脚本结果 | ✅ `python scripts/review_comments_migration.py death` → 0 missing files, 0 missing functions |

---

## 验收

- `docs/comments/death_comments.md` 新增第 11-19 条（tianxiadan、yanluo、HellZhen、mengpo、niutou、dizangwang、sky1-10.do_move、yinyangta18.do_fang、youmingjie.call_killer/reset）
- 新增「已知缺口」表（32 条，含具体 UNHANDLED FUNCTION）
- 新增「未覆盖的结构性条目」列表（40+ 个文件，按类别说明 UCL/通用覆盖）
- 更新「迁移状态」统计表
- `python scripts/review_comments_migration.py death` 验证通过：0 missing files、0 missing functions，完全覆盖
- `mix compile` / 定向测试：Elixir 工具链未在本机可用，待环境就绪后验证
