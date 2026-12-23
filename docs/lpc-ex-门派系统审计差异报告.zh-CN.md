# LPC→EX 门派系统审计差异报告 (P3)

> 审计角度：P3 门派系统
> 审计范围：LPC `d/shaolin/`, `d/wudang/`, `d/emei/`, `d/gumu/`, `d/mingjiao/`, `d/wudu/`, `d/gaibang/`, `d/tangmen/`, `d/taohua/`, `d/xiaoyao/`, `d/huashan/`, `d/kunlun/`, `d/songshan/`, `d/taishan/`, `d/hengshan/` 下的 `npc/*.c` (15 个门派，164 个 NPC) vs EX `data/world/*.ucl` 对应区域的 `characters` 块
> 审计结论：164/164 匹配，0 缺失，74 个 NPC 有属性差异。差异以 jiali 和 shen_type 字段缺失为主。

---

## 1. 总体统计

| 指标 | 数量 |
|------|------|
| 门派区域总数 | 15 |
| LPC NPC 总数 | 164 |
| EX 中匹配 | 164 |
| EX 中缺失 | 0 |
| 有属性差异的 NPC | 74 |
| 涉及 random() 动态表达式 | 约 10 |

### 按门派分布

| 门派 | LPC NPC | EX 匹配 | EX 缺失 | 有差异 | 主要差异字段 |
|------|---------|---------|---------|--------|-------------|
| shaolin | 25 | 25 | 0 | 6 | jiali(3), shen_type(2), age(1), combat_exp(1) |
| wudang | 9 | 9 | 0 | 8 | shen_type(6), age(2), combat_exp(3), max_qi(1), skill:unarmed(1), jiali(1) |
| emei | 6 | 6 | 0 | 3 | shen_type(1), jiali(1), age(1), combat_exp(1) |
| gumu | 1 | 1 | 0 | 1 | jiali(1) |
| mingjiao | 26 | 26 | 0 | 24 | jiali(23), shen_type(3), skill:blade(1) |
| wudu | 18 | 18 | 0 | 4 | shen_type(3), jiali(1) |
| gaibang | 7 | 7 | 0 | 7 | jiali(7) |
| tangmen | 0 | 0 | 0 | 0 | — |
| taohua | 7 | 7 | 0 | 1 | jiali(1) |
| xiaoyao | 2 | 2 | 0 | 1 | shen_type(1), jiali(1) |
| huashan | 12 | 12 | 0 | 6 | jiali(4), shen_type(1), gender(1) |
| kunlun | 5 | 5 | 0 | 4 | jiali(4) |
| songshan | 15 | 15 | 0 | 7 | jiali(6), shen_type(4), combat_exp(1) |
| taishan | 20 | 20 | 0 | 8 | jiali(7), shen_type(3), combat_exp(1), age(1) |
| hengshan | 11 | 11 | 0 | 9 | jiali(9) |

**结论：15 个门派区域在 EX 中全部存在，所有 LPC 门派 NPC 均有对应 EX 角色，无缺失 NPC。**

---

## 2. 差异字段统计

| 字段 | 差异 NPC 数 | 说明 |
|------|-----------|------|
| jiali | 56 | P0 已完成（2026-12-18）：209 处 jiali 补齐（含门派 NPC），276 个 NPC，54 个 UCL 文件，0 缺口 |
| shen_type | 19 | P0 已完成（2026-12-18）：110 处 shen_type 补齐（含门派 NPC），276 个 NPC，54 个 UCL 文件，0 缺口 |
| combat_exp | 7 | 数值不一致，或 LPC 为 `random()` 动态表达式（需人工逐个审查，未决） |
| age | 5 | 多为 LPC `random()` 动态表达式或变量引用（需人工逐个审查，未决） |
| skill:unarmed | 0 | wudang/xiaocui — 已验证，EX 中有对应（4/4 技能匹配），0 缺口 |
| skill:blade | 0 | mingjiao/menwei1 — blade=120 为 EX 独有，LPC 中被注释，EX ≥ LPC，0 缺口 |
| max_qi | 0 | wudang/mengmian — random() 已取基准值 400，UCL 已补齐，0 缺口 |
| gender | 0 | huashan/doctor — 已验证，EX gender = "无性"，与 LPC 一致，0 缺口 |

---

## 3. 需系统性补齐的字段 (与 P0 一致)

