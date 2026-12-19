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
| `eat <物品>` 命令 | `Kantele.Character.EatCommand` | busy 检查、饱食上限拒服、food_supply、do_effect、吃完销毁 |
| `drink <容器>` 命令 | `Kantele.Character.DrinkCommand` | remaining 递减、water +30、do_effect、喝空提示、酒类醉度 |
| `unconcious()` | `Feature.Damage.unconcious/1` | qi/jing 置 0、block_msg/all、复活定时、房间广播 |
| `die()`（玩家分支） | `Feature.Damage.process_death/2` → `die/3` | qi/jing 置 1、ghost 标记、移至死亡房间、尸体生成 |
| `reincarnate()` | `Feature.Damage.reincarnate/1` | ghost 清除、eff_qi/eff_jing 恢复到 max |

## 2. 差异与缺口（⚠️ 需补齐）

### G1（核心缺口）：食物/水心跳扣减未接入 regen 循环

**LPC**：`feature/damage.c#heal_up()` 每心跳扣 food/water 各 1，食物/水 < 1 时提前返回停止自然回复；若 food/water 均 > 0，则移除 hunger 条件。

**EX**：`CombatEvent.regen/2`（`lib/kantele/character/events/combat_event.ex:2576`）仅调用 `Vitals.regenerate/3`，**未调用** `Feature.Damage.heal_up/1`。`heal_up/1` 中的食物/水扣减、守卫精力消耗、精力修为（jingli）等逻辑从未在生产中执行。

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

### G2（核心缺口）：缺少 `hunger` 饥饿条件（LPC `kungfu/condition/hunger.c`）

**LPC**：当 food <= 0 或 water <= 0 时，施加 `hunger` 条件，按持续时间（duration）分档发作：
- duration == 4：警告「你饿得头晕眼花……/你渴得喉咙冒烟……」（视食/水哪个为 0）
- duration == 7：强烈警告「你饿得快死了……/你渴得要虚脱了……」
- duration >= 13：玩家晕倒（`unconcious()`）；巫师或 age < 16 的玩家自动设满 food/water 并移除条件
- 若 food > 0 且 water > 0，移除条件（return 0）

**EX**：无等效条件。食物/水归零后仅停止自然回复，没有警告文案，没有晕倒机制，玩家可无限期处于饥饿/口渴状态而不受任何惩罚。

**等效 LPC 源码**（`kungfu/condition/hunger.c`，全文已审计）。

### G3（有意差异，不做）：`receive_heal`/`receive_curing` 类型扩展

**LPC**：仅允许 `:qi` / `:jing`。

**EX**：`receive_heal/3` 和 `receive_curing/3` 额外允许 `:neili`。

**决策**：记为有意设计差异，EX 更 permissive，不影响 LPC 兼容性，不做更改。

## 3. 现有测试覆盖

| 测试文件 | 覆盖内容 |
|----------|----------|
| `test/kantele/character/vitals_test.exs` | damage/wound/regenerate/heal/curing/new() food/water 初始值 |
| `test/kantele/feature_damage_test.exs` | receive_damage/receive_wound/unconcious/heal_up 食物水扣减/早返回/旧存档兜底 |
| `test/kantele/character/commands/drink_command_test.exs` | 饮水逻辑 |
| `test/kantele/character/vitals_test.exs` | 食物/水初始值 |

**缺失**：无针对 `hunger` 条件的测试；无针对 `heal_up/1` 食物水扣减接入 regen 循环的集成测试。

## 4. 结论

| 项目 | 状态 |
|------|------|
| Vitals 数据结构 | ✅ 对齐 |
| damage/wound/heal/curing 核心逻辑 | ✅ 对齐 |
| max_food_capacity / max_water_capacity | ✅ 对齐 |
| eat / drink 命令 | ✅ 对齐 |
| unconcious / die / reincarnate | ✅ 对齐 |
| 食物/水心跳扣减接入 regen 循环 | ❌ **缺口 G1** |
| `hunger` 饥饿条件（警告 + 晕倒） | ❌ **缺口 G2** |
| receive_heal/curing 类型扩展 | ⚠️ G3 有意差异，不做 |

后续动作：见 `docs/lpc-ex-生命受伤饮食系统移植计划.zh-CN.md`。