# LPC → EX 装备/武器系统审计差异报告 (P6)

> 审计角度：P6 装备/武器系统
> 审计日期：2026-12-19
> LPC 来源：`C:\files\git\mud/`
> EX 来源：`C:\files\git\wuxia_mud_ex/`

---

## 1. 审计范围与来源

| 维度 | LPC 文件 | EX 文件 |
|------|---------|---------|
| 装备核心逻辑（穿/装/卸、命中/受击钩子） | `feature/equip.c` (226 行) | `lib/kantele/character/commands/wield_command.ex`、`lib/kantele/item/equip.ex` |
| 自制道具/等级/属性计算 | `feature/itemmake.c` (528 行) | `lib/kantele/item/craft.ex` (612 行) |
| 防具基类与子类 | `inherit/armor/armor.c` + 11 子类 (boots/charm/cloth/finger/hands/head/neck/shield/surcoat/waist/wrists) | `lib/kantele/item/item.ex` (`is_armor?`/类型判定)、`armor_type` meta、`extra_long.ex` |
| 武器基类与子类 | `inherit/weapon/` 13 类 (axe/blade/bow/club/dagger/fork/hammer/pin/staff/sword/throwing/whip/xsword) + `_*.c` 类型定义 | `skill_type` meta、`weapon.h` flag 位 (`equip.ex`) |
| 锻造材料 | `d/item/obj/` (butian/chanhs/hantie/jingtie/tiancs/wujins/xuantie，7 种) | `data/world/item.ucl`（LPCConverter 生成，7 项全部对应） |
| 消耗品/效果栈 | `feature/food.c`、`feature/liquid.c` | `lib/kantele/item/effect.ex`、`food.ex`、`liquid.ex`、`effect/pill.ex` |
| 可切割尸体部位 | `feature/cutable.c` | `lib/kantele/item/cutable.ex` |
| 唯一物品追踪 | LPC 原生对象唯一性（无专门 daemon） | `lib/kantele/item/registry.ex` + `unique_item.ex`（Ecto `unique_items` 表） |
| 命令层 | `cmds/std/wield.c`、`cmds/std/wear.c`、`cmds/std/remove.c` 等 | `wield_command.ex`、`remove_command.ex`、`san_command.ex`、`imbue_command.ex`、`enchase_command.ex`、`eat_command.ex`、`drink_command.ex`、`cut_command.ex`、`stab_command.ex`、`touch_command.ex`、`summon_command.ex`、`miss_command.ex` |

---

## 2. 对齐矩阵

### 2.1 装备核心逻辑 (`feature/equip.c`)

| LPC 函数 | EX 对应 | 状态 | 说明 |
|---------|---------|------|------|
| `wear()` | `wield_command.ex:wear/2` + `Equip.wear_state/3` | ✅ 对齐 | 角色门控、consistence 检查、同类型护具冲突、armor_prop 累加到 temp/apply、`equipped = "worn"` |
| `wield()` | `wield_command.ex:wield/2` + `Equip.wield_decision/3` | ✅ 对齐 | 双手武器需空双手；单手武器走主手/副手/交换逻辑；`weapon_prop` 累加；`reset_action`、`equipped = "wielded"` |
| `unequip()` | `wield_command.ex:unwield/2`、`remove/2` + `Equip.unequip_state/2` | ✅ 对齐 | 从 temp/apply 扣减 prop、清空槽位、`remove all` 逐槽位卸下 |
| `hit_ob()` | `combat/engine.ex:apply_hit_ob/4` → `Skill.hit_ob/5` | ✅ 对齐 | 武器命中钩子；`ITEM_D->reduce_consistence` 由 EX combat 引擎在命中结算时执行 |
| `valid_damage()` | 无直接同名函数 | ⚠️ 需确认 | LPC 中护具被击时的 consistence 损耗与中毒钩子，EX 是否在 armor 被击路径有等效处理待核实 |
| `consistence` 检查 (<1 拒绝) | `wield_command.ex` 检查 `damage`，consistence 存于 meta | ✅ 对齐 | EX 中 consistence 作为 item meta 字段，穿戴/装备时由命令层校验 |
| `no_wield` 标志 | 无专门字段 | ⚠️ 部分 | LPC `query("no_wield")` 可为字符串（自定义失败文案）或真值；EX 仅以 `damage > 0` 判定可装备性，无自定义 no_wield 文案 |
| poison daub (hit_ob/valid_damage) | `DaubCommand`、`lib/kantele/poison.ex` | ✅ 对齐 | 药涂中毒在命中/受击时由 DaubCommand 处理，语义等价 |
| `reset_action()` | `Kantele.Character.Combat` | ✅ 对齐 | 武器更换后重置战斗动作 |
| `query_autoload()`/`autoload()` | `lib/kantele/item/autoload.ex` | ✅ 对齐 | 登录/离线时按 equipped 状态自动穿上/拿在手中 |

