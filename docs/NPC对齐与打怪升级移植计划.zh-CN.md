# NPC 对齐与「打怪升级」移植计划

**关联报告**：`docs/打怪升级与NPC对齐审计报告.zh-CN.md`  
**核对范围**：beijing / changan / city / kaifeng / quanzhen / tulong / luoyang 七大差距区  
**核对口径**：LPC 递归查找 `inherit NPC` 的 `.c` 文件 vs EX `data/world/<area>.ucl` 的 `characters` 块（`clone_lib.ucl` 作为回落）  
**按项目宪章**：ex 内容 ≥ lpc，零信息丢失；发现「lpc 有、ex 没有」必须补齐，禁止简化。

---

## 1. NPC 存在性核对结果（✅ 无缺失）

| 区域 | LPC NPC 数 | EX 角色数（区域 ucl）| 完全匹配 | 属性有差异 | LPC 独有（EX 无） | EX 区域独有 |
|---|---:|---:|---:|---:|---:|---:|
| beijing | 107 | 242+ | 86 | 21 | 0 | 156 |
| changan | 58 | 122+ | 39 | 19 | 0 | 83 |
| city | 50 | 133+ | 34 | 16 | 0 | 99 |
| kaifeng | 38 | 100+ | 28 | 10 | 0 | 72 |
| quanzhen | 26 | 84+ | 11 | 15 | 0 | 73 |
| tulong | 36 | 37+ | 12 | 24 | 0 | 21 |
| luoyang | 19 | 117+ | 14 | 5 | 0 | 103 |
| **合计** | **334** | **941** | **224** | **110** | **0** | **607** |

- **334/334 LPC NPC 均在 EX 中找到对应角色，不存在「lpc 有、ex 没有」的 NPC 缺失。** 存在性对齐已达成。
- EX 侧多出 607 个角色（区域 ucl 中无 LPC 对应），属「ex 多于 lpc」的扩展内容，符合宪章，不做为缺失处理，但属性/技能若与 LPC 同名角色冲突仍需核对。
- 110 个 NPC 存在**属性/技能差异**，其中 jiali/shen_type 系统性差异已由 P0 补齐（2026-12-18，209 jiali + 110 shen_type，276 个 NPC，54 个 UCL 文件，`validate_ucl.py` 通过，`mix compile` + 54 个相关测试 0 失败），剩余为个别 NPC 数据偏离，需逐一核对。

---

## 2. 差异分类（共 157 处差异行，涉及 110 个 NPC）

### 2.1 `jiali` — P0 已完成（2026-12-18）

> ⚠️ **本节已于 2026-12-18 全部落地，当前为 0 缺口。** jiali 系统性补齐已通过 `scripts/tmp/p0_fix_apply.py` 执行完毕（209 处 jiali，276 个 NPC，54 个 UCL 文件），`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败。EX NPC 生成时已带 LPC 设定的固定加力，战斗效果与 LPC 对齐。本节保留作历史取证，不再作为待办。

LPC NPC 通过 `set("jiali", N)` 在创建时固定加力档位，攻击时每刀额外造成 `jiali` 点伤害并消耗内力。EX 中 `jiali` 存在（`lib/kantele/character/combat.ex` `jiali: 0`、`stats.ex` `jiali: 0`、`combat_event.ex` 扣内力逻辑），但：

- EX `characters` UCL 的 `combat` 块**无 `jiali` 字段**（历史状态，已由 P0 补齐）；
- EX NPC 生成时 `jiali` 恒为 0，仅玩家通过 `jiali` 命令手动设置（历史状态，已由 P0 补齐）；
- 结果：EX NPC 不会像 LPC NPC 那样自带固定加力伤害，**战斗效果偏弱**（历史状态，已由 P0 补齐）。

**差异示例**（LPC jiali → EX 已补齐）：aobai 100、独臂神尼 100、冯锡范 30、归辛树 200、圣诞老人 550、老船夫 500、茅十八 50、阿二 240、浪翻云 200、李白 250 等。

### 2.2 `shen_type` — P0 已完成（2026-12-18）

> ⚠️ **本节已于 2026-12-18 全部落地，当前为 0 缺口。** shen_type 系统性补齐已通过 `scripts/tmp/p0_fix_apply.py` 执行完毕（110 处 shen_type，276 个 NPC，54 个 UCL 文件），`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败。EX NPC 生成时已带 LPC 设定的 `shen_type`，神值/正邪判定与 LPC 对齐。本节保留作历史取证，不再作为待办。

47 个 LPC NPC 设定 `shen_type = -1`（邪派），EX 对应角色未携带 `shen_type`（缺省为 0）。影响神值/正邪判定。另 2 个反向差异（daotong LPC 缺失/EX=1；he LPC=-1/EX=0）。

### 2.3 个别 NPC 数据偏离（需逐一核对 LPC 真值）

