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

### 2.3 后续批次（已闭合，5 项 — batch 1705）

以下 5 项 LPC `skill_improved` 涉及角色 marks/conditions/vitals，已通过 `SkillUpgrade.improve/3`
传入完整 character 上下文迁移，并已在 `test/kantele/combat/skills_skill_improved_test.exs`
第 200-449 行覆盖（41 tests / 0 failures）：

| 技能 | LPC 副作用摘要 | 实现位置 |
|---|---|---|
| `dugu-jiujian` | 等级/悟性随机提升 `can_perform/dugu/*`，播领悟文案，满值加 `martial-cognize` | `lib/kantele/combat/skills/dugu_jiujian.ex:415` `skill_improved/2` |
| `longxiang-gong` | 400 级解锁 `can_perform/longxiang-gong/zhen`，分层文案 | `lib/kantele/combat/skills/longxiang_gong.ex:123` `skill_improved/2` |
| `qiankun-danuoyi` | 分层文案 + 内功差距走火入魔分支 | `lib/kantele/combat/skills/qiankun_danuoyi.ex:194` `skill_improved/2` |
| `wudoumi-shengong` | 写 `exception/wudoumi-count` 后 `check_count` | `lib/kantele/combat/skills/wudoumi_shengong.ex:136` `skill_improved/2` |
| `xixing-dafa` | 写 `exception/xixing-count` 后 `check_count` | `lib/kantele/combat/skills/xixing_dafa.ex:131` `skill_improved/2` |

`SkillUpgrade.improve/3` 返回 `{stats, character, improved?, notices}`，`apply_skill_improved/3`
优先 `skill_improved/2`，回落 `skill_improved/1`。所有调用方（learn_command/study_command/skills_event）
已改走统一入口。

### 2.4 引擎收口（已落地）

LPC `feature/skill.c:342` 在**任意**技能升级路径上都调用 `SKILL_D(skill)->skill_improved`。
新增 `Kantele.Character.SkillUpgrade.improve/2`：先 `Stats.improve_skill/2`，成功时再按
技能 id 调 `skill_improved/1`。`SkillsEvent`、`LearnGate.improve_skill/2` 以及所有
真正使用返回值的直调点（学习/研习/秘籍/授予/绝招加级/驯兽等）已改走统一入口，
避免只对单条路径生效。

### 2.5 既有副作用丢失路径（本批未改，需另案）

以下三处 LPC `improve_skill` 在 EX 中**连返回值都未使用**，属于既有实现缺陷，
不是 `skill_improved` 回调能单独修好的，本批保持原样并登记：

- `lib/kantele/item/qianzhumiji.ex:193`（`qianzhu-wandushou`）
- `lib/kantele/item/yinzhen.ex:151`（`zhenjiu-shu`）
- `lib/kantele/world/room/wudu_liandu.ex:239-240`（`poison` / `wudu-qishu`；
  同段 exp/score/potential 的 `add_*` 返回值也未写回）

## 3. 验证

- `mix compile` 必过。
- 定向测试：`test/kantele/combat/skills_skill_improved_test.exs`（18 tests / 0 failures）。
- 回归：`test/kantele/character/commands` + `test/kantele/combat`（学习/练习/研习/驯兽/
  陷阱/秘籍等主路径），共 **2994 tests / 0 failures**。
- 加固 `flow_test.exs` #1693 用例：旧 fixture 用「qi 下降」判定命中，
  在只有 `wounded` 而无 `damage` 的回合会误判；现给靶子高护甲使 `wound_split`
  恒为 0，确保 qi 下降只来自 `damage > 0`，与 LPC `combatd.c:1001-1004` 同门。
  seed `407266` / `172831` 复测均绿。
### 2.6 批 70 已完成（skill_improved/2 文案通道 + 六项迁移）

新增引擎能力：

- `Stats` 增加非持久化的 `skill_notices` 字段，配合 `take_notices/2`、`append_notices/2`；不入库、不进 JSON。
- `Kantele.Combat.Skill` 新增可选回调 `skill_improved(Stats.t(), term()) :: {Stats.t(), [String.t()]}`，优先 `/2`，未覆盖时由默认实现回落 `/1`。
- `Kantele.Character.SkillUpgrade.improve/3` 返回 `{stats, improved?, notices}`；`improve/2` 保持旧二元组签名并把 notices 侧载进返回的 stats。
- `SkillUpgrade.notices_text/1` 把侧载文案拼成可直接 render 的二进制。
- `learn_command`（练习）、`study_command`（研习）、`skills_event`（授艺）在升级成功后取走 `skill_notices` 并拼进回显文案，与 LPC `tell_object/write` 语义对齐。

已迁移（按 LPC 逐项照抄，HIG/HIY/HIR/HIM 色码与 `chinese_number` 分层）：

| 技能 | LPC 行为 |
|---|---|
| `linji-zhuang` | 30/60/90/120/150/180 级播「已练成某庄」（HIG） |
| `longxiang` | 每级播，30 的倍数「炼成第 N 层」（HIY），其余「第 N 层又增进一层」（HIR） |
| `tianmo-jue` | 播杀戮欲望文案（HIR），`shen -= sklv^2` |
| `zhengqi-jue` | 播侠义之气文案（HIR），`shen += sklv^2` |
| `yangyan-shu` | 10 级倍数且 per<30 时 per+1，播「颜值要爆表」（HIG）；其余播「颜值有所提升」（HIM） |
| `zuoyou-hubo` | layer=0 播「潜心领悟」（HIM）；30 的倍数「领悟了第 N 层」，其余「对第 N 层又加深了解」（HIM） |

未在本批处理：`longxiang-gong` 需读取 `character.marks` 解锁 `can_perform/longxiang-gong/zhen`，
归入批次 1705（`SkillUpgrade.improve/3` 传入完整 character 上下文）。

- `python tools/audit_doc_impl.py` 基线保持全 0（`dead_perform_grants: 2` 预期）。
