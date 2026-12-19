# LPC-EX 已决定差异 — 永久不做清单

**用途**：记录经用户决定、当前不执行的 LPC vs EX 差异。每项均注明「现在不做，以后用户选时间再决定」。  
**原则**：清单内项目不纳入日常回归待办，不自动触发代码改动；如用户未来决定实施，需从本清单移出并建立移植计划。

---

## 已决定不做的差异

### P3: 击杀 NPC 经验发放机制（杀敌奖励）

**差异描述**：

| 维度 | LPC (`adm/daemons/combatd.c` `killer_reward/2`) | EX (`lib/kantele/character/events/combat_event.ex` `reward_for/1`) |
|---|---|---|
| 击杀直接给 `combat_exp` | 否（几乎不给，仅在苛刻门控下给 `improve_experience(1+random(5))` 体会值） | 是（`exp = max(div(victim.combat_exp, 10), 5)` 直接计入 `combat_exp`） |
| 击杀给其他货币 | 体会值（受 `EXP_LIMIT 200000`、`killer.exp >= 100000`、`killer.exp <= victim*1.1`、`killer.exp >= victim*2/3` 等多重门控） | `potential = max(div(exp, 2), 2)`、金币 5–15、掉落、威望/贡献、任务杀杀登记 |
| `combat_exp` 主要来源 | 战斗回合内躲避/招架累加 | 战斗回合 **+** 击杀直接奖励 |
| 技能升级 EXP 门槛 | `lvl^3/10 > exp` 阻断（恒开） | `(lvl+1)^3/10 <= exp`，但 `enable_exp_gate` 默认 **关** |

**等价性判定**：❌ 不等价。EX 击杀 NPC 即直接获得 `combat_exp`（伤害的 10%），而 LPC 击杀后几乎不给 `combat_exp`。EX 打怪升级效率显著高于 LPC。

**审计来源**：`docs/打怪升级与NPC对齐审计报告.zh-CN.md` §4

**决定**：**现在不做** — 保持 EX 现有的击杀奖励机制不变，不按 LPC 收窄 `reward_for/1`，不开启 `enable_exp_gate`。

**原因**：用户决定先暂缓，未来选时间再决定是否按 LPC 对齐或记录为有意保真扩展。

**相关文件**：
- `lib/kantele/character/events/combat_event.ex` (2210 `enemy_died/2`, 2825–2828 `reward_for/1`)
- `lib/kantele/character/learn_gate.ex` (54–58 `can_improve?/2`)
- `C:/files/git/mud/adm/daemons/combatd.c` (1756–2082 `killer_reward/2`)

**后续**：如用户决定实施，需从本清单移除，建立移植计划，并按项目惯例 `mix compile` + 定向测试 → 用户授权 commit/push（随 `character_metadata_backup.sql`）。

---

---

### P3: 门派 NPC jiali / shen_type 字段缺失

**差异描述**：

15 个门派区域（shaolin, wudang, emei, gumu, mingjiao, wudu, gaibang, tangmen, taohua, xiaoyao, huashan, kunlun, songshan, taishan, hengshan）共 164 个 NPC，全部在 EX 中有对应，**0 缺失**。但其中 56 个 NPC 缺失 `combat.jiali`，19 个 NPC 缺失顶层 `shen_type`。

| 字段 | 差异 NPC 数 | 涉及门派 |
|------|-----------|----------|
| jiali | 56 | shaolin(3), emei(1), gumu(1), mingjiao(23), wudu(1), gaibang(7), taohua(1), xiaoyao(1), huashan(4), kunlun(4), songshan(6), taishan(7), hengshan(9) |
| shen_type | 19 | shaolin(2), wudang(6), emei(1), wudu(3), mingjiao(3), huashan(1), songshan(4), taishan(3), xiaoyao(1) |

**等价性判定**：❌ 不等价。LPC 门派 NPC 有 `jiali` 和 `shen_type` 设置，EX 对应角色缺失这些字段。

**审计来源**：`docs/lpc-ex-门派系统审计差异报告.zh-CN.md` §2

**决定**：**现在不做** — 与 P0 审计的系统性 jiali(210) / shen_type(110) 缺失同源，统一由 P0 补齐计划处理。P3 门派系统本身无 NPC 缺失，区域完整。

**原因**：jiali/shen_type 补齐属于 P0 范畴的系统性字段补齐，门派 NPC 的 jiali/shen_type 差异应随 P0 全局补齐一同处理，不单独建移植计划。

**相关文件**：
- `docs/lpc-ex-门派系统审计差异报告.zh-CN.md`
- `docs/lpc-ex-NPC基础属性审计差异报告.zh-CN.md` (P0 全局 jiali/shen_type 统计)
- `scripts/tmp/lpc_ex_npc_compare_*.json` (各门派详细差异)

**后续**：如用户决定实施 jiali/shen_type 全局补齐，门派 NPC 的差异将随之修复；无需单独建移植计划。

---

## 清单使用说明

- 本文件由项目维护，仅记录「已决不做」的差异。
- 不要从本清单自动生成待办任务。
- 每项均应包含：差异描述、等价性判定、审计来源、决定、原因、相关文件、后续条件。
