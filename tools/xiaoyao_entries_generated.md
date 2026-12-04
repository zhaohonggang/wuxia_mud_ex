### 2.120 逍遥派 (Xiaoyao Sect) — 范百龄 (Fan Baileng)

**师父**：范百龄
**位置**：逍遥派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xiaoyao_fanbail")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xiaoyao/fanbail.c`

#### 加入条件 (`apprentice` 块)

- LPC `fanbail.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` + `xiaoyao-xinfa` 门控：
  `if (ob->query_int() < 27)` → `command("sigh")` + `command("say 学习棋道要求悟性极高之人，我看你并不适合。");` + `return;`；
  `if (ob->query_skill("xiaoyao-xinfa", 1) < 30)` → `command("sigh")` + `command("say 你连本门的入门心法都没有学好，教我如何收你？");` + `return;`；
  否则 `command("say 好吧，既然如此，我就收下你了。");` + `command("recruit " + ob->query("id"));` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=27`，`min_per=28`，`min_skills={xiaoyao_xinfa:30}`。

> 范百龄为逍遥派三代弟子（苏星河二弟子，棋迷），**收徒**（`permit_recruit=true`，`int>=27`，`xiaoyao-xinfa>=30`，`per>=28`）。UCL 有 `teach` 块（14 项武功，gongxian=0），无绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 180 | 0 |
| xiaoyao_xinfa (逍遥心法) | 180 | 0 |
| dodge (轻功) | 160 | 0 |
| feiyan_zoubi (飞燕走壁) | 160 | 0 |
| strike (掌法) | 160 | 0 |
| panyang_zhang (攀阳掌) | 160 | 0 |
| hand (手法) | 160 | 0 |
| qingyun_shou (青云手) | 160 | 0 |
| parry (招架) | 160 | 0 |
| blade (刀法) | 160 | 0 |
| ruyi_dao (如意刀) | 160 | 0 |
| chess (棋艺) | 240 | 0 |
| literate (读书写字) | 160 | 0 |
| martial_cognize (武学修养) | 160 | 0 |

#### 范百龄 (xiaoyao_fanbail) 自身武功 (LPC `xiaoyao/fanbail.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| xiaoyao-xinfa (逍遥心法) | 180 |
| dodge (轻功) | 160 |
| feiyan-zoubi (飞燕走壁) | 160 |
| strike (掌法) | 160 |
| panyang-zhang (攀阳掌) | 160 |
| hand (手法) | 160 |
| qingyun-shou (青云手) | 160 |
| parry (招架) | 160 |
| blade (刀法) | 160 |
| ruyi-dao (如意刀) | 160 |
| chess (棋艺) | 240 |
| literate (读书写字) | 160 |
| martial-cognize (武学修养) | 160 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.121 逍遥派 (Xiaoyao Sect) — 冯阿三 (Feng Asan)

**师父**：冯阿三
**位置**：逍遥派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xiaoyao_fengas")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xiaoyao/fengas.c`

#### 加入条件 (`apprentice` 块)

- LPC `fengas.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` 门控：
  `if (ob->query_int() < 26)` → `command("say 你脑袋又不灵光，能跟我做什么？");` + `return;`；
  否则 `command("say 好吧，我就收下你了，多干活，少说话！");` + `command("recruit " + ob->query("id"));` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=26`，`min_per=28`。

> 冯阿三为逍遥派三代弟子（巧匠），**收徒**（`permit_recruit=true`，`int>=26`，`per>=28`）。UCL 有 `teach` 块（14 项武功，gongxian=0）；问询「铁八卦」、「布阵箱」→ `npc_item_grant` 赠予物品（非武功绝招）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 120 | 0 |
| xiaoyao_xinfa (逍遥心法) | 120 | 0 |
| dodge (轻功) | 120 | 0 |
| feiyan_zoubi (飞燕走壁) | 120 | 0 |
| strike (掌法) | 100 | 0 |
| panyang_zhang (攀阳掌) | 100 | 0 |
| hand (手法) | 100 | 0 |
| qingyun_shou (青云手) | 100 | 0 |
| parry (招架) | 120 | 0 |
| blade (刀法) | 120 | 0 |
| ruyi_dao (如意刀) | 120 | 0 |
| literate (读书写字) | 100 | 0 |
| qimen_wuxing (奇门五行) | 180 | 0 |
| martial_cognize (武学修养) | 100 | 0 |

#### 冯阿三 (xiaoyao_fengas) 自身武功 (LPC `xiaoyao/fengas.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| xiaoyao-xinfa (逍遥心法) | 120 |
| dodge (轻功) | 120 |
| feiyan-zoubi (飞燕走壁) | 120 |
| strike (掌法) | 100 |
| panyang-zhang (攀阳掌) | 100 |
| hand (手法) | 100 |
| qingyun-shou (青云手) | 100 |
| parry (招架) | 120 |
| blade (刀法) | 120 |
| ruyi-dao (如意刀) | 120 |
| literate (读书写字) | 100 |
| qimen-wuxing (奇门五行) | 180 |
| martial-cognize (武学修养) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `铁八卦` → `npc_item_grant` 赠予物品（非武功绝招，`ask_item1()`）
  2. `布阵箱` → `npc_item_grant` 赠予物品（非武功绝招，`ask_item2()`）

