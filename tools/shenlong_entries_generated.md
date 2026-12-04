### 2.108 神龙教 (Shenlong Sect) — 陆高轩 (Lu Gaoxuan)

**师父**：陆高轩
**位置**：神龙教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "shenlong_lu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/shenlong/lu.c`

#### 加入条件 (`apprentice` 块)

- LPC `lu.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("sigh")` + `command("say 老夫忙得很，现不收徒。")`；不收任何徒弟。
  UCL 无 `apprentice` 数值门槛块（无 `permit_recruit`/`min_shen`/`min_skills`）；`permit_recruit_first=false`。

> 陆高轩为神龙教军师（gen=0，闲散教众），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块，但受 LPC 门控不生效。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 120 | 0 |
| shenlong_xinfa (神龙心法) | 120 | 0 |
| dodge (轻功) | 120 | 0 |
| yixingbu (易形步) | 120 | 0 |
| hand (手法) | 120 | 0 |
| shenlong_bashi (神龙八式) | 120 | 0 |
| parry (招架) | 120 | 0 |
| staff (杖法) | 120 | 0 |
| shedao_qigong (蛇岛奇功) | 120 | 0 |
| literate (读书写字) | 120 | 0 |

#### 陆高轩 (shenlong_lu) 自身武功 (LPC `shenlong/lu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| shenlong-xinfa (神龙心法) | 120 |
| dodge (轻功) | 120 |
| yixingbu (易形步) | 120 |
| hand (手法) | 120 |
| shenlong-bashi (神龙八式) | 120 |
| parry (招架) | 120 |
| staff (杖法) | 120 |
| shedao-qigong (蛇岛奇功) | 120 |
| literate (读书写字) | 120 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `秘籍` → 普通问询（UCL 值 "inquire about me (unimplemented)"，非武功绝招，未实现）

---

### 2.109 神龙教 (Shenlong Sect) — 瘦头陀 (Shou Toutuo)

**师父**：瘦头陀
**位置**：神龙教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "shenlong_shou")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/shenlong/shou.c`

#### 加入条件 (`apprentice` 块)

- LPC `shou.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 滚！少在大爷面前瞎晃。")`；不收任何徒弟。
  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。

> 瘦头陀为神龙教右护法（gen=0，闲散教众），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块，但受 LPC 门控不生效。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 150 | 0 |
| hand (手法) | 150 | 0 |
| strike (掌法) | 150 | 0 |
| staff (杖法) | 150 | 0 |
| parry (招架) | 150 | 0 |
| dodge (轻功) | 150 | 0 |
| yixingbu (易形步) | 150 | 0 |
| shenlong_bashi (神龙八式) | 150 | 0 |
| huagu_mianzhang (花谷绵掌) | 150 | 0 |
| shenlong_xinfa (神龙心法) | 150 | 0 |
| shedao_qigong (蛇岛奇功) | 150 | 0 |

#### 瘦头陀 (shenlong_shou) 自身武功 (LPC `shenlong/shou.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 150 |
| hand (手法) | 150 |
| strike (掌法) | 150 |
| staff (杖法) | 150 |
| parry (招架) | 150 |
| dodge (轻功) | 150 |
| yixingbu (易形步) | 150 |
| shenlong-bashi (神龙八式) | 150 |
| huagu-mianzhang (花谷绵掌) | 150 |
| shenlong-xinfa (神龙心法) | 150 |
| shedao-qigong (蛇岛奇功) | 150 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.110 神龙教 (Shenlong Sect) — 苏荃 (Su Quan)

**师父**：苏荃
**位置**：神龙教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "shenlong_su")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/shenlong/su.c`

#### 加入条件 (`apprentice` 块)

- LPC `su.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 对不起，我神龙教不对外收徒。")` + `return 0`；不收任何徒弟。
  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。

