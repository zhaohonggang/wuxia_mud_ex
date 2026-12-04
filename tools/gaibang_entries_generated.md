### 2.66 丐帮 (Gaibang) — 阿大

**师父**：阿大 (A Da)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_ada")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/ada.c`

#### 加入条件 (`apprentice` 块)

- LPC `ada.c` **无 `permit_recruit` 调用**，直接拒绝所有弟子：`command("hmm")` + `command("say 走开，我不收徒。")`；不收任何徒弟。

> 阿大为丐帮四大长老之首（gen=17），八臂神剑方东白，不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，19 项，等级 200–300）。

#### 阿大 (gaibang_ada) 自身武功 (LPC `ada.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 300 |
| jiaohua-neigong (叫花内功) | 280 |
| huntian-qigong (混天气功) | 300 |
| dodge (轻功) | 280 |
| feiyan-zoubi (飞燕走壁) | 280 |
| sword (剑法) | 300 |
| guanri-jian (观日剑法) | 300 |
| pichen-jian (辟尘剑法) | 300 |
| parry (招架) | 280 |
| unarmed (拳脚) | 280 |
| changquan (太祖长拳) | 280 |
| staff (杖法) | 280 |
| jiaohua-bangfa (叫花棒法) | 280 |
| dagou-bang (打狗棒法) | 280 |
| strike (掌法) | 280 |
| xianglong-zhang (降龙十八掌) | 280 |
| begging (叫化绝活) | 200 |
| checking (道听途说) | 200 |
| martial-cognize (武学修养) | 300 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 (`ask_skill1`–`ask_skill3`)

- 阿大开放 3 项绝招授予（均通过 `ask_*` 函数，**无 `MASTER_D->teach_pfm` 管道），要求丐帮家族且 `master_id` 为 `ma dayuan`/`hong qigong` 或 `beggarlvl>=7`：

  1. `傲尘剑` → `ask_skill1()`（`pichen-jian`）：要求 `gongxian>=300`、`pichen-jian>=100`、`pichen-jian>=1`；授 `can_perform/pichen-jian/ao`，消耗 `gongxian=300`，并 `me->improve_skill("sword", 1500000)`、`me->improve_skill("pichen-jian", 1500000)`、`me->improve_skill("martial-cognize", 1500000)`。
  2. `焚阳剑` → `ask_skill2()`（`guanri-jian`）：要求 `gongxian>=1200`、`guanri-jian>=150`、`guanri-jian>=1`、`max_neili>=2000`；授 `can_perform/guanri-jian/fen`，消耗 `gongxian=1200`。
  3. `观日神诀` → `ask_skill3()`（`guanri-jian`）：要求 `gongxian>=3000`、`guanri-jian>=280`、`guanri-jian>=1`、`max_neili>=5000`；授 `can_perform/guanri-jian/guan`，消耗 `gongxian=3000`。

> `recognize_apprentice` 单独开放 `sword`/`guanri-jian`/`pichen-jian` 学习权限，要求本帮家族且（`master_id` 为 ma dayuan/hong qigong 或 `beggarlvl>=7`），`sword>179` 时拒绝。

---

### 2.67 丐帮 (Gaibang) — 白世镜

**师父**：白世镜 (Bai Shijing)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_bai")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/bai.c`

#### 加入条件 (`apprentice` 块)

