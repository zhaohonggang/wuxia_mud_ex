# `skill_improved/1` 移植计划（Task #1698）

> 本文件记录 LPC `kungfu/skill/*.c` 的 `void skill_improved(object me)` 在 Kantele 中的移植状态。
> 按项目铁律：LPC 有而 EX 无的行为必须报告并建计划，不得静默简化。

## 1. 审计口径

- 扫描范围：`C:\files\git\mud\kungfu\skill\*.c`，先剥 C 注释再匹配函数定义。
- 活跃 LPC `skill_improved` 定义：**38** 个技能。
- 其中函数体为空：**19** 个（EX 沿用 behaviour 默认 `skill_improved(stats) -> stats` 即保真）。
- 函数体非空：**19** 个；EX 已实现：**1**（`baihua-cuoquan`）；
  EX 缺失：**18**。

## 2. 分类与批次

### 2.1 已实现（批 65 之前）

- `baihua-cuoquan`：首次学会时把 13 个子武艺设为 10 级。

### 2.2 批 65（本批）：`sub_skills` 清理族（7 项）

LPC 模式一致：

```c
void skill_improved(object me)
{
    int i;
    string *sub_skillnames;
    sub_skillnames = keys(sub_skills);
    for (i = 0; i < sizeof(sub_skillnames); i++)
        me->delete_skill(sub_skillnames[i]);
}
```

EX 实现：每个模块新增 `@sub_skills` 与 `skill_improved/1`，用 `Stats.delete_skill/2`
从 `stats.skills` 删除同名键。LPC 子技能表逐项照抄，不改数值（数值只用于演练，
不参与本回调）。

| 技能 | 子技能数 |
|---|---:|
| `canhe-zhi` | 8 |
| `daojian-guizhen` | 2 |
| `dragon-strike` | 18 |
| `liumai-shenjian` | 6 |
| `six-finger` | 6 |
| `wushen-jian` | 5 |
| `xianglong-zhang` | 18 |

### 2.3 后续批次（未闭合，11 项）

以下 LPC `skill_improved` 具备独立副作用，需先扩展引擎回调或文案通道：

| 技能 | LPC 副作用摘要 |
|---|---|
| `dugu-jiujian` | 等级/悟性随机提升 `can_perform/dugu/*`，播领悟文案，满值加 `martial-cognize` |
| `linji-zhuang` | 30/60/…/300 级播「练成某庄」文案 |
| `longxiang` | 每 30 级播层数文案 |
| `longxiang-gong` | 400 级解锁 `can_perform/longxiang-gong/zhen`，分层文案 |
| `qiankun-danuoyi` | 分层文案 + 内功差距走火入魔分支 |
| `tianmo-jue` | 播文案并按 `shen -= sklv^2` |
| `wudoumi-shengong` | 写 `exception/wudoumi-count` 后 `check_count` |
| `xixing-dafa` | 写 `exception/xixing-count` 后 `check_count` |
| `yangyan-shu` | 每 10 级 `per +1` 并播文案 |
| `zhengqi-jue` | 播文案并按 `shen += sklv^2` |
| `zuoyou-hubo` | 分层文案（已有 moduledoc 明确登记未建模） |

这些项保持 Task #1698 的后续范围，不在批 65 内静默处理。

### 2.4 后续引擎收口（新发现，未闭合）

LPC `feature/skill.c:342` 在**任意**技能升级路径上都调用 `SKILL_D(skill)->skill_improved`。
EX 目前只有 `SkillsEvent.learn_levels/5` 在「学习」路径调用该回调；`Stats.improve_skill/2`
直调点（秘籍、授予、绝招加级等）尚未统一触发。这不影响本批回调本身的正确性，
但会让子技能清理在那些路径上不生效。需另立批次把升级入口统一到共享 helper
（助手函数先 `Stats.improve_skill/2`，再按技能 id 调 `skill_improved/1`），不得只改单条路径。

## 3. 验证

- `mix compile` 必过。
- 定向测试：`test/kantele/combat/skills_skill_improved_test.exs`。
- 回归：`test/kantele/combat` + `test/kantele/character/commands/research_command_test.exs`。
- `python tools/audit_doc_impl.py` 基线保持全 0（`dead_perform_grants: 2` 预期）。
