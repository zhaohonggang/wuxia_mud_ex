# skill hit_ob 移植计划（LPC → EX）

> 状态入口：本文件 + `.workbuddy-ai/memory/MEMORY.md`。
> 判据：LPC `kungfu/skill/*.c` 中含 `hit_ob` 字样的文件有 **79** 个，但其中
> `jiechen-dao` / `qufannao-zhi` 的 `hit_ob` 整段位于 `/* … */` 注释块内，是
> **死代码**；实际活跃 `hit_ob` 共 **77** 个。EX 已实装 **77** 个（批 57 +4、
> 批 58 +4、批 59 +3、批 60 +7、批 61 +4），**活跃 hit_ob 已 100% 覆盖**。
> 禁止静默简化：每个历史阻塞项都在 §2 保留 LPC 行号、阻塞原因与解锁改造记录。
> 批 60 收尾脚本重扫发现 §2 此前漏记的 `jiasha-fumogong`（§2.9）；批 61
> 又用「剥掉 C 注释后再扫」的口径纠正了 79 → 77（§2.10）。

## 1. 已完成

| 批次 | 技能 | 说明 |
|---|---|---|
| 首批 8 | baihua-cuoquan / bizhen-qingzhang / canhe-zhi / dabei-zhang / daojian? / … | 纯额外创伤族，见 `test/kantele/combat/skills_hit_ob_test.exs` |
| 后续 | gun / xiaoyao-jian / xuantie-jian / yipai-liangsan / pingshui 等 | 同上 |
| 中毒系 | 14 个 `hit_ob` + condition daemon | 见 `skills_poison_hit_ob_test.exs` |
| **57** | **huoyan-dao / huashan-jian / sun-finger / sanwu-shou** | 见 `skills_hit_ob_batch57_test.exs` |
| **58** | **kunlun-jian / yuxiao-jian / wudu-shenzhang / shenlong-baiwei** | 见 `skills_hit_ob_batch58_test.exs`；同时补 `Fighter.gender` / `Fighter.is_npc` / `Round.victim_jing_wound` |
| **59** | **leiming-bian / shenfeng-bian / shenmen-jian** | 见 `skills_hit_ob_batch59_test.exs`；同时补武器槽完整实例快照 + `Round.disarm` / `Combat.disarm/1` / `CombatEvent.apply_disarm/1` |
| **60** | **liumai-shenjian / six-finger / rulai-zhang / liuyang-zhang / zhemei-shou / xuedao-dafa / yuenv-jian** | 见 `skills_hit_ob_batch60_test.exs`；同时补 `Round.extra_attacks` / `Fighter.is_attacking`+`action_flag`+气血+`raw_skills` / `CombatEvent` 逐轮重放与 `busy` 回写 |
| **61** | **daojian-guizhen / jiasha-fumogong / jinshe-jian / qishang-quan** | 见 `skills_hit_ob_batch61_test.exs`；同时补 `Fighter.prepared`/`handing`/`temp`/`alignment` 与 `attacker_busy`/`attacker_wound`/`attacker_heal`/`attacker_craze`/`attacker_msg` 通道 |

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

批 60 明细：

- 引擎通道：`Round.extra_attacks`（每项 `count/attack/damage/busy/neili/victim_busy`）
  由 `hit_ob` extra 的 `:extra_attacks` 提供；`CombatEvent.settle_round/5` 在首轮
  结算后逐轮重放，每轮重算 `Fighter.from_character/1`（对应 LPC `do_attack`
  同步落地后下一轮看到已更新防守方），带 `is_attacking` 防递归与深度上限 2；
  攻击方 `start_busy` / 内力自耗经 `combat/attacker-cost` 回传（新增 `busy` 键）。
  `Fighter` 新增 `:is_attacking` / `:action_flag` / `:qi` / `:eff_qi` / `:max_qi` /
  `:raw_skills`；`Skill.raw_skill_of/2` 供「基本技能原始等级」门使用。