- LPC `bai.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`combat_exp>=120000`；`shen>=20000`；`family/beggarlvl>=4`；`force>=90`；
  满足后 `command("recruit ...")` 收徒，并同步 `class` 为 `beggar` 与保留 `beggarlvl`/`title`。

> 白世镜为丐帮传功长老、九袋长老（gen=18），收徒门槛中等（exp>=120000，shen>=20000，beggarlvl>=4，force>=90）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，18 项，等级 180–250）。

#### 白世镜 (gaibang_bai) 自身武功 (LPC `bai.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| jiaohua-neigong (叫花内功) | 180 |
| huntian-qigong (混天气功) | 220 |
| dodge (轻功) | 220 |
| feiyan-zoubi (飞燕走壁) | 220 |
| unarmed (拳脚) | 200 |
| changquan (太祖长拳) | 200 |
| jueming-tui (绝命腿) | 200 |
| strike (掌法) | 200 |
| tongchui-zhang (铜锤掌法) | 200 |
| hand (手法) | 240 |
| chansi-shou (缠丝擒拿手) | 240 |
| parry (招架) | 200 |
| staff (杖法) | 220 |
| jiaohua-bangfa (叫花棒法) | 220 |
| begging (叫化绝活) | 250 |
| checking (道听途说) | 250 |
| literate (读书写字) | 180 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 (`ask_skill1`)

- 白世镜开放 1 项绝招授予：`缠丝擒拿` → `ask_skill1()`（`chansi-shou/qin`），要求 `family/family_name == "丐帮"`、`chansi-shou>=1`、`gongxian>=400`、`shen>=30000`、`chansi-shou>=120`、`force>=150`；授 `can_perform/chansi-shou/qin`，消耗 `gongxian=400`，并 `improve_skill("hand",1500000)`、`improve_skill("chansi-shou",1500000)`、`improve_skill("martial-cognize",1500000)`。

---

### 2.68 丐帮 (Gaibang) — 简长老

**师父**：简长老 (Jian Zhanglao)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_jian")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/jian.c`

#### 加入条件 (`apprentice` 块)

- LPC `jian.c` **无 `permit_recruit` 调用**，直接拒绝所有弟子：`command("hmm")` + `command("say 老夫不收徒弟，你还是请回吧。")`；不收任何徒弟。

> 简长老为丐帮执法长老、九袋长老（gen=18），代帮主执掌法刀及青竹令，不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，17 项，等级 200–260）。

#### 简长老 (gaibang_jian) 自身武功 (LPC `jian.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| jiaohua-neigong (叫花内功) | 220 |
| huntian-qigong (混天气功) | 240 |
| dodge (轻功) | 220 |
| feiyan-zoubi (飞燕走壁) | 220 |
| unarmed (拳脚) | 220 |
| changquan (太祖长拳) | 220 |
| jueming-tui (绝命腿) | 220 |
| strike (掌法) | 220 |
| tongchui-zhang (铜锤掌法) | 220 |
| parry (招架) | 220 |
| staff (杖法) | 240 |
| jiaohua-bangfa (叫花棒法) | 220 |
| fumo-zhang (二十四路伏魔杖) | 220 |
| begging (叫化绝活) | 260 |
| checking (道听途说) | 260 |
| literate (读书写字) | 200 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry` `ask_me`)

- 简长老：无 `ask_*` 绝招授予。`inquiry` 中包含 `青竹令`（→ `ask_me()`），用于帮派升袋/挑战机制（检查 `gongxian`、`beggarlvl`、是否已有青竹令、`have_ling` 冷却），**不授任何武功**，纯文回答。

---

### 2.69 丐帮 (Gaibang) — 黎生

**师父**：黎生 (Li Sheng)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_li")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/li.c`

#### 加入条件 (`apprentice` 块)

- LPC `li.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=0`（为非作歹者拒绝）；满足后 `command("recruit ...")` 收徒，并同步 `class` 为 `beggar` 与保留 `beggarlvl`/`title`。

> 黎生为丐帮八袋弟子（gen=19），行侠仗义，收徒门槛最低（仅 shen>=0，无 exp/force/beggarlvl 要求，但需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，18 项，等级 140–200）。