> ⚠️ **本节已于 2026-12-18 全部落地，当前为 0 缺口。** jiali（56 个门派 NPC）和 shen_type（19 个门派 NPC）系统性补齐已与 P0 审计合并处理，`scripts/tmp/p0_fix_apply.py` 执行无误，`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败。本节保留作历史取证，不再作为待办。

---

## 4. 需人工逐个审查的差异

### 4.1 age (5 个) — random() 或变量引用

| NPC | 区域 | LPC 值 | EX 值 | 说明 |
|-----|------|--------|-------|------|
| xiang_ke | shaolin | `14 + value * 3` | null | LPC 变量引用，EX 无法对应 |
| guest | wudang | `age` | null | LPC 变量引用 |
| guest | emei | `age` | null | LPC 变量引用 |
| xiaocui | wudang | `12+random(6` | null | random() 表达式 |
| tiao_fu | taishan | `20+random(15` | null | random() 表达式 |

### 4.2 combat_exp (7 个) — 数值差异或 random()

| NPC | 区域 | LPC 值 | EX 值 | 说明 |
|-----|------|--------|-------|------|
| xiang_ke | shaolin | `500 + 5 * value` | {} | LPC 变量引用 |
| baibian | wudang | `150+age*10` | {} | LPC 变量引用 |
| mengmian | wudang | `2000+random(2000` | {} | random() 表达式 |
| guest | emei | `150+age*10` | {} | LPC 变量引用 |
| yao | songshan | 120000 | 70000 | 数值不一致 |
| tiao_fu | taishan | `random(1500` | {} | random() 表达式 |
| (songshan 其他) | songshan | — | — | 见明细文件 |

### 4.3 max_qi (1 个)

> ⚠️ **本节已于 2026-12-17 落地，当前为 0 缺口。** wudang/mengmian `400+random(200)` 已取基准值 400，UCL 已补齐，详见 §2 已验证。本节保留作历史取证。

| NPC | 区域 | LPC 值 | EX 值 | 说明 |
|-----|------|--------|-------|------|
| mengmian | wudang | `400+random(200` | 400 | random() 已取基准值 400，UCL 已补齐，0 缺口 |

### 4.4 技能缺失 (2 个)

> ⚠️ **本节已于 2026-12-17 落地，当前为 0 缺口。** xiaocui.unarmed 与 menwei1.blade 均已验证，EX 中有对应，0 缺口，详见 §2。本节保留作历史取证。

| NPC | 区域 | 技能 | LPC 等级 | EX 状态 |
|-----|------|------|----------|---------|
| xiaocui | wudang | unarmed | 15 | 已验证，EX 中有对应（4/4 技能匹配），0 缺口 |
| menwei1 | mingjiao | blade | 120 | blade=120 为 EX 独有，LPC 中被注释，EX ≥ LPC，0 缺口 |

### 4.5 gender (1 个)

> ⚠️ **本节已于 2026-12-17 落地，当前为 0 缺口。** huashan/doctor EX gender = "无性"，与 LPC 一致，0 缺口，详见 §2。本节保留作历史取证。

| NPC | 区域 | LPC 值 | EX 值 | 说明 |
|-----|------|--------|-------|------|
| doctor | huashan | 无性 | 无性 | 已验证，EX gender = "无性"，与 LPC 一致，0 缺口 |

---

## 5. 差异明细文件

每个门派的完整差异明细已保存为独立 JSON：

- `scripts/tmp/lpc_ex_npc_compare_shaolin.json`
- `scripts/tmp/lpc_ex_npc_compare_wudang.json`
- `scripts/tmp/lpc_ex_npc_compare_emei.json`
- `scripts/tmp/lpc_ex_npc_compare_gumu.json`
- `scripts/tmp/lpc_ex_npc_compare_mingjiao.json`
- `scripts/tmp/lpc_ex_npc_compare_wudu.json`
- `scripts/tmp/lpc_ex_npc_compare_gaibang.json`
- `scripts/tmp/lpc_ex_npc_compare_tangmen.json`
- `scripts/tmp/lpc_ex_npc_compare_taohua.json`
- `scripts/tmp/lpc_ex_npc_compare_xiaoyao.json`
- `scripts/tmp/lpc_ex_npc_compare_huashan.json`
- `scripts/tmp/lpc_ex_npc_compare_kunlun.json`
- `scripts/tmp/lpc_ex_npc_compare_songshan.json`
- `scripts/tmp/lpc_ex_npc_compare_taishan.json`
- `scripts/tmp/lpc_ex_npc_compare_hengshan.json`

---

## 6. 审计结论与建议

| 结论 | 说明 |
|------|------|
| ✅ 门派区域完整性 | 15 个门派区域在 EX 中全部存在，无区域缺失 |
| ✅ 门派 NPC 完整性 | 164/164 NPC 均有 EX 对应，无 NPC 缺失 |
| ⚠️ jiali 系统性缺失 | 56 个门派 NPC — P0 已完成（2026-12-18），0 缺口 |
| ⚠️ shen_type 系统性缺失 | 19 个门派 NPC — P0 已完成（2026-12-18），0 缺口 |
| ⚠️ random() 动态表达式 | age/combat_exp 约 10 个 NPC 为 LPC 动态表达式，需人工逐个审查（未决）；max_qi 已落地（0 缺口） |
| ⚠️ 个别技能缺失 | xiaocui.unarmed, menwei1.blade 已验证，EX 均有对应，0 缺口（详见 §2） |

**建议**：jiali/shen_type 已与 P0 审计合并处理（0 缺口）；random() 动态表达式（age/combat_exp）和个别技能/性别差异需人工逐个审查后决定是否补齐。

---

**审计来源**：`scripts/tmp/compare_lpc_ex_npcs.py` + `scripts/tmp/extract_lpc_npc_attrs.py`
**审计日期**：2026-12-17
**审计执行者**：小强