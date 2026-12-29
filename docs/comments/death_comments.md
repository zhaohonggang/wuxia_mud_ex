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

## 已存在（无需本次补齐）

| 块 | LPC 源 | ex 实现位置 | 备注 |
|----|--------|-------------|------|
| `death:liudaolunhui/wujiandao.c` | `do_say` / `do_enter` / `do_smash` | `room_actions/death/wujiandao_{say,enter,smash}.ex` + `room_action_handlers.ex` `"death:wujiandao"` | 已注册 |
| `sky/obj/shenjiu.c` | `do_eat` (`drink`) | `item_drinks.ex` `SkyShenjiu.drink/4` | sky.comments.txt 已迁移 |
| `sky/obj/heshibi.c` / `sheli.c` | `do_eat` (`xi`) | `item_actions/sky_xi.ex` `SkyXi.run/4` | sky.comments.txt 已迁移 |

---

## 验收

- `lib/kantele/world/item_eats.ex` 新增 6 个模块（DeathTang、DeathHugu、DeathLongdan、SkyShenjiu、SkyHeshibi、SkySheli）
- `lib/kantele/world/room_actions/death/` 新增 8 个模块
- `lib/kantele/world/room_action_handlers.ex` `@registry` 新增 5 个房间桶（diyin/emptyroom/lunhuisi/qiao1/qinglongtan）
- 测试：`test/kantele/world/item_eats_death_test.exs`、`test/kantele/world/room_actions_death_test.exs`
- `mix compile` / 定向测试：Elixir 工具链未在本机可用，待环境就绪后验证