| NPC | 区域 | 差异项 | LPC 值 | EX 倝 | 说明 |
|---|---|---|---:|---:|---|
| yuqian1（御前侍卫） | beijing | combat_exp | 100,000 | 5,000,000 | EX 偏高 50 倍 |
| yuqian1（御前侍卫） | beijing | 5 项技能（unarmed/sword/parry/force/dodge） | 100 | 500 | EX 偏高 5 倍 |
| guidao（王五） | city | combat_exp | 300,000 | 100,000 | EX 偏低 |
| guidao（王五） | city | max_neili | 1,000 | 500 | EX 偏低 |
| guidao（王五） | city | 6 项技能（cuff/dashou-yin/hand/shenkong-xing/xuedao-dafa/yujiamu-quan） | 有 | **EX 缺失** | 技能缺失 |
| guidao（王五） | city | 6 项 map_skill（blade→xuedao-dafa 等） | 有 | **EX 缺失** | 招式映射缺失 |
| daotong（道童） | quanzhen | shen_type | LPC 未设 | EX=1 | EX 多设定 |
| he（何太冲） | tulong | shen_type | -1 | 0 | 值不一致 |

**需要核对 LPC 源码确定真值**：yuqian1（是 10 万还是 500 万经验？100 还是 500 级技能？）、guidao（30 万还是 10 万？技能是否真缺失？）。

---

## 3. 与「打怪升级」审计的关联（效果是否一样）

前序审计（`docs/打怪升级与NPC对齐审计报告.zh-CN.md`）已确定：

| 维度 | LPC | EX | 等价性 |
|---|---|---|---|
| 击杀直接给 `combat_exp` | 否（几乎不给，仅苛刻门控下给 `improve_experience` 体会值）| 是（`victim.combat_exp/10`，min 5）| ❌ 不等价 |
| 击杀给其他货币 | 体会值（受 `EXP_LIMIT`、`killer.exp>=100000` 等门控）| potential=exp/2、金币 5–15、威望/贡献、掉落 | ❌ 不等价 |
| `combat_exp` 主要来源 | 战斗回合内躲避/招架累加 | 战斗回合 + 击杀直接奖励 | ❌ EX 升级更快 |
| 技能升级 EXP 门槛 | `lvl^3/10 > exp` 阻断（恒开） | `(lvl+1)^3/10 <= exp`，但 `enable_exp_gate` 默认 **关** | ⚠️ EX 更易升级 |

**结论**：即便 NPC 属性完全对齐，EX 的「打怪升级」效率仍显著高于 LPC（击杀直接送经验 + 无技能升级门槛）。这两项与本 NPC 属性补齐是独立的决策，建议与用户分别确认。

---

## 4. 修复建议与计划

### P0（系统性，影响战斗效果，已完成）

> ⚠️ **P0 第 1、2 项已于 2026-12-18 全部落地。** jiali 字段已追加至 EX `characters` UCL `combat` 块并随 NPC 生成读取；`shen_type` 字段已追加并随 NPC 迁移。`scripts/tmp/p0_fix_apply.py` 执行无误，`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败。本项保留作历史取证，不再作为待办。

1. **给 EX `characters` UCL `combat` 块追加 `jiali` 字段**，并在 Loader/NPC 生成时读取，使 NPC 生成时带 LPC 设定的固定加力。范围：约 86 个 NPC。（已完成，见 P0 系统性补齐）
2. **给 EX `characters` UCL `combat` 块（或顶层）追加 `shen_type` 字段**，随 NPC 迁移。范围：47 个 NPC（LPC=-1）+ 2 个反向差异。（已完成，见 P0 系统性补齐）

### P1（个别 NPC 数据，需先核对 LPC 真值）

3. **yuqian1 (beijing)**：核对 combat_exp（10 万 vs 500 万）与 5 项技能（100 vs 500），以 LPC 为准修正 EX。
4. **guidao (city)**：核对 combat_exp（30 万 vs 10 万）、max_neili（1000 vs 500），补齐 6 项缺失技能与 6 项 map_skill。
5. **daotong (quanzhen)、he (tulong)**：核对 shen_type 真值，统一。

### P2（EX 独有内容，无需补齐）

6. 607 个 EX 区域独有角色属「ex 多于 lpc」扩展，保留，不视为缺失。

### P3（与 NPC 属性独立的「打怪升级」机制决策）

7. 确认是否按 LPC 收窄 EX `reward_for/1`（移除击杀直接给 `combat_exp`、改为门控体会值）；
8. 确认是否开启 EX `enable_exp_gate`（技能升级 EXP 门槛，LPC 为恒开）。

---

## 5. 验收标准

- `mix compile` 通过（无新警告）；
- 对受改动的 NPC 角色运行定向测试，验证 `combat_exp`、`str/int/con/dex`、`max_qi/max_jing/max_neili`、`skills`、`shen_type`、`jiali` 与 LPC 源码一致；
- 如修改 UCL，需 `python scripts/validate_ucl.py <文件>` 通过；
- 将本计划中逐个补齐的 NPC 记入 `docs/待全量回归清单.zh-CN.md`（由用户决定是否执行全量回归）；
- 代码改动需用户明确授权 commit/push，并随 `character_metadata_backup.sql`。

---

## 6. 数据来源

- `/tmp/npc_gap_report.md`：完整逐 NPC 差异明细（334 个 NPC、157 处差异行）
- `/tmp/npc_gap_details.json`：机器可读的对比细节
- `C:/files/git/mud/d/<area>/`：LPC NPC 源码（递归 `inherit NPC`）
- `C:/files/git/wuxia_mud_ex/data/world/<area>.ucl`：EX 角色原型
- `C:/files/git/wuxia_mud_ex/lib/kantele/character/combat.ex`、`stats.ex`、`events/combat_event.ex`：EX `jiali` 实现
