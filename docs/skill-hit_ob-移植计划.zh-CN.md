# skill hit_ob 移植计划（LPC → EX）

> 状态入口：本文件 + `.workbuddy-ai/memory/MEMORY.md`。
> 判据：LPC `kungfu/skill/*.c` 中含 `hit_ob` 的技能共 **79** 个；EX 已实装
> **66** 个（批 57 +4、批 58 +4、批 59 +3），剩余 **13** 个因缺少引擎通道而阻塞。
> 禁止静默简化：每个剩余项都在 §2 写明 LPC 行号、阻塞原因与解锁所需改造。

## 1. 已完成

| 批次 | 技能 | 说明 |
|---|---|---|
| 首批 8 | baihua-cuoquan / bizhen-qingzhang / canhe-zhi / dabei-zhang / daojian? / … | 纯额外创伤族，见 `test/kantele/combat/skills_hit_ob_test.exs` |
| 后续 | gun / xiaoyao-jian / xuantie-jian / yipai-liangsan / pingshui 等 | 同上 |
| 中毒系 | 14 个 `hit_ob` + condition daemon | 见 `skills_poison_hit_ob_test.exs` |
| **57** | **huoyan-dao / huashan-jian / sun-finger / sanwu-shou** | 见 `skills_hit_ob_batch57_test.exs` |
| **58** | **kunlun-jian / yuxiao-jian / wudu-shenzhang / shenlong-baiwei** | 见 `skills_hit_ob_batch58_test.exs`；同时补 `Fighter.gender` / `Fighter.is_npc` / `Round.victim_jing_wound` |
| **59** | **leiming-bian / shenfeng-bian / shenmen-jian** | 见 `skills_hit_ob_batch59_test.exs`；同时补武器槽完整实例快照 + `Round.disarm` / `Combat.disarm/1` / `CombatEvent.apply_disarm/1` |

批 57 明细：

- `huoyan-dao`：`damage<150 || lvl<150` 门；`lvl + damage/10 > 对手 force/2 + con`
  时追加 `(damage-80)/3`；`shen < -lvl^3` 时伤害再叠 `random(lvl)`；文案二分。
- `huashan-jian`：九道门（damage / 三技能 300 级 / `random(2)` / neili 500 /
  三处 `mapped`）任一成立 → **整数返回 `damage/4`**（LPC `damage += foo`，即
  `plain_damage`，不是创伤）；过门后三路 `random(lvl/2)` 之和 > 对手 force 时
  自耗 60 内力并追加 `damage*4/5` 创伤。
- `sun-finger`：先抽穴位名（18 项，**即使随后被门拒绝也已消耗随机数**）→
  victim busy / damage<150 门 → 封招 2 轮、自耗 50、追加 `(damage-100)/3`，
  并按 `damage/4` 削对手内力（对手内力 ≤ `damage/4+50` 时清零）。
- `sanwu-shou`：neili<200 或技能<120 门；对手 `shen>0` 且 `random(2)` 命中时
  自耗 30、追加整份 `damage`；落空时 LPC `return 1` → `plain_damage: 1`。

批 58 明细：

- 引擎改造：`Fighter` 加 `:gender` / `:is_npc`；`Round` 加 `victim_jing_wound`；
  `hit_ob` extra 新增 `:victim_jing_wound`（`receive_wound("jing", n)`）；
  `CombatEvent.apply_hit/4` 落 `Vitals.wound(:jing, n)`，且「只有 jing 创伤、
  无气血伤害」时仍进入结算分支。
- `kunlun-jian`：五道门（damage 120 / lvl 160 / `random(2)` / neili 500 /
  mapped sword）→ `lvl/2 + random(lvl) > 对手 parry`；弹琴<200 走 `damage/2`
  气血创伤，否则走 `damage/2 + random(弹琴/2)` 精神创伤（自耗 80 / 60）。
- `yuxiao-jian`：同五道门 + `damage/6 > 对手 con` → `damage*2/3 +
  random(吹箫/2)` 精神创伤，自耗 60。