#### 黎生 (gaibang_li) 自身武功 (LPC `li.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| huntian-qigong (混天气功) | 140 |
| jiaohua-neigong (叫花内功) | 160 |
| dodge (轻功) | 160 |
| feiyan-zoubi (飞燕走壁) | 160 |
| staff (杖法) | 140 |
| jiaohua-bangfa (叫花棒法) | 140 |
| unarmed (拳脚) | 140 |
| changquan (太祖长拳) | 140 |
| jueming-tui (绝命腿) | 140 |
| strike (掌法) | 160 |
| shenlong-baiwei (神龙摆尾) | 160 |
| tongchui-zhang (铜锤掌法) | 160 |
| parry (招架) | 160 |
| begging (叫化绝活) | 200 |
| checking (道听途说) | 200 |
| literate (读书写字) | 140 |
| martial-cognize (武学修养) | 160 |

#### 不可学习 (no_teach)

- `shenlong-baiwei (神龙摆尾)` — LPC `set("no_teach/shenlong-baiwei")` 确认（JSON 抽取为 `[]`，已手工校对）。
- `huntian-qigong (混天气功)` — LPC `set("no_teach/huntian-qigong")` 确认（JSON 抽取为 `[]`，已手工校对）。


#### 绝招授予 (`ask_skill1` / `ask_skill2`)

- 黎生开放 2 项绝招授予（均通过 `ask_*` 函数，**无 `MASTER_D->teach_pfm` 管道），要求丐帮家族：

  1. `五丁开山` → `ask_skill1()`（`tongchui-zhang/kai`）：要求 `gongxian>=100`、`shen>=1000`、`tongchui-zhang>=80`、`tongchui-zhang>=1`、`force>=90`；授 `can_perform/tongchui-zhang/kai`，消耗 `gongxian=100`，并 `improve_skill("strike",1500000)`、`improve_skill("tongchui-zhang",1500000)`、`improve_skill("martial-cognize",1500000)`。
  2. `绝命一踢` → `ask_skill2()`（`jueming-tui/jue`）：要求 `gongxian>=150`、`shen>=3000`、`jueming-tui>=80`、`jueming-tui>=1`、`force>=100`；授 `can_perform/jueming-tui/jue`，消耗 `gongxian=150`，并 `improve_skill("unarmed",1500000)`、`improve_skill("jueming-tui",1500000)`、`improve_skill("martial-cognize",1500000)`。

---

### 2.70 丐帮 (Gaibang) — 梁长老

**师父**：梁长老 (Liang Zhanglao)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_liang")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/liang.c`

#### 加入条件 (`apprentice` 块)

- LPC `liang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后直接拒绝：`command("hmm")` + `command("say 老夫只负责给低袋弟子传功，并不收徒。")`；不收任何徒弟。

> 梁长老为丐帮传功长老、九袋长老（gen=18），只负责给低袋弟子传功，不收徒。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，18 项，等级 220–280）。

#### 梁长老 (gaibang_liang) 自身武功 (LPC `liang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| jiaohua-neigong (叫花内功) | 220 |
| huntian-qigong (混天气功) | 240 |
| dodge (轻功) | 240 |
| feiyan-zoubi (飞燕走壁) | 240 |
| unarmed (拳脚) | 240 |
| changquan (太祖长拳) | 220 |
| jueming-tui (绝命腿) | 240 |
| strike (掌法) | 240 |
| tongchui-zhang (铜锤掌法) | 240 |
| parry (招架) | 240 |
| staff (杖法) | 240 |
| dagou-bang (打狗棒法) | 240 |
| jiaohua-bangfa (叫花棒法) | 240 |
| begging (叫化绝活) | 280 |
| checking (道听途说) | 280 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 240 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry`)

- 梁长老：无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.71 丐帮 (Gaibang) — 鲁有脚

**师父**：鲁有脚 (Lu Youjiao)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_lu")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/lu.c`

#### 加入条件 (`apprentice` 块)

