### 2.87 红花会 (Honghua Society) — 常赫志 (Chang Hezhi)

**师父**：常赫志
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_chang1")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/chang1.c`

#### 加入条件 (`apprentice` 块)

- LPC `chang1.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=5000`；`honghua-xinfa>=50`；满足后 `command("recruit " + ob->query("id"))` 收徒。

> 常赫志为红花会五当家（gen=4），收徒门槛中等（shen>=5000，honghua-xinfa>=50，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，12 项）。

#### 常赫志 (honghua_chang1) 自身武功 (LPC `honghua/chang1.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| honghua-xinfa (红花心法) | 140 |
| qingcheng-neigong (青城内功) | 140 |
| strike (掌法) | 160 |
| heisha-zhang (黑砂掌) | 160 |
| dodge (轻功) | 160 |
| yanzi-chuanyun (燕子穿云) | 160 |
| sword (剑法) | 140 |
| songfeng-jian (松风剑法) | 140 |
| parry (招架) | 160 |
| martial-cognize (武学修养) | 120 |
| literate (读书写字) | 140 |

#### 不可学习 (no_teach)

- `qingcheng-neigong (青城内功)` — LPC `set("no_teach/qingcheng-neigong")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `催魂掌` → `ask_skill1()`（`heisha-zhang/cui`）

---

### 2.88 红花会 (Honghua Society) — 常伯志 (Chang Bozhi)

**师父**：常伯志
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_chang2")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/chang2.c`

#### 加入条件 (`apprentice` 块)

- LPC `chang2.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=-1000`；满足后 `command("recruit " + ob->query("id"))` 收徒。

> 常伯志为红花会六当家（gen=4），收徒门槛低（shen>=-1000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，12 项）。

#### 常伯志 (honghua_chang2) 自身武功 (LPC `honghua/chang2.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| honghua-xinfa (红花心法) | 140 |
| qingcheng-neigong (青城内功) | 140 |
| strike (掌法) | 160 |
| heisha-zhang (黑砂掌) | 160 |
| dodge (轻功) | 160 |
| yanzi-chuanyun (燕子穿云) | 160 |
| sword (剑法) | 140 |
| songfeng-jian (松风剑法) | 140 |
| parry (招架) | 160 |
| martial-cognize (武学修养) | 120 |
| literate (读书写字) | 140 |

#### 不可学习 (no_teach)

- `qingcheng-neigong (青城内功)` — LPC `set("no_teach/qingcheng-neigong")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.89 红花会 (Honghua Society) — 蒋四根 (Jiang Sigen)

**师父**：蒋四根
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_jiang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/jiang.c`

#### 加入条件 (`apprentice` 块)

- LPC `jiang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=-1000`；满足后收徒。继承 `F_GUARDER`。

> 蒋四根为红花会十三当家（gen=4），收徒门楼最低（shen>=-1000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，11 项）。

#### 蒋四根 (honghua_jiang) 自身武功 (LPC `honghua/jiang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| honghua-xinfa (红花心法) | 100 |
| unarmed (拳脚) | 100 |
| changquan (太祖长拳) | 100 |
| dodge (轻功) | 100 |
| yanzi-chuanyun (燕子穿云) | 100 |
| staff (杖法) | 120 |
| fengmo-zhang (疯魔杖法) | 120 |
| parry (招架) | 100 |
| martial-cognize (武学修养) | 60 |
| literate (读书写字) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.90 红花会 (Honghua Society) — 骆冰 (Luo Bing)

**师父**：骆冰
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_luo")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/luo.c`

#### 加入条件 (`apprentice` 块)

- LPC `luo.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=-1000`；满足后收徒。

> 骆冰为红花会十一当家（gen=4，女性），收徒门楼最低（shen>=-1000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，11 项）。