- `wudu-shenzhang`：neili 200 / 技能 120 门；对手非女性且 `random(2)` 命中 →
  整份 damage + 自耗 30；否则 `return 1` → `plain_damage: 1`。
- `shenlong-baiwei`：**仅 NPC**（`userp(me)` 取反）+ damage>=150 →
  `(damage-80)/2` 气血创伤，文案二分。

批 59 明细：

- 前置改造：`wield_command.ex` 的武器槽快照新增 `item_id` 与完整 `instance`
  （原先只有 name/skill_type/damage/prop/flag，卸兵刃会丢物品 id 与锻造属性）。
- 引擎：`Round.disarm` + `extra[:victim_disarm]` + `Combat.disarm/1`
  （清槽 + 扣 `Equip.unequip_state`）+ `CombatEvent.apply_disarm/1`
  （背包移除 + `Room.add_item` 投放；旧存档无 `instance` 时只清槽不删背包）。
- `leiming-bian`：技能>60 / neili>100 / 对手持械 / `random(10)>5`；str 对抗
  决定卸兵刃或对手自损 50，攻击方固定自耗 50；无条件 `return 1`。
- `shenfeng-bian`：进入即抽 `body_name`（12 项）；外层 `random(本技能)>60`；
  持械分支 `random(5)>2` + parry 对抗 → 卸兵刃 / 对手 -50 内力，均封招 1 轮；
  空手分支 parry 对抗 + `random(4)==0` → 封招 `random(whip/60+1)+1` 并追加
  无创伤伤害（枯荣禅功/2 + damage/2）。
- `shenmen-jian`：八道门（含 `max_neili/2` 与 `random(2)==1`）→ 封招 2 轮、
  `(damage-100)/4` 创伤、卸兵刃。

## 2. 剩余 13 个与阻塞原因

### 2.1 需要「hit_ob 内再次 do_attack」（7 个）

LPC 在命中回调里直接调 `COMBAT_D->do_attack(me, victim, 0, 0)` 追加多段攻击，
并临时改 `apply/attack`、`apply/damage`、`start_busy`、`is_attacking` 防递归。
EX 的 `hit_ob` 在 `Engine.damage_calc` 内同步执行，重入 `do_attack` 需要：
跨进程二次结算、临时 apply 叠加/回滚、递归深度保护。

| 技能 | LPC 行为 |
|---|---|
| `liumai-shenjian` | `attack_time = lvl/50`（玩家，上限 6）/ `lvl/25`（NPC），`neili -= attack_time*50`，循环 `do_attack` |
| `six-finger` | 同族，`start_busy(2 + random(attack_time))` |
| `rulai-zhang` | 固定 4 段 `do_attack(me, victim, 0, 20)`，`start_busy(1+random(3))`，自耗 200 |
| `liuyang-zhang` | 逍遥/灵鹫门派门，`n = 1 + (random(zm)>100)`，`do_attack` n 次，临时加 `apply/damage`、`apply/attack` |
| `zhemei-shou` | 同上，判定源换成 `random(ly)` |
| `xuedao-dafa` | 按 `(max_qi-qi)/max_qi` 比例算临时攻/伤，`do_attack(..., weapon, 10/30)` |
| `yuenv-jian` | `attack_time = lvl/40`（上限 7），峨嵋派 `count = lvl/10` 临时攻/伤，循环内可 `victim->start_busy(1)` |

### 2.2 需要「卸下对手兵刃」（3 个）—— ✅ 批 59 已闭合

批 59 先补齐了前置能力：`wield` 的武器槽快照新增 `item_id` 与完整 `instance`
（锻造自定义名/描述/属性随之保留），并新增 `Combat.disarm/1`（清槽 + 扣武器
`apply/*` 加成）、`Round.disarm` / `extra[:victim_disarm]`、
`CombatEvent.apply_disarm/1`（背包移除 + `Room.add_item` 投放）。

