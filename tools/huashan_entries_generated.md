### 2.113 华山派 (Huashan Sect) — 矮老者 (Ai Lao Zhe)

**师父**：矮老者
**位置**：华山派（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/ai-laozhe.c`

#### 加入条件 (`apprentice` 块)

- LPC `ai-laozhe.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 我不收徒弟！");` + `return;`；不收任何徒弟。
  原 `permit_recruit` 相关门控逻辑在 LPC 源码中被 `/* ... */` 注释掉，不生效；
  `permit_recruit_first=true`/`permit_recruit_called=true` 为解析层面标记，**实际行为为直接拒绝**。
  UCL 无 `apprentice` 数值门槛块（无独立 `characters` 块）。

> 矮老者为华山派十二代弟子，**不收徒弟**（LPC 直接拒绝，招收逻辑被注释）。无独立 UCL `characters` 块，不授武功。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授武功。

#### 矮老者 (huashan/ai-laozhe) 自身武功 (LPC `huashan/ai-laozhe.c`)

| 武功 | 等级 |
|------|------|
| cuff (拳法) | 190 |
| force (内功) | 210 |
| blade (刀法) | 180 |
| sword (剑法) | 220 |
| dodge (轻功) | 190 |
| parry (招架) | 200 |
| strike (掌法) | 190 |
| zixia-shengong (紫霞神功) | 210 |
| huashan-xinfa (华山心法) | 210 |
| poyu-quan (破玉拳) | 190 |
| fanliangyi-dao (反两仪刀法) | 180 |
| huashan-jian (华山剑法) | 220 |
| hunyuan-zhang (混元无极掌) | 190 |
| feiyan-huixiang (飞燕回翔) | 190 |
| literate (读书写字) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.114 华山派 (Huashan Sect) — 成不忧 (Cheng Buyou)

**师父**：成不忧
**位置**：华山派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "huashan_cheng_buyou")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/cheng-buyou.c`

#### 加入条件 (`apprentice` 块)

- LPC `cheng-buyou.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 老夫从不收徒。");`；不收任何徒弟。
  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。

> 成不忧为华山剑宗第十三代弟子（归附于华山派条目，family=`华山派`），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块（13 项武功，gongxian=0），但受 LPC 门控不生效；通过 `accept_ask` 授予绝招“天外飞龙”、“风扫落叶”（`sect_master_grant`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| unarmed (拳脚) | 240 | 0 |
| cuff (拳法) | 240 | 0 |
| strike (掌法) | 240 | 0 |
| huashan_zhang (华山掌) | 240 | 0 |
| sword (剑法) | 280 | 0 |
| force (内功) | 200 | 0 |
| parry (招架) | 280 | 0 |
| dodge (轻功) | 240 | 0 |
| literate (读书写字) | 150 | 0 |
| huashan_jian (华山剑法) | 280 | 0 |
| huashan_xinfa (华山心法) | 200 | 0 |
| huashan_quan (华山拳) | 200 | 0 |
| huashan_shenfa (华山身法) | 240 | 0 |

#### 成不忧 (huashan_cheng_buyou) 自身武功 (LPC `huashan/cheng-buyou.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 240 |
| cuff (拳法) | 240 |
| strike (掌法) | 240 |
| huashan-zhang (华山掌) | 240 |
| sword (剑法) | 280 |
| force (内功) | 200 |
| parry (招架) | 280 |
| dodge (轻功) | 240 |
| literate (读书写字) | 150 |
| huashan-jian (华山剑法) | 280 |
| huashan-xinfa (华山心法) | 200 |
| huashan-quan (华山拳) | 200 |
| huashan-shenfa (华山身法) | 240 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.115 华山派 (Huashan Sect) — 封不平 (Feng Buping)

**师父**：封不平
**位置**：华山派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "huashan_feng_buping")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/feng-buping.c`

#### 加入条件 (`apprentice` 块)

- LPC `feng-buping.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 我从不收徒弟！");` + `return;`；不收任何徒弟。
  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。

