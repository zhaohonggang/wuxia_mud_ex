# LPC → EX 生命/受伤/饮食系统移植计划（P9）

> 对应审计报告：`docs/lpc-ex-生命受伤饮食系统审计差异.zh-CN.md`
> 项目铁律：ex 内容 ≥ lpc，零信息丢失，严禁简化。

## 1. 任务清单

| ID | 任务 | 优先级 | 验收标准 | 状态 |
|----|------|--------|----------|------|
| T1 | 将 `Feature.Damage.heal_up/1` 的食物/水扣减逻辑接入 `CombatEvent.regen/2` 循环 | P0 | 每 regen 周期扣 food/water 各 1；food/water < 1 时停止自然回复；旧存档兜底不崩溃 | ✅ 已完成 |
| T2 | 实现 `Kantele.Condition.Hunger` 条件 daemon（对应 LPC `kungfu/condition/hunger.c`） | P0 | duration 4/7 发出饥饿/口渴警告；duration >= 13 触发 unconcious；巫师/age<16 自动进食饮水；food>0 且 water>0 时移除条件 | ✅ 已完成 |
| T3 | 在 `CombatEvent.regen/2` 中，food/water 达到 0 时给玩家施加 hunger 条件；均 > 0 时移除 | P0 | 仅对玩家（is_player?）生效；NPC 不受饥饿影响 | ✅ 已完成 |
| T4 | 添加测试：`test/kantele/condition/hunger_test.exs` | P0 | 覆盖 duration 4/7/13 分档；food/water 恢复后条件移除；非玩家不施加 | ✅ 已完成 |
| T5 | 添加测试：`test/kantele/feature_damage_test.exs` 补充 heal_up 食物水扣减 + 接入 regen 的集成断言 | P0 | 确认 heal_up/1 被 regen 循环调用，food/water 确实递减 | ✅ 已完成 |
| T6 | `eat` / `drink` 支持 `in <容器>` 语法（LPC `cmds/std/eat.c` / `drink.c`） | P1 | 从背包/房间容器取物后走原消费流程；`eat_command.ex` / `drink_command.ex` 拆分 `" in "` | ✅ 已完成（2026-12-21） |
| T7 | `only_do_effect` 天赋仙丹 `do_effect`（LPC `clone/fam/gift/*.c`）+ `eat` 放宽 only_do_effect 入口 | P1 | 见 `docs/lpc-ex-丹药天赋系统移植计划.zh-CN.md`（G1–G5） | ✅ 已完成（2026-12-21） |
| T8 | `food_remaining` 叠口消耗（LPC `eat.c` stackable）、`drink` 的 `can_drink` 分支、`kao`/`broil`（LPC `meat.h` 生肉烤熟） | P1 | 逐项对齐 LPC 文案与分支 | ✅ 已完成 |

## 2. 实现细节

### T1：食物/水扣减接入 regen 循环

**修改文件**：`lib/kantele/character/events/combat_event.ex`（`regen/2`，line 2576）

当前：
```elixir
def regen(conn, _event) do
  character = conn.character
  vitals = character.meta.vitals
  fighting? = Combat.fighting?(character.meta.combat)

  vitals = Vitals.regenerate(vitals, character.meta.stats, fighting?)
  ...
```

改为：在 `Vitals.regenerate/3` 之前或之后，调用 `Feature.Damage.heal_up/1` 的食物水扣减部分。由于 `heal_up/1` 是完整周期（含自然回复），与 `Vitals.regenerate/3` 公式不同，建议：

- 方案 A（推荐）：`regen/2` 先调用 `Feature.Damage.heal_up/1` 处理食物水扣减 + 守卫 + 精力修为，再调用 `Vitals.regenerate/3` 处理 qi/jing/neili 自然回复和 max 回升。两者取并集效果，以 `heal_up/1` 的结果为准（其公式更贴近 LPC）。
- 方案 B：将 `heal_up/1` 中的食物水扣减、守卫消耗、jingli 回复提取为独立纯函数，在 `regen/2` 中调用。

考虑到 `heal_up/1` 已有完整测试且公式与 LPC 一致，采用 **方案 A**：在 `regen/2` 中调用 `Feature.Damage.heal_up/1`，其返回的 vitals 再交给 `Vitals.regenerate/3` 做二次回复（或直接以 `heal_up/1` 结果为准，跳过 `Vitals.regenerate/3` 的重叠部分）。