| 技能 | LPC 行为 |
|---|---|
| `leiming-bian` | 技能>60 / neili>100 / 对手持械 / `random(10)>5`；str 对抗决定卸兵刃或对手自损 50 内力 |
| `shenfeng-bian` | 鞭法门 + `random(5)>2`；parry 对抗决定卸兵刃或对手 `receive_damage`；无兵刃分支另算 |
| `shenmen-jian` | `max_neili/2 < 对手 max_neili` 等七门；命中后 `start_busy(2)` + `(damage-100)/4` + 卸兵刃 |

### 2.3 需要「jing 创伤通道」（2 个）—— ✅ 批 58 已闭合

已新增 `Round.victim_jing_wound` + `hit_ob` extra `:victim_jing_wound`，
由 `CombatEvent.apply_hit/4` 落到 `Vitals.wound(:jing, n)`（削 `max_jing`，
与蛇毒的「当前 jing 削减」通道 `apply_victim_jing/2` 区分）。

| 技能 | LPC 行为 |
|---|---|
| `kunlun-jian` | `tanqin-jifa<200` → 扣 qi；否则 `damage/2 + random(tanqin/2)` 扣 **jing** |
| `yuxiao-jian` | `damage*2/3 + random(chuixiao-jifa/2)` 扣 **jing** |

### 2.4 需要「快照字段」（2 个）—— ✅ 批 58 已闭合

`Fighter` 新增 `:gender`（`meta.env["gender"]` / `meta.gender`）与
`:is_npc`（`match?(%NonPlayerMeta{}, meta)`）。

| 技能 | 缺什么 |
|---|---|
| `wudu-shenzhang` | `victim->query("gender")`（Fighter 无 `:gender`）；过门后追加整份 damage |
| `shenlong-baiwei` | `userp(me)` 门（Fighter 无 `:is_npc`）；**仅 NPC 生效** |

### 2.5 需要「临时状态 / buff 通道」（3 个）

| 技能 | 缺什么 |
|---|---|
| `daojian-guizhen` | `me->query_temp("daojian-guizhen/max_pfm")` —— perform `xue.ex` 里该 `set_temp` 仍是注释状态，需先落地 |
| `jinshe-jian` | 攻击方 `start_busy(1)` + 对手 `start_busy(1+random(lvl/20))`；无 temp，但需 attacker busy 回写 |
| `yuenv-jian` | `is_attacking` 防递归 temp（与 §2.1 同一改造） |

### 2.6 需要「condition daemon / 自伤」（3 个）

| 技能 | 缺什么 |
|---|---|
| `qufannao-zhi` | `apply_condition("hh_damage", …)` —— EX 无 `hh_damage` condition daemon；另读 `victim->query_temp("jinzhongzhao")`（EX 是 buff） |
| `qishang-quan` | 攻击方自伤 `receive_wound("qi")` / 自愈 `receive_heal` / `improve_craze`，三通道都无 |
| `jiechen-dao` | 仅 `set_temp("xiuluo", 1)`，且判定 `me->query("blade", 1)` 语义待考（疑为 `query_skill` 笔误） |

## 3. 建议批次顺序

1. ~~**批 58**：§2.3 + §2.4 → kunlun-jian、yuxiao-jian、wudu-shenzhang、shenlong-baiwei。~~ ✅
2. ~~**批 59**：§2.2 卸兵刃 → leiming-bian、shenfeng-bian、shenmen-jian。~~ ✅
3. **批 60**：§2.1 多段 `do_attack`（递归保护 + 临时 apply）→ 7 个。
4. **批 61**：§2.5 + §2.6 剩余 6 个。

## 4. 验证口径

- 定向：`mix test test/kantele/combat/skills_hit_ob_batchNN_test.exs`
- 回归：`mix test test/kantele/combat`（不得新增失败）
- 审计：`python tools/audit_doc_impl.py`（基线全 0，`dead_perform_grants: 2` 为预期）