#### 骆冰 (honghua_luo) 自身武功 (LPC `honghua/luo.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| honghua-xinfa (红花心法) | 120 |
| unarmed (拳脚) | 120 |
| changquan (太祖长拳) | 120 |
| dodge (轻功) | 140 |
| yanzi-chuanyun (燕子穿云) | 140 |
| blade (刀法) | 140 |
| hanwang-qingdao (汉王青刀) | 140 |
| parry (招架) | 120 |
| martial-cognize (武学修养) | 100 |
| literate (读书写字) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `刀影重重` → `ask_skill1()`（`hanwang-qingdao/ying`）

---

### 2.91 红花会 (Honghua Society) — 石双英 (Shi Shuangying)

**师父**：石双英
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_shi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/shi.c`

#### 加入条件 (`apprentice` 块)

- LPC `shi.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`**，直接拒绝：
  `command("hmm")` + `command("say 你不收徒，你找其余当家的吧。")`；不收任何徒弟。

> 石双英为红花会十二当家（gen=4），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，11 项）。

#### 石双英 (honghua_shi) 自身武功 (LPC `honghua/shi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| honghua-xinfa (红花心法) | 100 |
| unarmed (拳脚) | 100 |
| changquan (太祖长拳) | 100 |
| dodge (轻功) | 100 |
| yanzi-chuanyun (燕子穿云) | 100 |
| staff (杖法) | 120 |
| fengmo-zhang (疯魔杖法) | 120 |
| parry (招架) | 100 |
| martial-cognize (武学修养) | 60 |
| literate (读书写字) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.92 红花会 (Honghua Society) — 文泰来 (Wen Tailai)

**师父**：文泰来
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_wen")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/wen.c`

#### 加入条件 (`apprentice` 块)

- LPC `wen.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=10000`；`combat_exp>=150000`；`honghua-xinfa>=60`；满足后收徒。继承 `F_QUESTER`、`F_GUARDER`。

> 文泰来为红花会四当家（gen=4），收徒门槛较高（shen>=10000，exp>=150000，honghua-xinfa>=60，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，12 项）。

#### 文泰来 (honghua_wen) 自身武功 (LPC `honghua/wen.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 200 |
| honghua-xinfa (红花心法) | 200 |
| tianchi-neigong (天池内功) | 200 |
| strike (掌法) | 220 |
| benlei-zhang (霹雳奔雷掌) | 220 |
| dodge (轻功) | 200 |
| hanwang-qingdao (汉王青刀) | 200 |
| blade (刀法) | 200 |
| yanzi-chuanyun (燕子穿云) | 200 |
| parry (招架) | 200 |
| martial-cognize (武学修养) | 180 |
| literate (读书写字) | 150 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `雷霆万钧` → `ask_skill1()`（`benlei-zhang/lei`）

---

### 2.93 红花会 (Honghua Society) — 无尘道长 (Wu Chen Daozhang)

**师父**：无尘道长
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块，仅 via `coagents`/`allowed_master_ids`/`require_master_ids` 引用，room ID 待 clone_lib.ucl 与 room 文件核对）
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/wuchen.c`

#### 加入条件 (`apprentice` 块)

- LPC `wuchen.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=20000`；`combat_exp>=350000`；`honghua-xinfa>=80`；`sword>=80`；满足后收徒。继承 `F_COAGENT`。

> 无尘道长为红花会二当家（gen=4，道士），收徒门槛高（shen>=20000，exp>=350000，honghua-xinfa>=80，sword>=80，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项）。

#### 无尘道长 (honghua/wuchen) 自身武功 (LPC `honghua/wuchen.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| honghua-xinfa (红花心法) | 240 |
| tianchi-neigong (天池内功) | 240 |
| unarmed (拳脚) | 260 |
| lianhuan-mizongtui (连环迷踪腿) | 260 |
| dodge (轻功) | 260 |
| yanzi-chuanyun (燕子穿云) | 240 |
| zhuihun-jian (追魂夺命剑) | 260 |
| parry (招架) | 240 |
| sword (剑法) | 260 |
| taoism (道学心法) | 150 |
| martial-cognize (武学修养) | 220 |
| literate (读书写字) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `夺命连环` → `ask_skill1()`（`lianhuan-mizongtui/lian`）
  2. `追魂夺命` → `ask_skill2()`（`zhuihun-jian/zhui`）
  3. `诛天刹神` → `ask_skill3()`（`zhuihun-jian/zhu`）