> 封不平为华山剑宗第十三代弟子（归附于华山派条目，family=`华山派`），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 虽有 `teach` 块（13 项武功，gongxian=0），但受 LPC 门控不生效；通过 `accept_ask` 授予绝招“风起云涌”、“夺命连环三仙剑”（`sect_master_grant`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| unarmed (拳脚) | 240 | 0 |
| cuff (拳法) | 240 | 0 |
| strike (掌法) | 240 | 0 |
| huashan_zhang (华山掌) | 240 | 0 |
| sword (剑法) | 280 | 0 |
| force (内功) | 200 | 0 |
| parry (招架) | 280 | 0 |
| dodge (轻功) | 240 | 0 |
| literate (读书写字) | 150 | 0 |
| huashan_jian (华山剑法) | 280 | 0 |
| huashan_xinfa (华山心法) | 200 | 0 |
| huashan_quan (华山拳) | 200 | 0 |
| huashan_shenfa (华山身法) | 240 | 0 |

#### 封不平 (huashan_feng_buping) 自身武功 (LPC `huashan/feng-buping.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 240 |
| cuff (拳法) | 240 |
| strike (掌法) | 240 |
| huashan-zhang (华山掌) | 240 |
| sword (剑法) | 280 |
| force (内功) | 200 |
| parry (招架) | 280 |
| dodge (轻功) | 240 |
| literate (读书写字) | 150 |
| huashan-jian (华山剑法) | 280 |
| huashan-xinfa (华山心法) | 200 |
| huashan-quan (华山拳) | 200 |
| huashan-shenfa (华山身法) | 240 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.116 华山派 (Huashan Sect) — 高老者 (Gao Lao Zhe)

**师父**：高老者
**位置**：华山派（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/gao-laozhe.c`

#### 加入条件 (`apprentice` 块)

- LPC `gao-laozhe.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 我不收徒弟！");` + `return;`；不收任何徒弟。
  原 `permit_recruit` 相关门控逻辑在 LPC 源码中被 `/* ... */` 注释掉，不生效；
  `permit_recruit_first=true`/`permit_recruit_called=true` 为解析层面标记，**实际行为为直接拒绝**。
  UCL 无 `apprentice` 数值门槛块（无独立 `characters` 块）。

> 高老者为华山派十二代弟子，**不收徒弟**（LPC 直接拒绝，招收逻辑被注释）。无独立 UCL `characters` 块，不授武功。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授武功。

#### 高老者 (huashan/gao-laozhe) 自身武功 (LPC `huashan/gao-laozhe.c`)

| 武功 | 等级 |
|------|------|
| cuff (拳法) | 180 |
| force (内功) | 180 |
| blade (刀法) | 180 |
| sword (剑法) | 180 |
| dodge (轻功) | 180 |
| parry (招架) | 180 |
| strike (掌法) | 180 |
| huashan-xinfa (华山心法) | 180 |
| zixia-shengong (紫霞神功) | 170 |
| poyu-quan (破玉拳) | 160 |
| fanliangyi-dao (反两仪刀法) | 180 |
| huashan-jian (华山剑法) | 180 |
| hunyuan-zhang (混元无极掌) | 160 |
| feiyan-huixiang (飞燕回翔) | 160 |
| literate (读书写字) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.117 华山派 (Huashan Sect) — 劳德诺 (Lao Denuo)

