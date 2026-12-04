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
| force | 120 | 0 |
| shenlong_xinfa | 120 | 0 |
| dodge | 120 | 0 |
| yixingbu | 120 | 0 |
| hand | 120 | 0 |
| shenlong_bashi | 120 | 0 |
| parry | 120 | 0 |
| staff | 120 | 0 |
| shedao_qigong | 120 | 0 |
| literate | 120 | 0 |

#### 陆高轩 (shenlong_lu) 自身武功 (LPC `shenlong/lu.c`)

| 武功 | 等级 |
|------|------|
| force | 120 |
| shenlong-xinfa | 120 |
| dodge | 120 |
| yixingbu | 120 |
| hand | 120 |
| shenlong-bashi | 120 |
| parry | 120 |
| staff | 120 |
| shedao-qigong | 120 |
| literate | 120 |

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
| force | 150 | 0 |
| hand | 150 | 0 |
| strike | 150 | 0 |
| staff | 150 | 0 |
| parry | 150 | 0 |
| dodge | 150 | 0 |
| yixingbu | 150 | 0 |
| shenlong_bashi | 150 | 0 |
| huagu_mianzhang | 150 | 0 |
| shenlong_xinfa | 150 | 0 |
| shedao_qigong | 150 | 0 |

#### 瘦头陀 (shenlong_shou) 自身武功 (LPC `shenlong/shou.c`)

| 武功 | 等级 |
|------|------|
| force | 150 |
| hand | 150 |
| strike | 150 |
| staff | 150 |
| parry | 150 |
| dodge | 150 |
| yixingbu | 150 |
| shenlong-bashi | 150 |
| huagu-mianzhang | 150 |
| shenlong-xinfa | 150 |
| shedao-qigong | 150 |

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
| force | 150 | 0 |
| shenlong_xinfa | 150 | 0 |
| dodge | 180 | 0 |
| yixingbu | 160 | 0 |
| hand | 150 | 0 |
| strike | 180 | 0 |
| shenlong_bashi | 150 | 0 |
| huagu_mianzhang | 120 | 0 |
| parry | 150 | 0 |
| staff | 150 | 0 |
| shedao_qigong | 120 | 0 |
| literate | 100 | 0 |
| medical | 200 | 0 |
| shenlong_mixin | 200 | 0 |

#### 苏荃 (shenlong_su) 自身武功 (LPC `shenlong/su.c`)

| 武功 | 等级 |
|------|------|
| force | 150 |
| shenlong-xinfa | 150 |
| dodge | 180 |
| yixingbu | 160 |
| hand | 150 |
| strike | 180 |
| shenlong-bashi | 150 |
| huagu-mianzhang | 120 |
| parry | 150 |
| staff | 150 |
| shedao-qigong | 120 |
| literate | 100 |
| medical | 200 |
| shenlong-mixin | 200 |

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
| force | 130 | 0 |
| dodge | 120 | 0 |
| strike | 110 | 0 |
| claw | 110 | 0 |
| parry | 120 | 0 |
| staff | 110 | 0 |
| literate | 50 | 0 |
| huagong_dafa | 130 | 0 |
| zhaixinggong | 120 | 0 |
| chousui_zhang | 110 | 0 |
| sanyin_wugongzhao | 110 | 0 |
| shenlong_xinfa | 100 | 0 |
| shedao_qigong | 100 | 0 |

#### 殷锦 (shenlong_yin) 自身武功 (LPC `shenlong/yin.c`)

| 武功 | 等级 |
|------|------|
| force | 130 |
| dodge | 120 |
| strike | 110 |
| claw | 110 |
| parry | 120 |
| staff | 110 |
| literate | 50 |
| huagong-dafa | 130 |
| zhaixinggong | 120 |
| chousui-zhang | 110 |
| sanyin-wugongzhao | 110 |
| shenlong-xinfa | 100 |
| shedao-qigong | 100 |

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
| force | 140 |
| huntian-qigong | 145 |
| dodge | 130 |
| feiyan-zoubi | 130 |
| unarmed | 130 |
| changquan | 130 |
| shedao-qigong | 140 |
| shenlong-xinfa | 140 |
| parry | 140 |
| staff | 140 |
| literate | 50 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
