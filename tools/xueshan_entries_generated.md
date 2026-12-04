### 2.97 大轮寺 (Xueshan / Great Wheel Temple) — 达尔巴 (Da Erba)

**师父**：达尔巴
**位置**：大轮寺（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xueshan_daerba")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xueshan/daerba.c`

#### 加入条件 (`apprentice` 块)

- LPC `daerba.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`gender == 男性`；`class == bonze`；`shen <= -3000`（`shen > -3000` 即拒绝）；`mizong-neigong >= 50`；`lamaism >= 30`；满足后 `command("recruit " + ob->query("id"))` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`gender=男性`，`require_class=bonze`，`max_shen=-3000`，`min_skills={mizong_neigong=50, lamaism=30}`。

> 达尔巴为金轮法王大弟子（gen=2，弟子），收徒门槛中等（shen<=-3000，需出家男性，mizong-neigong>=50，lamaism>=30，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force | 60 | 2 |
| mizong_neigong | 60 | 3 |
| lamaism | 60 | 2 |
| dodge | 60 | 2 |
| shenkong_xing | 60 | 3 |
| hammer | 60 | 2 |
| dali_chu | 60 | 3 |
| parry | 60 | 2 |
| xiangmo_chu | 60 | 3 |
| hand | 60 | 2 |
| dashou_yin | 60 | 3 |
| cuff | 60 | 2 |
| yujiamu_quan | 60 | 3 |
| sanscrit | 60 | 2 |
| literate | 60 | 2 |
| martial_cognize | 60 | 2 |

#### 达尔巴 (xueshan_daerba) 自身武功 (LPC `xueshan/daerba.c`)

| 武功 | 等级 |
|------|------|
| force | 180 |
| mizong-neigong | 180 |
| dodge | 160 |
| shenkong-xing | 160 |
| hammer | 180 |
| dali-chu | 160 |
| xiangmo-chu | 180 |
| hand | 160 |
| dashou-yin | 160 |
| cuff | 160 |
| yujiamu-quan | 160 |
| parry | 160 |
| lamaism | 180 |
| literate | 100 |
| sanscrit | 200 |
| martial-cognize | 160 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `轰雷万钧` → `ask_skill1()`（`dali-chu/hong`） —— 贡献度>=100，善恶(shen)<=-3000，force>=120，dali_chu(无上大力杵)>=80，消耗贡献度100
  2. `镇魂舞` → `ask_skill2()`（`xiangmo-chu/zhen`） —— 贡献度>=200，善恶(shen)<=-6000，force>=150，xiangmo_chu(金刚降魔杵)>=100，消耗贡献度200

---

### 2.98 大轮寺 (Xueshan / Great Wheel Temple) — 霍都 (Huo Du)

**师父**：霍都
**位置**：大轮寺（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xueshan_huodu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xueshan/huodu.c`

#### 加入条件 (`apprentice` 块)

- LPC `huodu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`gender != 女性` 且 `gender == 男性`（即男性）；`class == bonze`；`shen <= -5000`（`shen > -5000` 即拒绝）；`mizong-neigong >= 50`；满足后 `command("recruit " + ob->query("id"))` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`gender=男性`，`require_class=bonze`，`max_shen=-5000`，`min_skills={mizong_neigong=50}`。

> 霍都为金轮法王二弟子（gen=2，弟子），收徒门槛中等（shen<=-5000，需出家男性，mizong-neigong>=50，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force | 60 | 2 |
| mizong_neigong | 60 | 3 |
| lamaism | 60 | 2 |
| dodge | 60 | 2 |
| shenkong_xing | 60 | 3 |
| dagger | 60 | 2 |
| finger | 60 | 3 |
| poxu_daxuefa | 60 | 3 |
| sword | 60 | 2 |
| mingwang_jian | 60 | 3 |
| hand | 60 | 2 |
| dashou_yin | 60 | 3 |
| cuff | 60 | 2 |
| yujiamu_quan | 60 | 3 |
| sanscrit | 60 | 2 |
| literate | 60 | 2 |
| martial_cognize | 60 | 2 |

#### 霍都 (xueshan_huodu) 自身武功 (LPC `xueshan/huodu.c`)

| 武功 | 等级 |
|------|------|
| force | 180 |
| mizong-neigong | 180 |
| dodge | 160 |
| shenkong-xing | 160 |
| dagger | 180 |
| finger | 180 |
| poxu-daxuefa | 180 |
| sword | 160 |
| mingwang-jian | 160 |
| hand | 160 |
| dashou-yin | 160 |
| cuff | 160 |
| yujiamu-quan | 160 |
| parry | 160 |
| lamaism | 180 |
| literate | 100 |
| sanscrit | 100 |
| martial-cognize | 160 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `破元通虚` → `ask_skill1()`（`poxu-daxuefa/tong`） —— 贡献度>=400，善恶(shen)<=-10000，force>=160，poxu_daxuefa(破虚打穴法)>=120，消耗贡献度400

---

### 2.99 大轮寺 (Xueshan / Great Wheel Temple) — 嘉木活佛 (Jia Mu Huofo)

**师父**：嘉木活佛
**位置**：大轮寺（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xueshan_jiamu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xueshan/jiamu.c`