**师父**：劳德诺
**位置**：华山派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "huashan_lao")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/lao.c`

#### 加入条件 (`apprentice` 块)

- LPC `lao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，再按 `shen` 门控：
  `if (ob->query("shen") < 0)` → `command("shake")` + `command("say 我华山派乃名门正派，不收你这种心术不正之徒！");` + `return;`；
  否则 `command("say 好吧，我就收下你了。");` + `command("recruit " + ob->query("id"));` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=0`（即 shen>=0 即可）。

> 劳德诺为华山派十四代弟子（岳不群二弟子），**收徒**（`permit_recruit=true`，`min_shen=0`，拒收恶人 shen<0）。UCL 有 `teach` 块（13 项武功，gongxian=0）与 4 项 `sect_master_grant` 绝招。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| unarmed (拳脚) | 120 | 0 |
| sword (剑法) | 140 | 0 |
| force (内功) | 140 | 0 |
| cuff (拳法) | 120 | 0 |
| strike (掌法) | 120 | 0 |
| parry (招架) | 120 | 0 |
| dodge (轻功) | 120 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 100 | 0 |
| huashan_jian (华山剑法) | 140 | 0 |
| huashan_xinfa (华山心法) | 140 | 0 |
| huashan_quan (华山拳) | 120 | 0 |
| huashan_zhang (华山掌) | 120 | 0 |
| huashan_shenfa (华山身法) | 120 | 0 |

#### 劳德诺 (huashan_lao) 自身武功 (LPC `huashan/lao.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 120 |
| sword (剑法) | 140 |
| force (内功) | 140 |
| cuff (拳法) | 120 |
| strike (掌法) | 120 |
| parry (招架) | 120 |
| dodge (轻功) | 120 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 100 |
| huashan-jian (华山剑法) | 140 |
| huashan-xinfa (华山心法) | 140 |
| huashan-quan (华山拳) | 120 |
| huashan-zhang (华山掌) | 120 |
| huashan-shenfa (华山身法) | 120 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.118 华山派 (Huashan Sect) — 令狐冲 (Linghu Chong)

**师父**：令狐冲
**位置**：华山派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "huashan_linghu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/linghu.c`

#### 加入条件 (`apprentice` 块)

- LPC `linghu.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit(ob)`**，直接拒绝：
  `command("say 我一生最喜欢逍遥自在，想入华山派还是找我师傅吧！");` + `return ;`；不收任何徒弟。
  UCL 无 `apprentice` 数值门槛块；`permit_recruit_first=false`。
  UCL 有 `recognize` 块（GAP #741）：只认「弹琴技法」、「笑傲江湖曲」、「清心普善咒」三门琴艺，其他技能求艺一律拒绝。

> 令狐冲为华山派十四代弟子（大师兄），**不收徒弟**（LPC 直接拒绝，不调用 `permit_recruit`）。UCL 有 `teach` 块（19 项武功，gongxian=0）+ `no_teach`（少林易筋经、独孤九剑）+ `recognize` 琴艺白名单；问询「琴谱」→ `give_item` 赠予 qin 秘籍。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| blade (刀法) | 200 | 0 |
| cuff (拳法) | 200 | 0 |
| feiyan_huixiang (飞燕回翔) | 200 | 0 |
| strike (掌法) | 200 | 0 |
| huashan_zhang (华山掌) | 200 | 0 |
| unarmed (拳脚) | 200 | 0 |
| huashan_quan (华山拳) | 120 | 0 |
| force (内功) | 200 | 0 |
| yijinjing (易筋经神功) | 200 | 0 |
| dodge (轻功) | 200 | 0 |
| parry (招架) | 220 | 0 |
| sword (剑法) | 240 | 0 |
| huashan_jian (华山剑法) | 240 | 0 |
| chongling_jian (冲灵剑法) | 240 | 0 |
| dugu_jiujian (独孤九剑) | 240 | 0 |
| literate (读书写字) | 140 | 0 |
| tanqin_jifa (弹琴剑法) | 240 | 0 |
| xiaoao_jianghu (笑傲江湖) | 240 | 0 |
| qingxin_pushan (清心普善咒) | 240 | 0 |

#### 令狐冲 (huashan_linghu) 自身武功 (LPC `huashan/linghu.c`)

| 武功 | 等级 |
|------|------|
| blade (刀法) | 200 |
| cuff (拳法) | 200 |
| feiyan-huixiang (飞燕回翔) | 200 |
| strike (掌法) | 200 |
| huashan-zhang (华山掌) | 200 |
| unarmed (拳脚) | 200 |
| huashan-quan (华山拳) | 120 |
| force (内功) | 200 |
| yijinjing (易筋经神功) | 200 |
| dodge (轻功) | 200 |
| parry (招架) | 220 |
| sword (剑法) | 240 |
| huashan-jian (华山剑法) | 240 |
| chongling-jian (冲灵剑法) | 240 |
| dugu-jiujian (独孤九剑) | 240 |
| literate (读书写字) | 140 |
| tanqin-jifa (弹琴剑法) | 240 |
| xiaoao-jianghu (笑傲江湖) | 240 |
| qingxin-pushan (清心普善咒) | 240 |

