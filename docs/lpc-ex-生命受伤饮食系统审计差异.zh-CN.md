# LPC → EX 生命/受伤/饮食系统审计差异报告（P9）

> 审计范围：LPC `feature/dbase.c`（继承 `CORE_DBASE`）、`feature/damage.c`、`feature/food.c`、`feature/liquid.c`、`kungfu/condition/hunger.c` → EX `lib/kantele/character/vitals.ex`、`lib/kantele/feature_damage.ex`、`lib/kantele/character/commands/eat_command.ex`、`lib/kantele/character/commands/drink_command.ex`、`lib/kantele/character/events/combat_event.ex`

## 1. 已对齐（✅）

| LPC | EX | 说明 |
|-----|----|------|
| `Vitals` struct：qi/jing/jingli/neili/food/water + max/base | `Kantele.Character.Vitals` struct 完全对齐 | 四条气血线 + 饥饿/口渴 |
| `receive_damage(type, dmg, who)` | `Feature.Damage.receive_damage/4` | 扣当前值，不为负；`who && dmg > 150` 触发 craze；设置心跳 |
| `receive_wound(type, dmg, who)` | `Feature.Damage.receive_wound/4` | 削减 eff_qi/eff_jing（EX 用 max_qi/max_jing 等价），夹住当前值；craze 除数为 3 |
| `receive_heal(type, heal)` | `Feature.Damage.receive_heal/3` | 当前值向上限回补，不超封顶 |
| `receive_curing(type, heal)` | `Feature.Damage.receive_curing/3` | 创伤上限向 base_* 回补 |
| `heal_up()` 心跳回复 | `Feature.Damage.heal_up/1` + `CombatEvent.regen/2` | 食物/水扣减、自然回复、早返回（见 G1 差异） |
| `max_food_capacity()` | `Feature.Damage.max_food_capacity/1` | `str*10+100` + tianshu2(+300) + greedy(+500) |
| `max_water_capacity()` | `Feature.Damage.max_water_capacity/1` | `str*10+100` + tianshu2(+300) + greedy(+500) |
| `eat <物品>` 命令 | `Kantele.Character.EatCommand` | busy 检查、饱食上限拒服、food_supply、do_effect、吃完销毁、`in <容器>`、only_do_effect（天赋仙丹） |
| `drink <容器>` 命令 | `Kantele.Character.DrinkCommand` | remaining 递减、water +30、do_effect、喝空提示、酒类醉度、`in <容器>`、only_do_effect/can_drink |
| `unconcious()` | `Feature.Damage.unconcious/1` | qi/jing 置 0、block_msg/all、复活定时、房间广播 |
| `die()`（玩家分支） | `Feature.Damage.process_death/2` → `die/3` | qi/jing 置 1、ghost 标记、移至死亡房间、尸体生成 |
| `reincarnate()` | `Feature.Damage.reincarnate/1` | ghost 清除、eff_qi/eff_jing 恢复到 max |

## 2. 差异与缺口（⚠️ 需补齐）

### G1（已修复）：食物/水心跳扣减未接入 regen 循环

**LPC**：`feature/damage.c#heal_up()` 每心跳扣 food/water 各 1，食物/水 < 1 时提前返回停止自然回复；若 food/water 均 > 0，则移除 hunger 条件。

**EX（修复前）**：`CombatEvent.regen/2` 仅调用 `Vitals.regenerate/3`，**未调用** `Feature.Damage.heal_up/1`。`heal_up/1` 中的食物/水扣减、守卫精力消耗、精力修为（jingli）等逻辑从未在生产中执行。

**已修复（T1）**：`CombatEvent.regen/2` 已接入食物/水每心跳扣 1（`lib/kantele/character/events/combat_event.ex:2713-2736`），
水归零停止自然回复、食物归零停止 jingli/neili 修为，并按 LPC 早返回语义处理；`Feature.Damage.heal_up/1` 保留原实现。

**后果**：
- 玩家食物/水永不减少，饥饿/口渴机制形同虚设
- `eat_command.ex` 中的 `max_food_capacity` 检查虽存在，但食物/水不会自然耗尽，进食失去意义
- `Vitals.new()` 初始 food/water = 200，之后永不变化

**等效 LPC 源码**（`feature/damage.c:509-636`）：
```c
int heal_up()
{
    // ... nopoison / prison ...
    if (my["water"] > 0) { my["water"] -= 1; update_flag++; }
    if (my["food"] > 0) { my["food"] -= 1; update_flag++; }
    if (my["water"] < 1 && is_user) return update_flag;  // 口渴停止回复
    // ... 守卫消耗 ...
    my["jing"] += (my["con"] + my["max_jingli"] / 10) / scale;
    // ... eff_jing 回升 ...
    if (!me->is_busy()) my["qi"] += (my["con"] * 2 + my["max_neili"] / 20) / scale;
    // ... eff_qi 回升 ...
    if (my["food"] < 1 && is_user) return update_flag;  // 饥饿停止回复
    // ... jingli / neili 回复 ...
}
```

