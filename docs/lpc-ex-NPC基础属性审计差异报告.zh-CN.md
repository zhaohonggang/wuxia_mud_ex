# LPC→EX NPC 基础属性审计差异报告 (P0)

> 审计角度：P0 NPC 基础属性全核对
> 审计范围：LPC `d/*/npc/*.c` (66 个区域, 755 个 NPC) vs EX `data/world/*.ucl` (characters 块)
> 审计结论：744/755 匹配，11 缺失（全部在 LPC 独有区域 minimal_world/minimal_world_v2，已由用户决议不做，见 §2），307 个有属性差异

## 1. 总体统计

| 指标 | 数量 |
|------|------|
| LPC NPC 总数 | 755 |
| EX 中匹配 | 744 |
| EX 中缺失 | 11 |
| 有属性差异 | 307 |
| 涉及 random() 动态表达式 | 90 |

## 2. EX 中缺失的 NPC (11 个，已决不做)

全部位于 LPC 独有区域，EX 中无对应 `.ucl` 文件：

| 区域 | 缺失数量 |
|------|---------|
| minimal_world_v2 | 7 |
| minimal_world | 4 |

这些区域是 LPC 独有（EX 中无对应区域文件），已由用户决议**不做**（minimal_world 区 ❌ 永不做，见 「决策与已完结」），属「已决不做」而非待办缺口，不再跟踪。

## 3. 差异字段统计 (Top 20)

| 字段 | 差异 NPC 数 | 说明 |
|------|-----------|------|
| jiali | 210 | P0 已完成（2026-12-18）：209 处 jiali 补齐，276 个 NPC，54 个 UCL 文件，`scripts/tmp/p0_fix_apply.py` 执行无误，`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败，0 缺口 |
| shen_type | 110 | P0 已完成（2026-12-18）：110 处 shen_type 补齐，276 个 NPC，54 个 UCL 文件，`scripts/tmp/p0_fix_apply.py` 执行无误，`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败，0 缺口 |
| age | 45 | 多为 LPC `random()` 动态表达式，EX 中为固定值或缺失 |
| combat_exp | 26 | 数值不一致 |
| dex | 13 | 数值不一致 |
| str | 12 | 数值不一致 |
| max_neili | 4 | 数值不一致 |
| max_qi | 4 | 数值不一致 |
| skill:dodge | 4 | 技能等级不一致 |
| skill:force | 4 | 技能等级不一致 |
| skill:unarmed | 4 | 技能等级不一致 |
| skill:cuff | 3 | 技能等级不一致 |
| int | 3 | 数值不一致 |
| con | 3 | 数值不一致 |
| max_jing | 3 | 数值不一致 |
| skill:parry | 3 | 技能等级不一致 |
| skill:sword | 3 | 技能等级不一致 |
| skill:hanmei-jian | 2 | 技能等级不一致 |
| skill:lingxiao-quan | 2 | 技能等级不一致 |
| skill:literate | 2 | 技能等级不一致 |

## 4. 需系统性补齐的字段 (P0 扩展)

> ⚠️ **本节已于 2026-12-18 全部落地，当前为 0 真缺口。** jiali（209 处）和 shen_type（110 处）系统性补齐已通过 `scripts/tmp/p0_fix_apply.py` 执行完毕，`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败。本节保留作历史取证，不再作为待办。

## 5. 需人工逐个审查的差异

以下字段涉及 LPC 动态表达式或个别数值差异，需人工核对：

### 5.1 age (45 个) — 大部分为 random() 表达式
LPC 中常见 `set("age", 20+random(10))`、`set("age", random(30))` 等，EX 中无法直接对应动态表达式，需人工决定固定值。

### 5.2 combat_exp (26 个)、str (12 个)、dex (13 个)、int (3 个)、con (3 个)
个别 NPC 数值不一致，需逐个对比 LPC `create()` 中的真实值与 EX ucl。

### 5.3 技能等级差异 (dodge/force/unarmed/parry/sword/cuff 等)
个别 NPC 技能等级不一致，需核对 LPC `set_skill()` 与 EX `skills` 列表。

### 5.4 yuqian1 (beijing) 技能大幅差异
LPC 所有武功 100 级，EX 为 500 级。需确认是 LPC 注释掉的代码块（已知问题）还是真实差异。

## 6. 差异明细文件

完整差异明细已保存：`scripts/tmp/lpc_ex_npc_compare_all.json`

## 7. 下一步行动

1. **扩展 P0 补齐脚本**：✅ 已完成（2026-12-18）。jiali/shen_type 补齐已从 7 个大区扩展到全部 54 个 UCL 文件（276 个 NPC，209 jiali + 110 shen_type），`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败。
2. **人工审查 random() 表达式**：对 90 个涉及动态表达式的 NPC 确定固定属性值
3. **个别数值核对**：对 combat_exp/str/dex/int/con/max_qi/max_jing/max_neili 的 26+12+13+3+3+4+4+4 = 69 个差异逐个核对
4. **技能等级核对**：对 4+4+4+3+3+3+2+2+2 = 27 个技能差异逐个核对
5. **minimal_world/minimal_world_v2 区域**：❌ 用户已决议不做（永不做），已移出待办，不再作为缺口跟踪。

---
审计脚本：`scripts/tmp/extract_all_lpc_npcs.py`、`scripts/tmp/compare_lpc_ex_npcs.py`
原始数据：`scripts/tmp/lpc_all_npcs_attrs.json`