#### 不可学习 (no_teach)

- `yijinjing (易筋经神功)` — LPC `set("no_teach/yijinjing")` 确认。
- `dugu-jiujian (独孤九剑)` — LPC `set("no_teach/dugu-jiujian")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `琴谱` → `give_item` 赠予 qin 秘籍（令狐冲琴谱，非武功绝招）

---

### 2.119 华山派 (Huashan Sect) — 岳夫人 (Yue Furen)

**师父**：岳夫人
**位置**：华山派（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "huashan_yue_wife")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/yue-wife.c`

#### 加入条件 (`apprentice` 块)

- LPC `yue-wife.c` 自定义 `attempt_apprentice(object ob)`，**不直接调用 `permit_recruit(ob)`**，走 `call_out('do_recruit', 2, ob)`（2 秒延迟收徒）：
  若 `query("apprentice_available")` 为真且无进行中的 `do_recruit`，则延迟 2 秒收徒；否则 `command("say 今天好累哟。");` 拒绝。
  名额 3（reset 时重设）。
  UCL `apprentice` 块：`permit_recruit=true`，`gender=女性`，`min_shen=20000`，`min_skills={huashan_xinfa:140, huashan_jian:140}`。

> 岳夫人（宁中则）为华山派十三代弟子（掌门夫人），**收徒**（`permit_recruit=true`，仅限女性，`min_shen>=20000`，`huashan_xinfa>=140` 且 `huashan_jian>=140`，名额 3 + 2 秒延迟）。UCL 有 `teach` 块（18 项武功，gongxian=0）与 1 项 `sect_master_grant` 绝招“宁氏一剑”及“历练/历炼/锻炼”历练任务。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| unarmed (拳脚) | 240 | 0 |
| cuff (拳法) | 240 | 0 |
| strike (掌法) | 240 | 0 |
| sword (剑法) | 260 | 0 |
| blade (刀法) | 260 | 0 |
| force (内功) | 260 | 0 |
| parry (招架) | 240 | 0 |
| dodge (轻功) | 240 | 0 |
| literate (读书写字) | 180 | 0 |
| huashan_jian (华山剑法) | 260 | 0 |
| shunv_jian (淑女剑法) | 260 | 0 |
| fanliangyi_dao (反两仪刀法) | 260 | 0 |
| huashan_xinfa (华山心法) | 260 | 0 |
| huashan_quan (华山拳) | 240 | 0 |
| poyu_quan (破玉拳) | 240 | 0 |
| huashan_zhang (华山掌) | 240 | 0 |
| hunyuan_zhang (混元无极掌) | 240 | 0 |
| huashan_shenfa (华山身法) | 240 | 0 |
| martial_cognize (武学修养) | 200 | 0 |

#### 岳夫人 (huashan_yue_wife) 自身武功 (LPC `huashan/yue-wife.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 240 |
| cuff (拳法) | 240 |
| strike (掌法) | 240 |
| sword (剑法) | 260 |
| blade (刀法) | 260 |
| force (内功) | 260 |
| parry (招架) | 240 |
| dodge (轻功) | 240 |
| literate (读书写字) | 180 |
| huashan-jian (华山剑法) | 260 |
| shunv-jian (淑女剑法) | 260 |
| fanliangyi-dao (反两仪刀法) | 260 |
| huashan-xinfa (华山心法) | 260 |
| huashan-quan (华山拳) | 240 |
| poyu-quan (破玉拳) | 240 |
| huashan-zhang (华山掌) | 240 |
| hunyuan-zhang (混元无极掌) | 240 |
| huashan-shenfa (华山身法) | 240 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