- LPC `lu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`combat_exp>=150000`；`shen>=20000`；`family/beggarlvl>=4`；`force>=120`；
  满足后 `command("recruit ...")` 收徒，并同步 `class` 为 `beggar` 与保留 `beggarlvl`/`title`。

> 鲁有脚为丐帮掌棒龙头、九袋长老（gen=18），收徒门槛中等偏高（exp>=150000，shen>=20000，beggarlvl>=4，force>=120）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，21 项，等级 200–280）。

#### 鲁有脚 (gaibang_lu) 自身武功 (LPC `lu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| jiaohua-neigong (叫花内功) | 220 |
| huntian-qigong (混天气功) | 240 |
| dodge (轻功) | 240 |
| feiyan-zoubi (飞燕走壁) | 240 |
| unarmed (拳脚) | 240 |
| changquan (太祖长拳) | 220 |
| jueming-tui (绝命腿) | 240 |
| strike (掌法) | 240 |
| tongchui-zhang (铜锤掌法) | 240 |
| zhenjing-baili (震惊百里) | 200 |
| qianlong-wuyong (潜龙勿用) | 200 |
| hongjian-yulu (鸿渐于陆) | 200 |
| parry (招架) | 240 |
| staff (杖法) | 240 |
| dagou-bang (打狗棒法) | 240 |
| jiaohua-bangfa (叫花棒法) | 240 |
| begging (叫化绝活) | 280 |
| checking (道听途说) | 280 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 240 |

#### 不可学习 (no_teach)

- `dagou-bang (打狗棒法)` — LPC `set("no_teach/dagou-bang")` 确认（JSON 抽取为 `[]`，已手工校对）。
- `zhenjing-baili (震惊百里)` — LPC `set("no_teach/zhenjing-baili")` 确认（JSON 抽取为 `[]`，已手工校对）。
- `qianlong-wuyong (潜龙勿用)` — LPC `set("no_teach/qianlong-wuyong")` 确认（JSON 抽取为 `[]`，已手工校对）。
- `hongjian-yulu (鸿渐于陆)` — LPC `set("no_teach/hongjian-yulu")` 确认（JSON 抽取为 `[]`，已手工校对）。


#### 绝招授予 / 杂项问询 (`inquiry`)

- 鲁有脚：无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.72 丐帮 (Gaibang) — 马大元

**师父**：马大元 (Ma Dayuan)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_ma")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/ma.c`

#### 加入条件 (`apprentice` 块)

- LPC `ma.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`combat_exp>=200000`；`shen>=30000`；`family/beggarlvl>=5`；`str>=26`；`force>=150`；
  满足后 `command("recruit ...")` 收徒，并同步 `class` 为 `beggar` 与保留 `beggarlvl`/`title`。

> 马大元为丐帮副帮主、铁爪锁喉（gen=18），收徒门槛最高（exp>=200000，shen>=30000，beggarlvl>=5，str>=26，force>=150）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，22 项，等级 200–280）。

#### 马大元 (gaibang_ma) 自身武功 (LPC `ma.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| jiaohua-neigong (叫花内功) | 220 |
| huntian-qigong (混天气功) | 240 |
| dodge (轻功) | 240 |
| feiyan-zoubi (飞燕走壁) | 240 |
| unarmed (拳脚) | 200 |
| changquan (太祖长拳) | 200 |
| jueming-tui (绝命腿) | 200 |
| claw (爪法) | 240 |
| da-qinna (大擒拿) | 220 |
| xiao-qinna (小擒拿) | 220 |
| suohou-gong (锁喉功) | 240 |
| strike (掌法) | 200 |
| tongchui-zhang (铜锤掌法) | 200 |
| parry (招架) | 240 |
| staff (杖法) | 240 |
| dagou-bang (打狗棒法) | 240 |
| jiaohua-bangfa (叫花棒法) | 240 |
| begging (叫化绝活) | 280 |
| checking (道听途说) | 280 |
| literate (读书写字) | 260 |
| martial-cognize (武学修养) | 240 |

#### 不可学习 (no_teach)

- `dagou-bang (打狗棒法)` — LPC `set("no_teach/dagou-bang")` 确认（JSON 抽取为 `[]`，已手工校对）。