---

### 2.94 红花会 (Honghua Society) — 杨成协 (Yang Chengxie)

**师父**：杨成协
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_yang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/yang.c`

#### 加入条件 (`apprentice` 块)

- LPC `yang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=-1000`；满足后收徒。继承 `F_GUARDER`。

> 杨成协为红花会八当家（gen=4），收徒门楼最低（shen>=-1000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，11 项）。

#### 杨成协 (honghua_yang) 自身武功 (LPC `honghua/yang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| honghua-xinfa (红花心法) | 120 |
| unarmed (拳脚) | 120 |
| changquan (太祖长拳) | 120 |
| dodge (轻功) | 120 |
| yanzi-chuanyun (燕子穿云) | 120 |
| staff (杖法) | 140 |
| fengmo-zhang (疯魔杖法) | 140 |
| parry (招架) | 120 |
| martial-cognize (武学修养) | 100 |
| literate (读书写字) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.95 红花会 (Honghua Society) — 余鱼同 (Yu Yutong)

**师父**：余鱼同
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_yu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/yu.c`

#### 加入条件 (`apprentice` 块)

- LPC `yu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  随后直接拒绝：`command("en")` + `command("说 我不收徒，你找其余几位当家的好了。")`；不收任何徒弟。

> 余鱼同为红花会十四当家（gen=4，书生），不收徒弟（先通过 `permit_recruit` 再拒绝）。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项）。

#### 余鱼同 (honghua_yu) 自身武功 (LPC `honghua/yu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| taiji-shengong (太极神功) | 140 |
| unarmed (拳脚) | 140 |
| xuangong-quan (无极玄功拳) | 140 |
| dodge (轻功) | 140 |
| tiyunzong (体云纵) | 140 |
| sword (剑法) | 140 |
| rouyun-jian (柔云剑法) | 140 |
| parry (招架) | 140 |
| throwing (暗器) | 140 |
| furong-jinzhen (芙蓉金针) | 140 |
| martial-cognize (武学修养) | 100 |
| literate (读书写字) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.96 红花会 (Honghua Society) — 赵半山 (Zhao Banshan)

**师父**：赵半山
**位置**：红花会（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_zhao")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/zhao.c`

#### 加入条件 (`apprentice` 块)

- LPC `zhao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=15000`；`combat_exp>=200000`；`honghua-xinfa>=80`；满足后收徒。继承 `F_COAGENT`。

> 赵半山为红花会三当家（gen=4），收徒门槛较高（shen>=15000，exp>=200000，honghua-xinfa>=80，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，14 项）。

#### 赵半山 (honghua_zhao) 自身武功 (LPC `honghua/zhao.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| honghua-xinfa (红花心法) | 220 |
| tianchi-neigong (天池内功) | 220 |
| unarmed (拳脚) | 220 |
| dodge (轻功) | 220 |
| yanzi-chuanyun (燕子穿云) | 220 |
| taiji-jian (太极剑) | 220 |
| taiji-quan (太极拳) | 220 |
| parry (招架) | 220 |
| sword (剑法) | 220 |
| throwing (暗器) | 240 |
| huilong-bifa (回龙璧法) | 240 |
| martial-cognize (武学修养) | 200 |
| literate (读书写字) | 200 |

#### 不可学习 (no_teach)

- `taiji-jian (太极剑)` — LPC `set("no_teach/taiji-jian")` 确认。
- `taiji-quan (太极拳)` — LPC `set("no_teach/taiji-quan")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `回龙璧` → `ask_bi()`（`— (ask_bi 物品授予，非武功授予)`）
  2. `掌藏龙` → `ask_skill1()`（`huilong-bifa/cang`）

---
