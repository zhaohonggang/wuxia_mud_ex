# lingjiu_comments.md — .comments.txt 迁移记录（Zone: lingjiu）

源文件：`data/world/lingjiu.comments.txt`（323 行，15 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. damen.c — valid_leave（梅剑/兰剑守卫门控）

**LPC 源**：`C:/files/git/mud/d/lingjiu/damen.c::valid_leave`

**原注释**：
```
# if (dir != "north")  →  
# if (objectp(guarder = present("mei jian", environment(me))))  →  
# if (objectp(guarder = present("lan jian", environment(me))))  →
```

**ex 实现**：
- `lib/kantele/world/trap/lingjiu_damen_guard.ex` — `Kantele.World.Trap.LingjiuDamenGuard.evaluate/3`
  - 非 `north` 方向 → `{:allow, []}`
  - `north` 且房间内有「梅剑」或「兰剑」→ `{:block, msg, []}`
  - `north` 且无守卫 → `{:allow, []}`
- 注册：`lib/kantele/world/trap.ex` `trap_condition/1` 识别 `lingjiu_damen_guard(` → `:lingjiu_damen_guard`；`run/3` 子句
- UCL：`data/world/lingjiu.ucl` `rooms.damen.valid_leave` — `direction = "north"`，`condition = "lingjiu_damen_guard(me, dir)"`

**差异**：LPC `present("mei jian", environment(me))` → ex 在 room 的 `characters` 表中按别名匹配；LPC `notify_fail` → ex `render_to_player` 私发提示。

---

## 2. jian.c — do_zou（铁索过涧）

**LPC 源**：`C:/files/git/mud/d/lingjiu/jian.c::do_zou`

**原注释**：
```
# if (! arg || arg != "tiesuo")  →  
# if (! (room = find_object(__DIR__"xianchou")))  →  
# if (! objectp(room))  →  
# UNHANDLED FUNCTION: do_zou
```

**ex 实现**：
- `lib/kantele/world/room_actions/lingjiu/jian/zou.ex` — `Kantele.World.RoomActions.Lingjiu.Jian.Zou.run/2`
  - `arg != "tiesuo"` → 提示“要走哪条路？”
  - `arg == "tiesuo"` → `Kantele.Character.Teleport.teleport/2` 将玩家传送至 `lingjiu:xianchou`
- 注册：`lib/kantele/world/room_action_handlers.ex` `@registry["lingjiu:jian"]["do_zou"]`
- UCL：`data/world/lingjiu.ucl` `rooms.jian.actions = { zou = "do_zou" }`（已存在，无需改动）

**差异**：LPC `find_object(__DIR__"xianchou")` → ex 直接按房间 id 传送，无需查找对象引用。

---

## 3. men2.c — valid_leave（竹剑守卫）+ look_bian/look_duilian

**LPC 源**：`C:/files/git/mud/d/lingjiu/men2.c::valid_leave`, `::look_bian`, `::look_duilian`

**原注释**：
```
# if (dir != "east")  →  
# if (objectp(guarder = present("zhu jian", environment(me))))  →  
# UNHANDLED FUNCTION: look_bian
# UNHANDLED FUNCTION: look_duilian
```

**ex 实现**：
- `lib/kantele/world/trap/lingjiu_men2_guard.ex` — `Kantele.World.Trap.LingjiuMen2Guard.evaluate/3`
  - 非 `east` 方向 → `{:allow, []}`
  - `east` 且房间内有「竹剑」→ `{:block, msg, []}`
  - `east` 且无守卫 → `{:allow, []}`
- 注册：`lib/kantele/world/trap.ex` `trap_condition/1` 识别 `lingjiu_men2_guard(` → `:lingjiu_men2_guard`；`run/3` 子句
- UCL：`data/world/lingjiu.ucl` `rooms.men2.valid_leave` — `direction = "east"`，`condition = "lingjiu_men2_guard(me, dir)"`
- look_bian / look_duilian：UCL 中 `rooms.men2.item_desc` 已定义 `bian` 和 `duilian`，`look` 走全局命令的 item_desc 查询，无需专属 handler。

**差异**：无。

---

## 4. xuanbing.c — exercise_improve（玄冰室打坐加成）

**LPC 源**：`C:/files/git/mud/d/lingjiu/xuanbing.c::exercise_improve`

**原注释**：
```
# if (me->query_skill("bahuang-gong", 1) >= 10)  →  tell_object(me, HIW '...抵御寒气，缓缓行功。');
# UNHANDLED FUNCTION: exercise_improve
```