#### 绝招授予 (`ask_skill1`)

- 马大元开放 1 项绝招授予：`铁爪锁喉` → `ask_skill1()`（`suohou-gong/suo`），要求 `family/family_name == "丐帮"`、`suohou-gong>=1`、`gongxian>=400`、`shen>=20000`、`suohou-gong>=150`；授 `can_perform/suohou-gong/suo`，消耗 `gongxian=400`，并 `improve_skill("claw",1500000)`、`improve_skill("suohou-gong",1500000)`、`improve_skill("martial-cognize",1500000)`。

---

### 2.73 丐帮 (Gaibang) — 彭有敬

**师父**：彭有敬 (Peng Youjing)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_peng")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/peng.c`

#### 加入条件 (`apprentice` 块)

- LPC `peng.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`combat_exp>=130000`；`family/beggarlvl>=4`；`force>=90`；
  满足后 `command("recruit ...")` 收徒，并同步 `class` 为 `beggar` 与保留 `beggarlvl`/`title`。

> 彭有敬为丐帮净衣派首领、掌钵龙头、九袋长老（gen=18），收徒门槛中等（exp>=130000，beggarlvl>=4，force>=90，无 shen 要求）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，17 项，等级 180–250）。

#### 彭有敬 (gaibang_peng) 自身武功 (LPC `peng.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| jiaohua-neigong (叫花内功) | 180 |
| huntian-qigong (混天气功) | 220 |
| dodge (轻功) | 220 |
| feiyan-zoubi (飞燕走壁) | 220 |
| unarmed (拳脚) | 200 |
| changquan (太祖长拳) | 200 |
| jueming-tui (绝命腿) | 200 |
| strike (掌法) | 200 |
| tongchui-zhang (铜锤掌法) | 200 |
| parry (招架) | 220 |
| staff (杖法) | 240 |
| jiaohua-bangfa (叫花棒法) | 220 |
| fengmo-zhang (疯魔杖法) | 240 |
| mihun-dafa (迷魂大法) | 200 |
| begging (叫化绝活) | 250 |
| checking (道听途说) | 250 |
| literate (读书写字) | 180 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- `mihun-dafa (迷魂大法)` — LPC `set("no_teach/mihun-dafa")` 确认（JSON 抽取为 `[]`，已手工校对）。


#### 绝招授予 (`ask_skill1`)

- 彭有敬开放 1 项绝招授予：`群魔乱舞` → `ask_skill1()`（`fengmo-zhang/luan`），要求 `family/family_name == "丐帮"`、`fengmo-zhang>=1`、`gongxian>=400`、`fengmo-zhang>=120`、`force>=150`；授 `can_perform/fengmo-zhang/luan`，消耗 `gongxian=400`，并 `improve_skill("staff",1500000)`、`improve_skill("fengmo-zhang",1500000)`、`improve_skill("martial-cognize",1500000)`。

---

### 2.74 丐帮 (Gaibang) — 吴长风

**师父**：吴长风 (Wu Changfeng)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_wu")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/wu.c`

#### 加入条件 (`apprentice` 块)

- LPC `wu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`combat_exp>=120000`；`shen>=20000`；`family/beggarlvl>=4`；`force>=90`；
  满足后 `command("recruit ...")` 收徒，并同步 `class` 为 `beggar` 与保留 `beggarlvl`/`title`。

> 吴长风为丐帮大勇长老、九袋长老（gen=18），收徒门槛中等（exp>=120000，shen>=20000，beggarlvl>=4，force>=90）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，20 项，等级 180–250）。

#### 吴长风 (gaibang_wu) 自身武功 (LPC `wu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| jiaohua-neigong (叫花内功) | 220 |
| huntian-qigong (混天气功) | 240 |
| dodge (轻功) | 220 |
| feiyan-zoubi (飞燕走壁) | 220 |
| unarmed (拳脚) | 180 |
| changquan (太祖长拳) | 180 |
| jueming-tui (绝命腿) | 180 |
| strike (掌法) | 240 |
| tongchui-zhang (铜锤掌法) | 220 |
| liuhe-zhang (六合掌法) | 240 |
| parry (招架) | 220 |
| staff (杖法) | 180 |
| jiaohua-bangfa (叫花棒法) | 180 |
| blade (刀法) | 240 |
| liuhe-dao (六合刀法) | 240 |
| begging (叫化绝活) | 250 |
| checking (道听途说) | 250 |
| literate (读书写字) | 180 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 (`ask_skill1` / `ask_skill2`)

