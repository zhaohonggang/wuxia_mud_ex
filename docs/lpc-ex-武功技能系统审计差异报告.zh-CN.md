# LPC→EX 武功/技能系统审计差异报告 (P1)

> 审计角度：P1 武功/技能系统
> 审计范围：LPC `kungfu/skill/*.c` (顶层) vs EX `lib/kantele/combat/skills.ex` 注册表 + `lib/kantele/combat/skills/*.ex`

## 1. 技能 ID 覆盖对比

| 指标 | LPC | EX |
|------|-----|-----|
| 技能文件数 | 719 个 (.c) | 732 个 (.ex) |
| 注册表条目 | — | 733 个 |
| LPC 有，EX 缺失 | — | **0 个** ✅ 完全覆盖 |
| EX 有，LPC 无 | — | **14 个**（EX 特有，非缺口） |

## 2. EX 特有技能 (14 个，非缺口)

| 技能 ID | 说明 |
|---------|------|
| force-dispel | 内功驱散（EX 特有） |
| force-heal | 内功治疗（EX 特有） |
| force-inspire | 内功鼓舞（EX 特有） |
| force-lifeheal | 内功生命治疗（EX 特有） |
| force-power | 内功力量（EX 特有） |
| force-recover | 内功恢复（EX 特有） |
| force-regenerate | 内功再生（EX 特有） |
| force-roar | 内功吼叫（EX 特有） |
| force-shot | 内功射击（EX 特有） |
| force-tianmo | 内功天魔（EX 特有） |
| force-xun | 内功寻（EX 特有） |
| liuxi-neigong | 柳溪内功（EX 特有区域技能） |
| liuxin-jian | 柳心剑法（EX 特有区域技能） |
| yinyang-shiertian | 阴阳双天（EX 特有） |

## 3. 结论

**技能 ID 层面：100% 覆盖，零缺失。** LPC 719 个顶层武功在 EX 都有对应模块，EX 甚至多出 14 个特有技能。

## 4. 需进一步人工核对的事项

技能 ID 覆盖不代表实现完全一致，以下方面建议逐个抽检：

| 核对项 | LPC 对应 | EX 对应 | 说明 |
|--------|---------|---------|------|
| 招式定义 | `action` 映射 | 技能模块内定义 | LPC 有 `force/attack/dodge/parry/damage/lvl/skill_name/damage_type`，EX 实现方式不同 |
| 使用条件 | `valid_enable()`, `valid_learn()` | EX 技能模块的守卫函数 | 需核对学习门槛、武器要求 |
| 练功消耗 | `practice_skill()` | EX 技能模块或 `LearnGate.jing_cost/2` | 需核对气血/内力消耗 |
| 特殊招式 | `perform_action_file()` | `lib/kantele/combat/performs/` | 需核对特殊招式文件是否对应 |
| 内功互斥 | `valid_force()` | `LearnGate.force_conflict/2` | 已在 learn_gate.ex 中实现双向检查 |
| 经验升级门槛 | `feature/skill.c:278` | `LearnGate.can_improve?/2` | LPC 始终开启，EX 默认关闭（已决议为差异） |

## 5. 建议

由于 LPC (.c) 与 EX (.ex) 技能实现语言完全不同，无法自动化逐行对比。建议：
1. 技能 ID 覆盖已确认，无缺口
2. 重点核对门派核心武功（如 shaolin, wudang, emei, gumu, mingjiao, wudu 等门派的绝技）
3. 抽样核对普通武功的招式数值和效果
4. 发现具体差异后，写入 `docs/*移植计划*.md`

---
审计脚本：`scripts/tmp/compare_skills.py`
结果文件：`scripts/tmp/lpc_ex_skill_compare.json`