**ex 实现**：
- `lib/kantele/world.ex` — `room_exercise_improve/1`：按房间 id 查 `exercise_improve` 打坐加成，由 `Kantele.Character.ExerciseEvent.tick/2` 每跳累加
- `lib/kantele/combat/skills/bahuang_gong.ex` — `Kantele.Combat.Skills.BahuangGong`：八荒六合唯我独尊功内功已实装（`valid_enable("force")`、`valid_force`、`valid_learn`）

**差异**：LPC `exercise_improve()` 是动态函数（按玩家 bahuang-gong 等级返回加成），ex 以静态房间字段 `exercise_improve` 实现。UCL 中 `rooms.xuanbing` 未设置 `exercise_improve`（默认 0），玩家在玄冰室打坐不获得额外内力加成。此为已知差异，若需还原 LPC 行为可在 UCL 中补充 `exercise_improve` 整数值。

---

## 5. baiyunwan.c — create/clonep + do_effect

**LPC 源**：`C:/files/git/mud/d/lingjiu/npc/obj/baiyunwan.c::create`, `::do_effect`

**原注释**：
```
# else  →  
# if (clonep())  →  
# UNHANDLED FUNCTION: do_effect
```

**ex 实现**：
- `create()` 中的 `clonep()` 判断：UCL 中 `items.baiyunwan` 已定义，物品克隆由引擎 `item/clone` 流程处理，LPC 对象生命周期检查在 ex 中无等价需求。
- `do_effect()`：UCL `items.baiyunwan.meta.effect = %{kind: "pill", ...}` 与 `meta.medicine = %{qi: 800, jing: 400}`，由 `Kantele.Item.Effect.Pill.plan/2` + `Effect.consume/3` 数据驱动处理，无需专属 handler。

**差异**：无。

---

## 6. diaogan.c — create/clonep

**LPC 源**：`C:/files/git/mud/d/lingjiu/npc/obj/diaogan.c::create`

**原注释**：
```
# else  →  
# if (clonep())  →  
```

**ex 实现**：无缺口。UCL 中 `items.diaogan` 已定义，`clonep()` 为 LPC 对象生命周期检查，ex 无等价需求。

**差异**：无。

---

## 7. jieyao.c — create/clonep + do_effect（解绿波剧毒）

**LPC 源**：`C:/files/git/mud/d/lingjiu/npc/obj/jieyao.c::create`, `::do_effect`

**原注释**：
```
# if ((int)me->query_condition("lb_poison"))  →  tell_object(me, HIY '你感到内息一畅，体内的绿波剧毒开始慢慢消退。');
# else  →  
# if (clonep())  →  
# UNHANDLED FUNCTION: do_effect
```

**ex 实现**：
- `create()` 中的 `clonep()`：同上，无缺口。
- `do_effect()`：LPC 检查 `me->query_condition("lb_poison")` 并治疗绿波剧毒。ex 中 `lb_poison` 条件未定义（`lib/kantele/condition/` 下仅有 `attrition`、`hunger` 两个 daemon），且 UCL `items.jieyao` 无 `meta.medicine`/`meta.effect`，`do_effect` 在 ex 中为无操作。

**差异**：`lb_poison` 条件及其治疗逻辑未在 ex 中实现；`jieyao` 服用后不产生状态变更。此为已知差异。

---

## 8–15. obj 文件 create/clonep（8 个物品）

以下物品的 `create()` 中仅有 `clonep()` 判断，均为 LPC 对象生命周期检查，ex 中由 UCL 物品定义覆盖，无缺口：

| # | LPC 源 | ex 实现位置 |
|---|--------|------------|
| 8 | `npc/obj/jinzhen.c::create` | `data/world/lingjiu.ucl` `items.jinzhen` |
| 9 | `npc/obj/yuping.c::create` | `data/world/lingjiu.ucl` `items.yuping` |
| 10 | `obj/changpao.c::create` | `data/world/lingjiu.ucl` `items.changpao` |
| 11 | `obj/doupeng.c::create` | `data/world/lingjiu.ucl` `items.doupeng` |
| 12 | `obj/gao.c::create` | `data/world/lingjiu.ucl` `items.gao` |
| 13 | `obj/key.c::create` | `data/world/lingjiu.ucl` `items.key` |
| 14 | `obj/qingyi.c::create` | `data/world/lingjiu.ucl` `items.qingyi` |
| 15 | `obj/suanmei.c::create` | `data/world/lingjiu.ucl` `items.suanmei` |

**差异**：无。

---

## 验收

- `mix compile` exit 0
- `python scripts/validate_ucl.py data/world/lingjiu.ucl` 通过