### G2（已修复）：缺少 `hunger` 饥饿条件（LPC `kungfu/condition/hunger.c`）

**LPC**：当 food <= 0 或 water <= 0 时，施加 `hunger` 条件，按持续时间（duration）分档发作：
- duration == 4：警告「你饿得头晕眼花……/你渴得喉咙冒烟……」（视食/水哪个为 0）
- duration == 7：强烈警告「你饿得快死了……/你渴得要虚脱了……」
- duration >= 13：玩家晕倒（`unconcious()`）；巫师或 age < 16 的玩家自动设满 food/water 并移除条件
- 若 food > 0 且 water > 0，移除条件（return 0）

**EX（修复前）**：无等效条件。食物/水归零后仅停止自然回复，没有警告文案，没有晕倒机制，玩家可无限期处于饥饿/口渴状态而不受任何惩罚。

**已修复（T2–T4）**：新增 `Kantele.Condition.Hunger`（`lib/kantele/condition/hunger.ex`）并接入
`CombatEvent.regen/2` 的 `apply_hunger/5`（`combat_event.ex:2749`）；`test/kantele/condition/hunger_test.exs` 覆盖
duration 4/7/13 分档、食/水单独与同时为零、巫师/未成年豁免、恢复后移除。

### G4（已修复，2026-12-21）：`eat` / `drink` 的 `in <容器>` 语法

**LPC**：`cmds/std/eat.c` / `drink.c` 支持 `eat <食物> in <容器>`、`drink <液体> in <容器>`（从背包或房间地面容器取物）。

**EX（修复前）**：`EatCommand` / `DrinkCommand` 只按物品名在背包查找，容器语法缺失。

**已修复**：两个命令的 `run/2` 按 `" in "` 拆分 `item_name`，先在背包/房间定位容器，再从容器内容取物并走原消费流程
（`eat_command.ex` / `drink_command.ex` 的 `find_*_target/3` + `take_from_container/3`）。
路由保持 `command |> spaces() |> text(:item_name)`（`text/1` 贪婪吃下整串，故拆分放在 `run/2`）。

### G5（已修复，2026-12-21）：`only_do_effect` 天赋仙丹 `do_effect` 未建模

**LPC**：`clone/fam/gift/*.c` 12 颗天赋仙丹 + 萦香丸/福缘丹/驻颜丹的 `do_effect(me)`，`cmds/std/eat.c` 对
`only_do_effect` 物品直接调 `do_effect` 而不看 verbs。

**已修复**：见 `docs/lpc-ex-丹药天赋系统移植计划.zh-CN.md`（`Kantele.Item.Effect.Gift` + `clone_lib.ucl` 补元数据/三件物品 +
`EatCommand` 放宽 only_do_effect 入口）。

### G3（有意差异，不做）：`receive_heal`/`receive_curing` 类型扩展

**LPC**：仅允许 `:qi` / `:jing`。

**EX**：`receive_heal/3` 和 `receive_curing/3` 额外允许 `:neili`。

**决策**：记为有意设计差异，EX 更 permissive，不影响 LPC 兼容性，不做更改。

## 3. 现有测试覆盖

| 测试文件 | 覆盖内容 |
|----------|----------|
| `test/kantele/character/vitals_test.exs` | damage/wound/regenerate/heal/curing/new() food/water 初始值 |
| `test/kantele/feature_damage_test.exs` | receive_damage/receive_wound/unconcious/heal_up 食物水扣减/早返回/旧存档兜底 |
| `test/kantele/condition/hunger_test.exs` | hunger 条件 duration 4/7/13 分档、恢复移除、巫师/未成年豁免 |
| `test/kantele/character/eat_command_test.exs` | 进食 + `in <容器>` + only_do_effect（仙丹）入口 |
| `test/kantele/character/drink_command_test.exs` | 饮水 + `in <容器>` + only_do_effect/can_drink |
| `test/kantele/item/effect/gift_test.exs` | 天赋仙丹 `do_effect`（gift.c 逐行 + perwan/kardan/youthdan） |

## 4. 结论

| 项目 | 状态 |
|------|------|
| Vitals 数据结构 | ✅ 对齐 |
| damage/wound/heal/curing 核心逻辑 | ✅ 对齐 |
| max_food_capacity / max_water_capacity | ✅ 对齐 |
| eat / drink 命令（含 `in <容器>`、only_do_effect） | ✅ 对齐 |
| unconcious / die / reincarnate | ✅ 对齐 |
| 食物/水心跳扣减接入 regen 循环 | ✅ 已修复（G1 / T1） |
| `hunger` 饥饿条件（警告 + 晕倒） | ✅ 已修复（G2 / T2–T4） |
| `only_do_effect` 天赋仙丹 `do_effect` | ✅ 已修复（G5 / 2026-12-21） |
| receive_heal/curing 类型扩展 | ⚠️ G3 有意差异，不做 |

后续动作：见 `docs/lpc-ex-生命受伤饮食系统移植计划.zh-CN.md` 与
`docs/lpc-ex-丹药天赋系统移植计划.zh-CN.md`。