- `liumai-shenjian` / `six-finger`：`attack_time = liumai/50`（玩家，上限 6）或
  `/25`（NPC），自耗 `attack_time*50`，玩家 `start_busy(1+|2+random(attack_time))`；
  溅血分支 `damage/5 > 对手 dex && damage>150` → `(damage-80)/2` 创伤 + 二分文案；
  两分支可同时成立。`six-finger` 读 **liumai-shenjian** 等级（LPC copy-paste，照抄）。
- `rulai-zhang`：C 短路门序（busy 不消耗 `random(2)`）→ `start_busy(1+random(3))`、
  自耗 200、固定 4 段；`damage/6 > 对手 con` 时再耗 80 + `(damage-120)/2` 创伤。
- `liuyang-zhang` / `zhemei-shou`：逍遥/灵鹫门派门 + `random(2)` + `neili>200` +
  非 `is_attacking`；`n = 1 + (random(对方技能)>100)`，北冥/八荒映射加
  `apply/damage=(bm+bh)/10`、凌波映射加 `apply/attack=lb/5`。
- `xuedao-dafa`：`att/dam` 两个 random **在门之前求值**；`random(4)==1 &&
  att_p>20 && dam_p>10 && !is_attacking` → 临时攻/伤加成 + 追加 1 击。
- `yuenv-jian`：`attack_time=lvl/40`（上限 7）、峨嵋 `count=lvl/10`、每轮前
  `!victim->is_busy() && random(2)` → 对手忙 1 轮。**LPC 收尾
  `add_temp("apply/attack", count)`（应为 `-count`）会永久累积攻击加成，
  本引擎按本意回滚，属有意不复现的 LPC 缺陷（见 §2.8）。**

批 61 明细：

- 引擎通道：`Round` 新增 `attacker_busy` / `attacker_wound` / `attacker_heal` /
  `attacker_craze` / `attacker_msg`，经 `combat/attacker-cost` 回传攻击方进程；
  `Fighter` 新增 `:prepared` / `:handing` / `:secondary_weapon_name` / `:temp` /
  `:alignment`；`combat/perform-feedback` 支持 `temp_updates`（供绝招写临时标记）。
- `daojian-guizhen`：`damage<150` / `damage/4<对手 int` / 缺
  `query_temp("daojian-guizhen/max_pfm")` 三道门；过门追加 `(damage-80)/2` 创伤 +
  二分文案。标记由 xue.ex 命中时经 feedback 写下、1 秒后清除；9 击折叠伤害
  本身仍不走 hit_ob（perform 管线差异）。
- `jiasha-fumogong`：七道门（含 `query_skill_prepared("unarmed")`，**不是**
  `query_skill_prepare()` 组合键）；过门自耗 30 + `(damage-100)/4` 创伤。
- `jinshe-jian`：源码里 arity-3 的 9 连击版本整段在 `/* … */` 内，是死代码；
  活跃 arity-2 版本要求手持 throwing 金蛇锥且 `jinshe-zhui>=100`，`random(10)==1`
  令双方忙乱，`random(6)==1` 追加 `(lvl2-80)/2` 创伤，固定自耗 50。
- `qishang-quan`：`damage<150` 门 + `random(3)==1`；反噬分支按人格
  （光明磊落 5000 / 心狠手辣 4000 / 国士无双 6000）`improve_craze` 并自伤
  `lvl*8000/max_neili` + `tell_object` 私有文案；否则自愈 `random(lvl/3)`。

## 2. 历史阻塞项（均已闭合）

### 2.1 需要「hit_ob 内再次 do_attack」（7 个）—— ✅ 批 60 已闭合

LPC 在命中回调里直接调 `COMBAT_D->do_attack(me, victim, 0, 0)` 追加多段攻击，
并临时改 `apply/attack`、`apply/damage`、`start_busy`、`is_attacking` 防递归。
批 60 已补：逐轮重放结算、临时 apply 叠加、递归深度保护。
`action_flag` 已由 §2.7 的 `AttackPlan` 在 `fight()` 第二击设置，
liumai / six-finger / rulai-zhang 的追加分支门已开（实战生效）。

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

### 2.5 需要「临时状态 / buff 通道」（2 个）—— ✅ 批 61 已闭合