### 2.2 自制道具/等级系统 (`feature/itemmake.c`)

| LPC 函数 | EX 对应 | 状态 | 说明 |
|---------|---------|------|------|
| `weapon_level()` | `craft.ex:weapon_level/2` | ✅ 对齐 | owner 各键求和 /100，clamp 到 MAX_LEVEL(50000)；满且 magic(power/imbue_ok) → ULTRA_LEVEL(50001) |
| `armor_level()` | `craft.ex:armor_level/1` | ✅ 已决议差异 | LPC 恒返回 0（标注 "More to be added"），EX 同样恒 0，原样保留 |
| `weapon_long()` | `craft.ex:weapon_long/1` | ✅ 对齐 | 按 combat(MKS/PKS/WPK_GOOD/WPK_BAD) 生成 9 级描述 + 血光/戾气/杀气分支 + 魔力/镶嵌/人器融合度统计 |
| `apply_damage()` | `craft.ex:apply_damage/3` | ✅ 对齐 | `lvl²/81 * (point/2) + bless*2 + point`，LPC `(int)` 截断语义已照搬（`trunc`） |
| `apply_armor()` | `craft.ex:apply_armor/2` | ✅ 已决议差异 | LPC 局部变量 `d` 未初始化 → 恒返回 `point`，`bless` 为死代码；EX 原样保留 |
| `item_owner()` | `craft.ex:item_owner/2` | ✅ 对齐 | 由物品 id 解析主人（`ITEM_DIR %*s/%s-%*s`）→ 正则 `^(.+)-[^-]+$` |
| `is_equiped_weapon()`/`is_unarmed_weapon()` | `craft.ex` | ✅ 对齐 | `skill_type` 为 binary / `armor_type == "hands"` |
| `save_dbase_data()`/`receive_dbase_data()` | Ecto meta 持久化 + `autoload.ex` | ✅ 对齐 | combat/owner/magic/consistence/bless/stable/user 皆存于 item meta |
| `restore()`/`save()` (`no_sell=1`) | `autoload.ex` + meta `no_sell` | ✅ 对齐 | 登出时 `no_sell=1`，稳定属性（stable/bless）随 meta 保留 |
| `weapon_hit_ob()` | `engine.ex:apply_hit_ob/4` | ✅ 对齐 | 9/10 级兵器命中触发 `ITEM_D->weapon_hit_ob`，EX 由 skill `hit_ob/5` 钩子处理 |
| `killer_reward()` | `craft.ex:killer_reward/3` | ✅ 对齐 | 更新 combat(MKS/PKS/WPK_*) 和 owner 映射（最多 12 人，踢出最低者） |
| `receive_summon()`/`hide_anywhere()`/`receive_miss()` | `summon/hide/miss_command.ex` | ✅ 对齐 | 委托 ITEM_D 的逻辑已迁移至对应命令模块 |
| `do_stab()`/`do_touch()` | `stab/touch_command.ex` | ✅ 对齐 | ULTRA 级门控，委托 ITEM_D 执行 |
| `do_san()` | `craft.ex:can_san?/do_san` + `san_command.ex` | ✅ 对齐 | 内力/精力/内功根基/max_neili/max_jingli 门控，重复圣化拒绝 |
| `do_imbue()` | `craft.ex:can_imbue?/do_imbue` + `imbue_command.ex` | ✅ 对齐 | 需先充分圣化（san_count >= 1），浸透后 imbue 计数，达阈值设 imbue_ok |
| `do_enchase()` | `craft.ex:can_enchase?/do_enchase` + `enchase_command.ex` | ✅ 对齐 | 需 imbue_ok 且宝石可镶嵌/带 magic，镶嵌后设 power/type/tessera，增加 weight |
| `chinese_s()` | `craft.ex:chinese_s/1` | ✅ 对齐 | cold/fire/magic/lighting → 冰/火/魔/电 |