需要兼容 `heal_up/1` 的 `{:ok, character}` 返回值和 `Vitals.regenerate/3` 的 vitals 返回值。

### T2：`Kantele.Condition.Hunger` 条件 daemon

**新建文件**：`lib/kantele/condition/hunger.ex`

参考模式：`lib/kantele/drunk.ex`（condition daemon 实现范式：`daemon/1`、`update_condition/1`、`do_effect/3`）。

LPC 语义映射：
- `update_condition(info)`：duration 递增，不自行到期（始终返回 `{:continue, ...}`）；条件由外部（T3）在 food/water 恢复时移除
- `do_effect(state, _cnd, _para)`：
  - 如果 food > 0 且 water > 0：返回 `{:ok, state}`（条件将由 T3 清除）
  - duration == 4：发出轻度饥饿/口渴警告（`{:tell, _}` 给本人，`{:vision, _}` 给房间，视 food/water 哪个为 0 分不同文案）
  - duration == 7：发出重度警告
  - duration >= 13：若玩家是巫师或 age < 16，自动设满 food/water 并 duration 归零；否则 `state.condition_unconcious = true` 触发昏厥

文案（逐字对齐 LPC `kungfu/condition/hunger.c`）：
- duration 4，food <= 0 且 water <= 0：「你饿得头晕眼花，渴得喉咙冒烟，看来要赶快找点吃喝的东西了。\n」
- duration 4，仅 food <= 0：「你饿得头晕眼花，看来要赶快找点吃的了。\n」
- duration 4，仅 water <= 0：「你渴得喉咙冒烟，看来要赶快喝点什么了。\n」
- duration 7，food <= 0 且 water <= 0：「你又饥又渴，觉得自己快要死了。\n」
- duration 7，仅 food <= 0：「你饿得快死了。\n」
- duration 7，仅 water <= 0：「你渴得要虚脱了。\n」
- duration >= 13，食/水昏厥：「你又饥又渴，终于晕了过去。\n」/「你饿得晕了过去。\n」/「你渴得晕了过去。\n」

### T3：饥饿条件施加与移除

**修改文件**：`lib/kantele/character/events/combat_event.ex`（`regen/2`）

在 `regen/2` 中：
- 若 `is_player?(character)` 且 (food <= 0 或 water <= 0)：调用 `ConditionEvent.grant(conn, "hunger", %{duration: N})`，N 从 `character.meta.temp["hunger/duration"]` 读取并递增
- 若 `is_player?(character)` 且 food > 0 且 water > 0：调用 `ConditionEvent.clear_named(conn, "hunger")`，并将 `meta.temp["hunger/duration"]` 重置为 0
- NPC：不施加 hunger 条件（LPC `!interactive(me)` 等价）

### T4：测试

新建 `test/kantele/condition/hunger_test.exs`：
- duration 4：food <= 0 → 产生饥饿警告文案
- duration 4：water <= 0 → 产生口渴警告文案
- duration 7：产生强烈饥饿/口渴警告
- duration >= 13：非巫师/非未成年 → `condition_unconcious` 为 true
- duration >= 13：巫师 → food/water 设满，duration 归零
- food > 0 且 water > 0 → 条件不应持续（由 T3 外部移除，此处测试 daemon 本身不因 food/water 恢复而过期）

补充 `test/kantele/feature_damage_test.exs`：确认 `heal_up/1` 被 regen 调用时 food/water 递减。

## 3. 注册表变更

**修改文件**：`lib/kantele/character/condition_registry.ex`

在 `@daemons` 图中添加：
```elixir
"hunger" => Kantele.Condition.Hunger,
```

## 4. 验收标准（全部通过后方可标记完成）

1. `mix compile` 无错误
2. `mix format --check-formatted` 通过
3. `mix credo --all --format=oneline` 无新增警告
4. `test/kantele/condition/hunger_test.exs` 全绿
5. `test/kantele/feature_damage_test.exs` 全绿（无新增失败）
6. `test/kantele/character/vitals_test.exs` 全绿（无新增失败）
7. 相邻测试（drink_command_test 等）无新增失败
8. 定向运行 `mix test test/kantele/condition/hunger_test.exs test/kantele/feature_damage_test.exs` 0 failures

## 5. 已决议差异（不做）

| 差异 | 说明 |
|------|------|
| G3 | `receive_heal`/`receive_curing` 允许 `:neili`（EX 扩展，LPC 仅 `:qi`/`:jing`），记为有意差异，不做 |