| 技能 | 缺什么 |
|---|---|
| `daojian-guizhen` | `me->query_temp("daojian-guizhen/max_pfm")` —— perform `xue.ex` 里该 `set_temp` 仍是注释状态，需先落地 |
| `jinshe-jian` | 攻击方 `start_busy(1)` + 对手 `start_busy(1+random(lvl/20))`；批 60 已补 attacker busy 回写与 victim busy affect，本批可直接实装 |

`yuenv-jian` 的 `is_attacking` 防递归 temp 已随批 60 落地并闭合，不再列在这里。

### 2.6 需要「condition daemon / 自伤」（3 个）—— ✅ 批 61 已闭合（2 项为 LPC 死代码，见 §2.10）

| 技能 | 缺什么 |
|---|---|
| `qufannao-zhi` | `apply_condition("hh_damage", …)` —— EX 无 `hh_damage` condition daemon；另读 `victim->query_temp("jinzhongzhao")`（EX 是 buff） |
| `qishang-quan` | 攻击方自伤 `receive_wound("qi")` / 自愈 `receive_heal` / `improve_craze`，三通道都无 |
| `jiechen-dao` | 仅 `set_temp("xiuluo", 1)`，且判定 `me->query("blade", 1)` 语义待考（疑为 `query_skill` 笔误） |

### 2.7 ✅ 已落地：`action_flag` / `double_attack` / `guarding`（Task #1692）

新增纯函数模块 `Kantele.Combat.AttackPlan`，按 `combatd.c:1332-1400` 的**求值顺序**
复刻 `fight()`：

- `query_skill_prepare()` 组合键只取 `Stats.prepared/1` 中六种空手 usage
  （`finger/hand/cuff/claw/strike/unarmed`），D4 预备绝招键不参与；持械时
  武器 `skill_type` 优先，`pin` 归一为 `sword`，空手无组合为 `unarmed`。
  `Fighter.from_character/1` 的 `attack_skill` 也改走此口径，故 `prepare`
  双持首次真正影响出招技能（此前忽略组合）。
- `double_attack/0` 加入 `Skill` behaviour（默认 `false`）并给 LPC 恒返回 1
  的 14 个技能全部补上 `true`。外层门 `askill && random(dex) >= 8` 严格
  短路：无映射技能时不掷随机数，也不因双组合放行。
- 第二击前经 `combat/attacker-cost` 回写 `meta.temp["action_flag"]=1`，
  结算后回写 `0`；首击快照恒 `0`。三个批 60 技能（liumai / six-finger /
  rulai-zhang）的 `hit_ob` 追加分支因此自动生效，未把 `action_flag` 做成恒真。
- `guarding` 分支按 LPC 力量对抗 `str > random(victim.str*3/4)`：失败且未
  守卫时广播五条 `guard_msg` 之一并回写 `guarding=1`，已守卫则直接 return；
  防守方忙/非活物走 `TYPE_QUICK` 强攻并清 `guarding=0`。

决策放在防守方进程的 `CombatEvent.incoming/2`：这里能实时读到
`victim->is_busy()/query_str()/living(victim)`，等价于 LPC 的单进程读取；
攻击方 temp 由既有跨进程事件回写。定向测试见 `attack_plan_test.exs`（18 项）。

`kuihua-mogong` 的 force 路径 `hit_ob` 原按「action_flag 已置」近似、只还原文案；
现已在 #1692 落地后补齐（批 62）：空手 `finger_name[random(6)]` 在七道门判定
**之前**取（LPC 求值顺序），门全过后回传 `attacker_neili=attack_time*30`、
`extra_attacks=%{count: attack_time, busy: 1+random(attack_time)}` 与
`plain_damage=1`（LPC `return 1`）。`attack_time=min(skill/40, 9)`；
`hit_msg` 去重标记从 attacker.temp 读（LPC 全库无写入点）。定向测试见
`skills_hit_ob_test.exs` 的 5 项 kuihua 用例。

### 2.8 有意不复现的 LPC 缺陷

- `yuenv-jian.c:215` 收尾写 `me->add_temp("apply/attack", count)`（应为
  `-count`），照抄会让攻击方 `apply/attack` 永久累积。本引擎按本意回滚。