---

### 2.122 逍遥派 (Xiaoyao Sect) — 苟读 (Gou Du)

**师父**：苟读
**位置**：逍遥派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xiaoyao_goudu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xiaoyao/goudu.c`

#### 加入条件 (`apprentice` 块)

- LPC `goudu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` 门控：
  `if (ob->query_int() < 26)` → `command("say 这个…你的头脑太不开窍…怎么能够逍遥？");` + `return;`；
  否则 `command("say 甚好，甚好！");` + `command("say 有徒至远方来，不矣乐呼。");` + `command("recruit " + ob->query("id"));` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=26`，`min_per=28`。

> 苟读为逍遥派三代弟子（书呆），**收徒**（`permit_recruit=true`，`int>=26`，`per>=28`）。UCL 有 `teach` 块（13 项武功，gongxian=0）；问询「论语」→ `npc_item_grant` 赠予《论语》旧书（非武功绝招）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 120 | 0 |
| xiaoyao_xinfa (逍遥心法) | 120 | 0 |
| dodge (轻功) | 100 | 0 |
| feiyan_zoubi (飞燕走壁) | 100 | 0 |
| strike (掌法) | 100 | 0 |
| panyang_zhang (攀阳掌) | 100 | 0 |
| hand (手法) | 100 | 0 |
| qingyun_shou (青云手) | 100 | 0 |
| parry (招架) | 100 | 0 |
| blade (刀法) | 80 | 0 |
| ruyi_dao (如意刀) | 80 | 0 |
| literate (读书写字) | 220 | 0 |
| martial_cognize (武学修养) | 80 | 0 |

#### 苟读 (xiaoyao_goudu) 自身武功 (LPC `xiaoyao/goudu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| xiaoyao-xinfa (逍遥心法) | 120 |
| dodge (轻功) | 100 |
| feiyan-zoubi (飞燕走壁) | 100 |
| strike (掌法) | 100 |
| panyang-zhang (攀阳掌) | 100 |
| hand (手法) | 100 |
| qingyun-shou (青云手) | 100 |
| parry (招架) | 100 |
| blade (刀法) | 80 |
| ruyi-dao (如意刀) | 80 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `论语` → `npc_item_grant` 赠予《论语》旧书（非武功绝招，`ask_me()`）

---

### 2.123 逍遥派 (Xiaoyao Sect) — 康广陵 (Kang Guangling)

**师父**：康广陵
**位置**：逍遥派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xiaoyao_kanggl")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xiaoyao/kanggl.c`

#### 加入条件 (`apprentice` 块)