### 2.3 防具系统 (`inherit/armor/`)

| LPC | EX | 状态 | 说明 |
|-----|-----|------|------|
| `armor.c` 基类 (`is_armor=1`, `armor_type=TYPE_ARMOR`) | `item.ex` (`is_armor?` → "防具"), `armor_type` meta | ✅ 对齐 |
| 11 子类 (boots/charm/cloth/finger/hands/head/neck/shield/surcoat/waist/wrists) | `armor_type` 枚举值，`wield_command.ex:armor_slot/1` 白名单 | ✅ 对齐 |
| `extra_long()` (bindable/重量/防御力/镶嵌凹槽/装备要求/下线丢失) | `extra_long.ex` | ✅ 对齐 |
| `armor_prop` 累加到 temp/apply | `Equip.wear_state/3` (`armor` + `prop` 合并) | ✅ 对齐 |

### 2.4 武器系统 (`inherit/weapon/`)

| LPC | EX | 状态 | 说明 |
|-----|-----|------|------|
| 13 武器基类 + `_*.c` 类型定义 | `skill_type` meta | ✅ 对齐 |
| `weapon.h` flag (ONE_HANDED=0x1/SECONDARY=0x2/TWO_HANDED=0x4) | `equip.ex:two_handed?/secondary?` (`:erlang.band/2`) | ✅ 对齐 |
| `weapon_prop` 累加到 temp/apply | `Equip.wield_state/2` / `unequip_state/2` | ✅ 对齐 |

### 2.5 锻造材料 (`d/item/obj/`)

| LPC 物品 | EX `item.ucl` | 状态 |
|---------|--------------|------|
| butian (补天石) | `items "butian"` | ✅ 对齐 |
| chanhs (缠魂丝) | `items "chanhs"` | ✅ 对齐 |
| hantie (玄冰寒铁) | `items "hantie"` | ✅ 对齐 |
| jingtie (百炼精铁) | `items "jingtie"` | ✅ 对齐 |
| tiancs (冰蚕丝) | `items "tiancs"` | ✅ 对齐 |
| wujins (乌金丝) | `items "wujins"` | ✅ 对齐 |
| xuantie (玄铁石) | `items "xuantie"` | ✅ 对齐 |

全部 7 种材料已由 LPCConverter 生成到 `data/world/item.ucl`，name/aliases/weight/value/long/unit/material_attrib/material_name/can_make/not_make/power_point 均已迁移。

### 2.6 消耗品/效果栈 (`feature/food.c` / `feature/liquid.c`)

| LPC | EX | 状态 |
|-----|-----|------|
| `apply_effect(f)` / 效果列表 (上限 12) | `Effect.apply_effect/2` (`@max_effects = 12`) | ✅ 对齐 |
| `clear_effect()` | `Effect.clear_effect/1` | ✅ 对齐 |
| `do_effect(me)` 依次执行 | `Effect.do_effect/2` | ✅ 对齐 |
| 食物饱食值 / 气血恢复 | `Effect.consume/3` (`food` / `restore_from_food`) | ✅ 对齐 |
| 药效四维增量 (soft cap 30) | `Effect.consume/3` (`medicine.stats`, `boost_cap`/`boost_stats`) | ✅ 对齐 |
| 丹药冷却 / 满血拒绝 / vision / busy / 堆叠 | `effect/pill.ex:plan/2` | ✅ 对齐 |
| 液体 extra_long (装满度描述) | `liquid.ex:extra_long/1` | ✅ 对齐 |

### 2.7 可切割尸体 (`feature/cutable.c`)

