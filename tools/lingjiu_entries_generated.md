### 2.145 灵鹫宫 (Lingjiu Sect) — 程青霜 (Cheng Qingshuang)

**师父**：程青霜
**位置**：灵鹫宫（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingjiu_cheng")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingjiu/cheng.c`

#### 加入条件 (`apprentice` 块)

- LPC `lingjiu/cheng.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(ob)`，失败直接 return；再检查 gender=="男性"（拒，“走开，灵鹫宫素来不收男徒。”）、gender!="女性"（拒，“灵鹫宫又不是皇宫，你一个太监跑来做甚？”）、lingjiu-xinfa < 25（拒，“你把本门的心法炼好了再来找我。”），达标后 `nod2`、`say` 同意、`recruit`，并将 class 设为 dancer。
  UCL `apprentice` 块：`permit_recruit=true`，`family="灵鹫宫"`，`gender="女性"`，`gender_deny="走开，灵鹫宫素来不收男徒。"`，`min_skills={lingjiu_xinfa:25}`（AND 门，本门心法 ≥25），`accept_msg` 为收徒同意文案。
  门神：江湖经验通过 permit_recruit 校验；仅限女性；灵鹫心法 lingjiu-xinfa ≥ 25。收徒后继承 class=dancer。

> 程青霜为灵鹫宫 gen=3 副首领（dancer，女性）。**收徒**（`permit_recruit=true`，仅限女性，`lingjiu_xinfa>=25`；收徒后 class=dancer）。UCL 有 `teach` 块（11 项武功，gongxian=0，family="灵鹫宫"），无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force | 120 | 0 |
| lingjiu_xinfa | 120 | 0 |
| dodge | 120 | 0 |
| yueying_wubu | 120 | 0 |
| parry | 120 | 0 |
| strike | 120 | 0 |
| piaomiao_zhang | 120 | 0 |
| sword | 140 | 0 |
| tianyu_qijian | 140 | 0 |
| literate | 150 | 0 |
| martial_cognize | 100 | 0 |

#### 程青霜 (lingjiu_cheng) 自身武功 (LPC `lingjiu/cheng.c`)

| 武功 | 等级 |
|------|------|
| force | 120 |
| lingjiu-xinfa | 120 |
| dodge | 120 |
| yueying-wubu | 120 |
| parry | 120 |
| strike | 120 |
| piaomiao-zhang | 120 |
| sword | 140 |
| tianyu-qijian | 140 |
| literate | 150 |
| martial-cognize | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.146 灵鹫宫 (Lingjiu Sect) — 符敏仪 (Fu Minyi)

**师父**：符敏仪
**位置**：灵鹫宫（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingjiu_fumingyi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingjiu/fumingyi.c`

#### 加入条件 (`apprentice` 块)

- LPC `lingjiu/fumingyi.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(ob)`，失败直接 return；再检查 gender=="男性"（拒）、gender!="女性"（拒）、lingjiu-xinfa < 30（拒），达标后 `nod2`、`say` 同意、`recruit`，并将 class 设为 dancer。
  UCL `apprentice` 块：`permit_recruit=true`，`family="灵鹫宫"`，`gender="女性"`，`gender_deny="走开，灵鹫宫素来不收男徒。"`，`min_skills={lingjiu_xinfa:30}`（AND 门，本门心法 ≥30）。
  门神：江湖经验通过 permit_recruit 校验；仅限女性；灵鹫心法 lingjiu-xinfa ≥ 30。收徒后继承 class=dancer。

> 符敏仪为灵鹫宫 gen=2 首领（dancer，女性）。**收徒**（`permit_recruit=true`，仅限女性，`lingjiu_xinfa>=30`；收徒后 class=dancer）。UCL 有 `teach` 块（11 项武功，gongxian=0，family="灵鹫宫"），无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force | 140 | 0 |
| lingjiu_xinfa | 140 | 0 |
| dodge | 160 | 0 |
| yueying_wubu | 160 | 0 |
| parry | 140 | 0 |
| strike | 120 | 0 |
| piaomiao_zhang | 120 | 0 |
| sword | 140 | 0 |
| tianyu_qijian | 140 | 0 |
| literate | 180 | 0 |
| martial_cognize | 120 | 0 |

#### 符敏仪 (lingjiu_fumingyi) 自身武功 (LPC `lingjiu/fumingyi.c`)

| 武功 | 等级 |
|------|------|
| force | 140 |
| lingjiu-xinfa | 140 |
| dodge | 160 |
| yueying-wubu | 160 |
| parry | 140 |
| strike | 120 |
| piaomiao-zhang | 120 |
| sword | 140 |
| tianyu-qijian | 140 |
| literate | 180 |
| martial-cognize | 120 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.147 灵鹫宫 (Lingjiu Sect) — 石嫂 (Shi Sao)

**师父**：石嫂
**位置**：灵鹫宫（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingjiu_shisao")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingjiu/shisao.c`

#### 加入条件 (`apprentice` 块)

- LPC `lingjiu/shisao.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(ob)`，失败直接 return；再检查 gender=="男性"（拒）、gender!="女性"（拒）、lingjiu-xinfa < 40（拒），达标后 `nod2`、`say` 同意、`recruit`，并将 class 设为 dancer。
  UCL `apprentice` 块：`permit_recruit=true`，`family="灵鹫宫"`，`gender="女性"`，`gender_deny="走开，灵鹫宫素来不收男徒。"`，`min_skills={lingjiu_xinfa:40}`（AND 门，本门心法 ≥40）。
  门神：江湖经验通过 permit_recruit 校验；仅限女性；灵鹫心法 lingjiu-xinfa ≥ 40。收徒后继承 class=dancer。

> 石嫂为灵鹫宫 gen=2 首领（dancer，女性）。**收徒**（`permit_recruit=true`，仅限女性，`lingjiu_xinfa>=40`；收徒后 class=dancer）。UCL 有 `teach` 块（11 项武功，gongxian=0，family="灵鹫宫"），无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force | 140 | 0 |
| lingjiu_xinfa | 140 | 0 |
| dodge | 160 | 0 |
| yueying_wubu | 160 | 0 |
| parry | 140 | 0 |
| strike | 140 | 0 |
| piaomiao_zhang | 140 | 0 |
| sword | 160 | 0 |
| tianyu_qijian | 160 | 0 |
| literate | 180 | 0 |
| martial_cognize | 120 | 0 |

#### 石嫂 (lingjiu_shisao) 自身武功 (LPC `lingjiu/shisao.c`)

| 武功 | 等级 |
|------|------|
| force | 140 |
| lingjiu-xinfa | 140 |
| dodge | 160 |
| yueying-wubu | 160 |
| parry | 140 |
| strike | 140 |
| piaomiao-zhang | 140 |
| sword | 160 |
| tianyu-qijian | 160 |
| literate | 180 |
| martial-cognize | 120 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