- `combatd.c:1004` / `:1156` 的 `interrupt_me`（Task #1693）—— ✅ 已落地。
  `mudcore/inherit/action.c:60` 在 `who != this_object()` 分支是**先把 `busy=0`
  再 return**，因此 1004（`who=me`）净效果为清忙；1156（`who=target`）在默认
  整数 `interrupt=0` 下恢复原 busy，为 no-op。`CombatEvent.apply_hit/4` 现按
  `damage > 0 && victim->is_busy()` 调 `Combat.interrupt/1`；定向测试见
  `flow_test.exs`「命中忙乱目标时按 LPC interrupt_me 清 busy」。

### 2.9 审计新发现：`jiasha-fumogong`（Task #1694）—— ✅ 批 61 已闭合

`kungfu/skill/jiasha-fumogong.c:154` 的 `hit_ob` 此前未进入本清单（批 60
收尾脚本重扫 LPC 79 个文件与 EX 73 个 `def hit_ob/5` 后补记）：

- 门：`damage<150` / `lvl<180` / `neili<300` / 持主手或副手兵器 /
  `mapped force != "yijinjing"` / `query_skill_prepared("unarmed") != "jiasha-fumogong"`；
- 过门：自耗 30 内力、`victim->receive_wound("qi", (damage-100)/4)`、返回浑厚内力文案。

`query_skill_prepared("unarmed")` 与 §2.7 的 `query_skill_prepare()`（组合键）
**不是同一张表**：前者是 `Stats.prepared_perform/2` 已建模的「某用法预备的绝招」，
只需把 prepared 表带进 `Fighter` 快照即可实装，不受 §2.7 阻塞。

### 2.10 统计口径纠正：79 → 77 个活跃 `hit_ob`

批 61 用「先剥掉 `/* … */` 与 `//` 注释、再扫 `hit_ob`」的口径重跑全量对比：

| 口径 | 数量 | 说明 |
|---|---|---|
| 文件里出现 `hit_ob` 字样 | 79 | 历次计划采用的旧口径（含注释块） |
| 剥注释后仍有活跃 `hit_ob` | **77** | 真实需要移植的集合 |
| EX 已实装 `def hit_ob/5` | **77** | 与活跃集合完全相等，0 缺项 |

两处死代码（`jiechen-dao.c:121-127`、`qufannao-zhi.c:147-158`）整段被
`/* … */` 包住，LPC 运行时不会编译进对象，**不需要也不应该移植**：
`jiechen-dao` 的 `set_temp("xiuluo", 1)`、`qufannao-zhi` 的
`hh_damage` condition 都不存在可观测行为。此前 §2.6 把它们列为阻塞项属口径错误。

另：`jinshe-jian.c:109-179` 的 arity-3 九连击 `hit_ob` 也在 `/* … */` 内，
活跃的是 183 行起的 arity-2 金蛇锥版本；批 61 只移植活跃版本。

## 3. 建议批次顺序

1. ~~**批 58**：§2.3 + §2.4 → kunlun-jian、yuxiao-jian、wudu-shenzhang、shenlong-baiwei。~~ ✅
2. ~~**批 59**：§2.2 卸兵刃 → leiming-bian、shenfeng-bian、shenmen-jian。~~ ✅
3. ~~**批 60**：§2.1 多段 `do_attack`（递归保护 + 临时 apply）→ 7 个。~~ ✅
4. ~~**批 61**：§2.5 + §2.6 + §2.9 → 4 个活跃项；另纠正 §2.10 统计口径。~~ ✅
5. ~~**引擎批**：§2.7 `action_flag` / `double_attack` / `guarding`（三个已实装技能
   的最后一道门）。~~    ✅ 已落地；§2.8 `interrupt_me`（Task #1693）亦已落地。
6. ~~**批 62**：kuihua-mogong force 路径 `hit_ob` 最后近似收口。~~ ✅
   **hit_ob 覆盖、两项引擎缺口与 kuihua 多段近似均已完成，无遗留项。**

## 4. 验证口径

- 定向：`mix test test/kantele/combat/skills_hit_ob_batchNN_test.exs`
- 回归：`mix test test/kantele/combat`（不得新增失败）
- 审计：`python tools/audit_doc_impl.py`（基线全 0，`dead_perform_grants: 2` 为预期）