- LPC `kanggl.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` + `xiaoyao-xinfa` 门控：
  `if (ob->query_int() < 28)` → `command("hmm")` + `command("say 你的悟性太差，怎么学我的琴技？");` + `return;`；
  `if (ob->query_skill("xiaoyao-xinfa", 1) < 30)` → `command("sigh")` + `command("say 你连本门的入门心法都没有学好，教我如何收你？");` + `return;`；
  否则 `command("say 好吧，我收你为徒，多学些东西，别整天就想着练武。");` + `command("recruit " + ob->query("id"));` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=28`，`min_per=28`，`min_skills={xiaoyao_xinfa:30}`。

> 康广陵为逍遥派三代弟子（琴颠），**收徒**（`permit_recruit=true`，`int>=28`，`xiaoyao-xinfa>=30`，`per>=28`）。UCL 有 `teach` 块（15 项武功，gongxian=0），无绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 180 | 0 |
| xiaoyao_xinfa (逍遥心法) | 180 | 0 |
| dodge (轻功) | 160 | 0 |
| feiyan_zoubi (飞燕走壁) | 160 | 0 |
| strike (掌法) | 160 | 0 |
| panyang_zhang (攀阳掌) | 160 | 0 |
| hand (手法) | 160 | 0 |
| qingyun_shou (青云手) | 160 | 0 |
| parry (招架) | 160 | 0 |
| blade (刀法) | 180 | 0 |
| ruyi_dao (如意刀) | 180 | 0 |
| literate (读书写字) | 140 | 0 |
| tanqin_jifa (弹琴剑法) | 220 | 0 |
| qiuyue_lai (秋月籁) | 220 | 0 |
| martial_cognize (武学修养) | 160 | 0 |

#### 康广陵 (xiaoyao_kanggl) 自身武功 (LPC `xiaoyao/kanggl.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| xiaoyao-xinfa (逍遥心法) | 180 |
| dodge (轻功) | 160 |
| feiyan-zoubi (飞燕走壁) | 160 |
| strike (掌法) | 160 |
| panyang-zhang (攀阳掌) | 160 |
| hand (手法) | 160 |
| qingyun-shou (青云手) | 160 |
| parry (招架) | 160 |
| blade (刀法) | 180 |
| ruyi-dao (如意刀) | 180 |
| literate (读书写字) | 140 |
| tanqin-jifa (弹琴剑法) | 220 |
| qiuyue-lai (秋月籁) | 220 |
| martial-cognize (武学修养) | 160 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.124 逍遥派 (Xiaoyao Sect) — 石清露 (Shi Qinglu)

**师父**：石清露
**位置**：逍遥派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xiaoyao_shiqingl")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xiaoyao/shiqingl.c`

#### 加入条件 (`apprentice` 块)

- LPC `shiqingl.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` 门控：
  `if (ob->query_int() < 25)` → `command("say 唉，你悟性太差，逍遥派是不会收留的。");` + `return;`；
  否则 `command("say …嗯…那你以后就跟着我吧。");` + `command("recruit " + ob->query("id"));` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=25`，`min_per=28`。

> 石清露为逍遥派三代弟子（苏星河最小徒弟，莳花少妇），**收徒**（`permit_recruit=true`，`int>=25`，`per>=28`）。UCL 有 `teach` 块（13 项武功，gongxian=0），无绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 80 | 0 |
| xiaoyao_xinfa (逍遥心法) | 80 | 0 |
| dodge (轻功) | 100 | 0 |
| feiyan_zoubi (飞燕走壁) | 100 | 0 |
| strike (掌法) | 80 | 0 |
| panyang_zhang (攀阳掌) | 80 | 0 |
| hand (手法) | 80 | 0 |
| qingyun_shou (青云手) | 80 | 0 |
| parry (招架) | 80 | 0 |
| blade (刀法) | 80 | 0 |
| ruyi_dao (如意刀) | 80 | 0 |
| literate (读书写字) | 120 | 0 |
| martial_cognize (武学修养) | 80 | 0 |

#### 石清露 (xiaoyao_shiqingl) 自身武功 (LPC `xiaoyao/shiqingl.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 80 |
| xiaoyao-xinfa (逍遥心法) | 80 |
| dodge (轻功) | 100 |
| feiyan-zoubi (飞燕走壁) | 100 |
| strike (掌法) | 80 |
| panyang-zhang (攀阳掌) | 80 |
| hand (手法) | 80 |
| qingyun-shou (青云手) | 80 |
| parry (招架) | 80 |
| blade (刀法) | 80 |
| ruyi-dao (如意刀) | 80 |
| literate (读书写字) | 120 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.125 逍遥派 (Xiaoyao Sect) — 吴领军 (Wu Lingjun)

**师父**：吴领军
**位置**：逍遥派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xiaoyao_wulingj")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xiaoyao/wulingj.c`

#### 加入条件 (`apprentice` 块)