#### 加入条件 (`apprentice` 块)

- LPC `jiamu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；随后直接拒绝：`command("say 贫僧只研佛法，并不收徒。")`；不收任何徒弟。
  UCL `apprentice` 块：`deny_all=true`，`deny_msg="贫僧只研佛法，并不收徒。"`。ex 端 `apprentice` 块应标记为不可收徒。

> 嘉木活佛为大轮寺高僧（gen=2，弟子），**不收徒弟**（先通过 `permit_recruit` 再拒绝），仅开放「剃度/出家」入门话题。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授武功（仅开放「剃度/出家」入门话题）。

#### 嘉木活佛 (xueshan_jiamu) 自身武功 (LPC `xueshan/jiamu.c`)

| 武功 | 等级 |
|------|------|
| force | 180 |
| mizong-neigong | 180 |
| dodge | 160 |
| shenkong-xing | 160 |
| hammer | 160 |
| dali-chu | 160 |
| xiangmo-chu | 160 |
| hand | 180 |
| dashou-yin | 180 |
| cuff | 180 |
| yujiamu-quan | 180 |
| parry | 180 |
| lamaism | 200 |
| literate | 200 |
| sanscrit | 200 |
| martial-cognize | 180 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `剃度` → 入门/剃度话题（`for_join`，非武功绝招）
  2. `出家` → 入门/剃度话题（`for_join`，非武功绝招）

---

### 2.100 大轮寺 (Xueshan / Great Wheel Temple) — 拉章活佛 (La Zhang Huofo)

**师父**：拉章活佛
**位置**：大轮寺（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xueshan_lazhang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xueshan/lazhang.c`

#### 加入条件 (`apprentice` 块)

- LPC `lazhang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；随后直接拒绝：`command("say 贫僧只研佛法，并不收徒。")`；不收任何徒弟。
  UCL `apprentice` 块：`deny_all=true`，`deny_msg="贫僧只研佛法，并不收徒。"`。ex 端 `apprentice` 块应标记为不可收徒。

> 拉章活佛为大轮寺高僧（gen=2，弟子），**不收徒弟**（先通过 `permit_recruit` 再拒绝），仅开放「剃度/出家」入门话题。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授武功（仅开放「剃度/出家」入门话题）。

#### 拉章活佛 (xueshan_lazhang) 自身武功 (LPC `xueshan/lazhang.c`)

| 武功 | 等级 |
|------|------|
| force | 180 |
| mizong-neigong | 180 |
| dodge | 160 |
| shenkong-xing | 160 |
| hammer | 160 |
| dali-chu | 160 |
| xiangmo-chu | 160 |
| hand | 180 |
| dashou-yin | 180 |
| cuff | 180 |
| yujiamu-quan | 180 |
| parry | 180 |
| lamaism | 200 |
| literate | 200 |
| sanscrit | 200 |
| martial-cognize | 180 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `剃度` → 入门/剃度话题（`for_join`，非武功绝招）
  2. `出家` → 入门/剃度话题（`for_join`，非武功绝招）

---

### 2.101 大轮寺 (Xueshan / Great Wheel Temple) — 萨木活佛 (Sa Mu Huofo)

**师父**：萨木活佛
**位置**：大轮寺（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xueshan_samu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xueshan/samu.c`

#### 加入条件 (`apprentice` 块)

- LPC `samu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；随后直接拒绝：`command("say 贫僧只研佛法，并不收徒。")`；不收任何徒弟。
  UCL `apprentice` 块：`deny_all=true`，`deny_msg="贫僧只研佛法，并不收徒。"`。ex 端 `apprentice` 块应标记为不可收徒。

> 萨木活佛为大轮寺高僧（gen=2，弟子），**不收徒弟**（先通过 `permit_recruit` 再拒绝），仅开放「剃度/出家」入门话题。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授武功（仅开放「剃度/出家」入门话题）。

#### 萨木活佛 (xueshan_samu) 自身武功 (LPC `xueshan/samu.c`)

| 武功 | 等级 |
|------|------|
| force | 180 |
| mizong-neigong | 180 |
| dodge | 160 |
| shenkong-xing | 160 |
| hammer | 160 |
| dali-chu | 160 |
| xiangmo-chu | 160 |
| hand | 180 |
| dashou-yin | 180 |
| cuff | 180 |
| yujiamu-quan | 180 |
| parry | 180 |
| lamaism | 200 |
| literate | 200 |
| sanscrit | 200 |
| martial-cognize | 180 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `剃度` → 入门/剃度话题（`for_join`，非武功绝招）
  2. `出家` → 入门/剃度话题（`for_join`，非武功绝招）

---