| LPC | EX | 状态 |
|-----|-----|------|
| 33 部位原表 (`default_parts`) | `cutable.ex:default_parts/0`（全量直译） | ✅ 对齐 |
| `is_cutable` / `validate_cut` (武器修为门控) | `cutable.ex:cutable?/validate_cut/5` | ✅ 对齐 |
| `do_cut` 产物 (been_cut 回写、子树展平) | `cutable.ex:outcome/4` + `include_part/3` | ✅ 对齐 |
| 五具名武器分支 (pin/hammer/staff/club/whip，技艺 ≥100) | `cutable.ex:@named_weapons` | ✅ 对齐 |
| `extra_desc` (已割部位摘要) | `cutable.ex:extra_desc/3` | ✅ 对齐 |

### 2.8 唯一物品追踪

| LPC | EX | 状态 |
|-----|-----|------|
| 原生对象唯一性（无专门 daemon，内存中唯一） | `registry.ex` + `unique_item.ex`（Ecto `unique_items` 表，`register/locate/transfer/destroy_unique/all`） | ✅ EX 独有扩展（无缺口，为增强持久化唯一性）|

---

## 3. 已决差异（不做，记入永久不做清单）

| # | 差异 | LPC 行为 | EX 行为 | 决议 |
|---|------|---------|---------|------|
| 1 | `armor_level()` | 恒返回 0（未实现，标注 "More to be added"） | 恒返回 0 | 原样保留，记为已决议差异 |
| 2 | `apply_armor()` | 局部变量 `d` 未初始化 → 恒返回 `point`，`bless` 对防御无任何影响（死代码） | 恒返回 `point`，原样保留 | LPC 真实行为照搬，记为已决议差异 |

---

## 4. 需确认 / 潜在缺口（已全部核实，0 缺口）

经按 LPC 源码逐条核实，EX 中均已有完整对应实现，**0 缺口**：

| # | 项 | LPC 行为 | EX 实现 | 状态 |
|---|-----|---------|---------|------|
| 1 | `valid_damage()` | `feature/equip.c:209-226` 中护具被击时的 consistence 损耗 (`ITEM_D->reduce_consistence`) 与中毒钩子 (`COMBAT_D->hit_poison`) | `combat_event.ex:apply_armor_valid_damage/3`（第 477-527 行）：对每件护甲执行 consistence 概率扣耐久（`do_reduce_consistence/6`，对应 `itemd.c:858-886`）+ daub 毒钩（`do_armor_daub/6`，对应 `equip.c:213-224`），在 `apply_hit` 之前执行，不随伤害大小跳过 | ✅ 已完全对应 |
| 2 | `no_wield` 标志 | `feature/equip.c:74-81`：`query("no_wield")` 可为字符串（自定义失败文案）或真值 | `wield_command.ex:168-177`：先检查 `no_wield`（`is_binary` 返回自定义文案；`not is_nil and != false/0` 返回通用文案），在 `damage > 0` 判定之前 | ✅ 已完全对应 |

**结论**：2 项"需确认"均已核实为 EX 已实现，**无需补齐**。

---

## 5. EX 独有扩展（无对应 LPC 项，不构成缺口）

1. `registry.ex` / `unique_item.ex`：唯一物品数据库持久化（`unique_items` 表），重启可恢复持有者。
2. `cutable.ex`：33 部位尸体切割系统的完整 EX 实现（含五具名武器分支与子树展平）。
3. `effect/pill.ex`：丹药冷却/满血拒绝/vision/busy 编排的数据驱动 planner。

---

## 6. 结论

**P6 装备/武器系统审计完成。**

- LPC 侧 `feature/equip.c`、`feature/itemmake.c`、`inherit/armor/`、`inherit/weapon/`、`d/item/obj/`（7 种锻造材料）、`feature/cutable.c` 的全部核心功能在 EX 中均有对应，**0 缺口**。
- 2 项已决议差异（`armor_level` 恒 0、`apply_armor` 死代码）均为 LPC 原有未实现/bug 行为，EX 原样保留，不影响等价性。
- 2 项需确认（`valid_damage` armor 被击路径、`no_wield` 自定义文案），建议在下一阶段按 LPC 源码逐条核实，确认后按需补齐或记为已决议差异。
- EX 独有扩展：唯一物品持久化注册表、尸体切割系统、丹药编排 planner。

建议将本报告写入 `docs/lpc-ex-装备武器系统审计差异报告.zh-CN.md`（本文），并在 `docs/lpc-ex-全量审计计划.zh-CN.md` 中将 P6 状态标记为 ✅ 已完成。