> 苏荃为神龙教教主夫人（gen=1，教主夫人），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块，但受 LPC 门控不生效。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 150 | 0 |
| shenlong_xinfa (神龙心法) | 150 | 0 |
| dodge (轻功) | 180 | 0 |
| yixingbu (易形步) | 160 | 0 |
| hand (手法) | 150 | 0 |
| strike (掌法) | 180 | 0 |
| shenlong_bashi (神龙八式) | 150 | 0 |
| huagu_mianzhang (花谷绵掌) | 120 | 0 |
| parry (招架) | 150 | 0 |
| staff (杖法) | 150 | 0 |
| shedao_qigong (蛇岛奇功) | 120 | 0 |
| literate (读书写字) | 100 | 0 |
| medical (医术) | 200 | 0 |
| shenlong_mixin (神龙迷心) | 200 | 0 |

#### 苏荃 (shenlong_su) 自身武功 (LPC `shenlong/su.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 150 |
| shenlong-xinfa (神龙心法) | 150 |
| dodge (轻功) | 180 |
| yixingbu (易形步) | 160 |
| hand (手法) | 150 |
| strike (掌法) | 180 |
| shenlong-bashi (神龙八式) | 150 |
| huagu-mianzhang (花谷绵掌) | 120 |
| parry (招架) | 150 |
| staff (杖法) | 150 |
| shedao-qigong (蛇岛奇功) | 120 |
| literate (读书写字) | 100 |
| medical (医术) | 200 |
| shenlong-mixin (神龙迷心) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.111 神龙教 (Shenlong Sect) — 殷锦 (Yin Jin)

**师父**：殷锦
**位置**：神龙教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "shenlong_yin")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/shenlong/yin.c`

#### 加入条件 (`apprentice` 块)

- LPC `yin.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 除了文武仁圣的洪教主，谁有资格收徒？")` + `return`；不收任何徒弟。
  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。

> 殷锦为神龙教黄龙使（gen=0，长老），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块，但受 LPC 门控不生效。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 130 | 0 |
| dodge (轻功) | 120 | 0 |
| strike (掌法) | 110 | 0 |
| claw (爪法) | 110 | 0 |
| parry (招架) | 120 | 0 |
| staff (杖法) | 110 | 0 |
| literate (读书写字) | 50 | 0 |
| huagong_dafa (化功大法) | 130 | 0 |
| zhaixinggong (摘星功) | 120 | 0 |
| chousui_zhang (抽髓掌) | 110 | 0 |
| sanyin_wugongzhao (三阴蜘掌) | 110 | 0 |
| shenlong_xinfa (神龙心法) | 100 | 0 |
| shedao_qigong (蛇岛奇功) | 100 | 0 |

#### 殷锦 (shenlong_yin) 自身武功 (LPC `shenlong/yin.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 130 |
| dodge (轻功) | 120 |
| strike (掌法) | 110 |
| claw (爪法) | 110 |
| parry (招架) | 120 |
| staff (杖法) | 110 |
| literate (读书写字) | 50 |
| huagong-dafa (化功大法) | 130 |
| zhaixinggong (摘星功) | 120 |
| chousui-zhang (抽髓掌) | 110 |
| sanyin-wugongzhao (三阴蜘掌) | 110 |
| shenlong-xinfa (神龙心法) | 100 |
| shedao-qigong (蛇岛奇功) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.112 神龙教 (Shenlong Sect) — 张淡月 (Zhang Danyue)

**师父**：张淡月
**位置**：神龙教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "shenlong_zhang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/shenlong/zhang.c`

#### 加入条件 (`apprentice` 块)

- LPC `zhang.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 你走开！别烦我！")` + `return`；不收任何徒弟。
  UCL 无 `teach` 块，亦无 `apprentice` 数值门槛块；`permit_recruit_first=false`。

> 张淡月为神龙教黑龙使（gen=0，长老），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。无 `teach` 块，不授武功。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授武功。

#### 张淡月 (shenlong_zhang) 自身武功 (LPC `shenlong/zhang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| huntian-qigong (混天气功) | 145 |
| dodge (轻功) | 130 |
| feiyan-zoubi (飞燕走壁) | 130 |
| unarmed (拳脚) | 130 |
| changquan (太祖长拳) | 130 |
| shedao-qigong (蛇岛奇功) | 140 |
| shenlong-xinfa (神龙心法) | 140 |
| parry (招架) | 140 |
| staff (杖法) | 140 |
| literate (读书写字) | 50 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