- LPC `wulingj.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` + `xiaoyao-xinfa` 门控：
  `if (ob->query_int() < 26)` → `command("say 你悟性太差，怎么学习丹青妙技？");` + `return;`；
  `if (ob->query_skill("xiaoyao-xinfa", 1) < 20)` → `command("say 你还是先将本门入门心法学好吧。");` + `return;`；
  否则 `command("say 好吧，既然如此，我就收下你了。");` + `command("recruit " + ob->query("id"));` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=26`，`min_per=28`，`min_skills={xiaoyao_xinfa:20}`。

> 吴领军为逍遥派三代弟子（苏星河四弟子，丹青名手），**收徒**（`permit_recruit=true`，`int>=26`，`xiaoyao-xinfa>=20`，`per>=28`）。UCL 有 `teach` 块（14 项武功，gongxian=0），无绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 140 | 0 |
| xiaoyao_xinfa (逍遥心法) | 140 | 0 |
| dodge (轻功) | 120 | 0 |
| feiyan_zoubi (飞燕走壁) | 120 | 0 |
| strike (掌法) | 120 | 0 |
| panyang_zhang (攀阳掌) | 120 | 0 |
| hand (手法) | 120 | 0 |
| qingyun_shou (青云手) | 120 | 0 |
| parry (招架) | 120 | 0 |
| blade (刀法) | 120 | 0 |
| ruyi_dao (如意刀) | 120 | 0 |
| drawing (绘画) | 240 | 0 |
| literate (读书写字) | 140 | 0 |
| martial_cognize (武学修养) | 120 | 0 |

#### 吴领军 (xiaoyao_wulingj) 自身武功 (LPC `xiaoyao/wulingj.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| xiaoyao-xinfa (逍遥心法) | 140 |
| dodge (轻功) | 120 |
| feiyan-zoubi (飞燕走壁) | 120 |
| strike (掌法) | 120 |
| panyang-zhang (攀阳掌) | 120 |
| hand (手法) | 120 |
| qingyun-shou (青云手) | 120 |
| parry (招架) | 120 |
| blade (刀法) | 120 |
| ruyi-dao (如意刀) | 120 |
| drawing (绘画) | 240 |
| literate (读书写字) | 140 |
| martial-cognize (武学修养) | 120 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.126 逍遥派 (Xiaoyao Sect) — 薛慕华 (Xue Muhua)

**师父**：薛慕华
**位置**：逍遥派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xiaoyao_xuemuh")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xiaoyao/xuemuh.c`

#### 加入条件 (`apprentice` 块)

- LPC `xuemuh.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `int` + `xiaoyao-xinfa` 门控：
  `if (ob->query_int() < 26)` → `command("sigh")` + `command("say 虽然都说勤能补拙，可是……我看你还是走吧。");` + `return;`；
  `if (ob->query_skill("xiaoyao-xinfa", 1) < 30)` → `command("sigh")` + `command("say 你连本门的入门心法都没有学好，教我如何收你？");` + `return;`；
  否则 `command("say 好吧，我就收下你了，以后要多为逍遥派出力啊。");` + `command("recruit " + ob->query("id"));` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`hard_min_int=26`，`min_per=28`，`min_skills={xiaoyao_xinfa:30}`。

> 薛慕华为逍遥派三代弟子（阎王敌，神医），**收徒**（`permit_recruit=true`，`int>=26`，`xiaoyao-xinfa>=30`，`per>=28`）。UCL 有 `teach` 块（15 项武功，gongxian=0）；问询「疗伤」→ 纯文本回答（非武功绝招）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 160 | 0 |
| xiaoyao_xinfa (逍遥心法) | 160 | 0 |
| dodge (轻功) | 140 | 0 |
| feiyan_zoubi (飞燕走壁) | 140 | 0 |
| strike (掌法) | 160 | 0 |
| panyang_zhang (攀阳掌) | 160 | 0 |
| hand (手法) | 160 | 0 |
| qingyun_shou (青云手) | 160 | 0 |
| parry (招架) | 160 | 0 |
| blade (刀法) | 140 | 0 |
| ruyi_dao (如意刀) | 140 | 0 |
| xiaoyao_qixue (逍遥奇穴) | 220 | 0 |
| medical (医术) | 220 | 0 |
| literate (读书写字) | 120 | 0 |
| martial_cognize (武学修养) | 140 | 0 |

#### 薛慕华 (xiaoyao_xuemuh) 自身武功 (LPC `xiaoyao/xuemuh.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| xiaoyao-xinfa (逍遥心法) | 160 |
| dodge (轻功) | 140 |
| feiyan-zoubi (飞燕走壁) | 140 |
| strike (掌法) | 160 |
| panyang-zhang (攀阳掌) | 160 |
| hand (手法) | 160 |
| qingyun-shou (青云手) | 160 |
| parry (招架) | 160 |
| blade (刀法) | 140 |
| ruyi-dao (如意刀) | 140 |
| xiaoyao-qixue (逍遥奇穴) | 220 |
| medical (医术) | 220 |
| literate (读书写字) | 120 |
| martial-cognize (武学修养) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