- 吴长风开放 2 项绝招授予（均通过 `ask_*` 函数，**无 `MASTER_D->teach_pfm` 管道），要求丐帮家族：

  1. `乌龙探海` → `ask_skill1()`（`liuhe-zhang/tan`）：要求 `gongxian>=50`、`shen>=3000`、`liuhe-zhang>=60`、`liuhe-zhang>=1`、`force>=100`；授 `can_perform/liuhe-zhang/tan`，消耗 `gongxian=50`，并 `improve_skill("strike",1500000)`、`improve_skill("liuhe-zhang",1500000)`、`improve_skill("martial-cognize",1500000)`。
  2. `闪刀诀` → `ask_skill2()`（`liuhe-dao/shan`）：要求 `gongxian>=200`、`shen>=5000`、`liuhe-dao>=80`、`liuhe-dao>=1`、`force>=100`；授 `can_perform/liuhe-dao/shan`，消耗 `gongxian=200`，并 `improve_skill("blade",1500000)`、`improve_skill("liuhe-dao",1500000)`、`improve_skill("martial-cognize",1500000)`。

---

### 2.75 丐帮 (Gaibang) — 奚长老

**师父**：奚长老 (Xi Zhanglao)
**位置**：丐帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "gaibang_xi")
**LPC 源码**：`/c/files/git/mud/kungfu/class/gaibang/xi.c`

#### 加入条件 (`apprentice` 块)

- LPC `xi.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`combat_exp>=120000`；`shen>=20000`；`family/beggarlvl>=4`；`force>=90`；
  满足后 `command("recruit ...")` 收徒，并同步 `class` 为 `beggar` 与保留 `beggarlvl`/`title`。

> 奚长老为丐帮大智长老、九袋长老（gen=18），收徒门槛中等（exp>=120000，shen>=20000，beggarlvl>=4，force>=90）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，18 项，等级 180–250）。

#### 奚长老 (gaibang_xi) 自身武功 (LPC `xi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| jiaohua-neigong (叫花内功) | 220 |
| huntian-qigong (混天气功) | 240 |
| dodge (轻功) | 200 |
| feiyan-zoubi (飞燕走壁) | 200 |
| unarmed (拳脚) | 220 |
| changquan (太祖长拳) | 200 |
| jueming-tui (绝命腿) | 220 |
| strike (掌法) | 220 |
| tongchui-zhang (铜锤掌法) | 220 |
| liuhe-zhang (六合掌法) | 200 |
| parry (招架) | 200 |
| staff (杖法) | 240 |
| jiaohua-bangfa (叫花棒法) | 220 |
| fumo-zhang (二十四路伏魔杖) | 240 |
| begging (叫化绝活) | 250 |
| checking (道听途说) | 250 |
| literate (读书写字) | 180 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 (`ask_skill1`)

- 奚长老开放 1 项绝招授予：`风火轮` → `ask_skill1()`（`fumo-zhang/lun`），要求 `family/family_name == "丐帮"`、`fumo-zhang>=1`、`gongxian>=350`、`shen>=30000`、`fumo-zhang>=120`、`force>=150`；授 `can_perform/fumo-zhang/lun`，消耗 `gongxian=350`，并 `improve_skill("staff",1500000)`、`improve_skill("fumo-zhang",1500000)`、`improve_skill("martial-cognize",1500000)`。

---
