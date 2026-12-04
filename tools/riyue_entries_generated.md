### 2.60 日月神教 (Sun Moon God Sect) — 东方不败

**师父**：东方不败 (Dongfang Bubai)
**位置**：黑木崖（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "riyue_dongfang")
**LPC 源码**：`/c/files/git/mud/kungfu/class/riyue/dongfang/dongfang.c`

#### 加入条件 (`apprentice` 块)

- LPC `dongfang.c` **无 `attempt_apprentice`**，改用 `recognize_apprentice(object me, string skill)`：
  1. 要求 `family/family_name == "日月神教"`，否则 `kill_ob` 并传送至 `/d/heimuya/up1`；
  2. 要求 `family/master_name != "任我行"`（任我行安排的奸细直接拒绝）；
  3. 要求 `skill == "pixie-jian"`，否则拒绝；
  4. 返回 1 表示同意（但实际传授走 `ask_kuihua` 管道，不走 `permit_recruit`/`recruit`）。

> 东方不败为日月神教第 2 代教主（gen=2），性别「无性」，不走常规收徒流程；ex 不开常规 `apprentice` 块，`recognize_apprentice` 语义由问询侧门控承接。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，9 项，等级 350–450，`kuihua-mogong=450` 与 `pixie-jian=450` 为最高）。

#### 东方不败 (riyue_dongfang) 自身武功 (LPC `dongfang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 450 |
| parry (招架) | 450 |
| dodge (轻功) | 450 |
| sword (剑法) | 450 |
| unarmed (拳脚) | 450 |
| literate (读书写字) | 350 |
| martial-cognize (武学修养) | 400 |
| kuihua-mogong (葵花魔功) | 450 |
| pixie-jian (辟邪剑法) | 450 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 (`ask_kuihua` / `ask_skill1`–`ask_skill5`)

- 东方不败开放 6 项绝招/功法授予，均通过 `ask_*` 函数实现，**无 `MASTER_D->teach_pfm` 管道**：

  1. `葵花魔功` → `ask_kuihua()`：要求 `pixie-jian>=300`（或已知 `kuihua-mogong`）、性别「无性」（或特殊技能 `guimai` 免除）；传授 `kuihua-mogong`（等级 250+），期间掉血/内力，有 `teach_kh` 标记保护。
  2. `无声无息` → `ask_skill1()`：要求 `kuihua-mogong>=200`、性别「无性」；授 `can_perform/kuihua-mogong/sheng`。
  3. `无穷无尽` → `ask_skill2()`：要求 `kuihua-mogong>=250`、性别「无性」；授 `can_perform/kuihua-mogong/qiong`。
  4. `无边无际` → `ask_skill3()`：要求 `kuihua-mogong>=260`、性别「无性」；授 `can_perform/pixie-jian/po`。
  5. `无法无天` → `ask_skill4()`：要求 `kuihua-mogong>=220`、性别「无性」；授 `can_perform/kuihua-mogong/tian`。
  6. `无双无对` → `ask_skill5()`：要求 `kuihua-mogong>=400`、性别「无性」；授 `can_perform/kuihua-mogong/ws`（“无双无对」之「无双」式）。

> 6 项全部基于 `kuihua-mogong`（葵花魔功），性别限制「无性」极其苛刻（可通过转世特技 `guimai` 免除）。`ask_skill1`–`ask_skill5` 无 gongxian/shen 门槛，仅看 `kuihua-mogong` 等级。
>
> ex 已用 6 条 `inquiries` 落地：`葵花魔功` 走 `dongfang_kuihua` 玩家侧 call_out 链；其余 5 条走 `sect_master_grant` 的 `no_family_check` 路径，性别门由 `guimai` 特技豁免。

---

### 2.61 日月神教 (Sun Moon God Sect) — 任我行

**师父**：任我行 (Ren Woxing)
**位置**：黑木崖（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "riyue_ren")
**LPC 源码**：`/c/files/git/mud/kungfu/class/riyue/ren.c`

#### 加入条件 (`apprentice` 块)

- LPC `ren.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen > -80000` 即拒绝（需 `shen <= -80000`，负侠义门槛）；`combat_exp>=500000`；`int>=34`；
  `tianhuan-shenjue>=150` 或 `riyue-xinfa>=150`（二者任一达标即可）；
  满足后 `command("recruit ...")` 收徒。

- 任我行还提供 `try_to_learn_xixingdafa()`：`force>180` 时传授「吸星大法」（设置 `can_learn/xixing-dafa/ren=1`），否则返回「你此时功力太浅，强修此功会走火入魔。」

> LPC `ren.c:127-155`。任我行为日月神教第 13 代教主，收徒门槛极高（shne <= -80000，exp>=500000，int>=34），且要求本门内功 >=150。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，30 项，等级 280–340）。

#### 任我行 (riyue_ren) 自身武功 (LPC `ren.c:45-100`)

| 武功 | 等级 |
|------|------|
| force (内功) | 340 |
| xixing-dafa (吸星大法) | 340 |
| tianhuan-shenjue (天幻神诀) | 320 |
| riyue-xinfa (日月心法) | 320 |
| dodge (轻功) | 320 |
| feiyan-zoubi (飞燕走壁) | 320 |
| juechen-shenfa (绝尘神法) | 320 |
| strike (掌法) | 340 |
| guzhuo-zhang (古拙掌法) | 340 |
| qingmang-zhang (青芒掌) | 320 |
| hand (手法) | 320 |
| lansha-shou (蓝砂手) | 320 |
| cuff (拳法) | 320 |
| zhenyu-quan (振玉拳) | 320 |
| claw (爪法) | 320 |
| poyue-zhao (破岳抓) | 320 |
| parry (招架) | 320 |
| sword (剑法) | 340 |
| yuanshi-jian (原始剑法) | 340 |
| taishan-sword (泰山剑法) | 300 |
| hengshan-jian (恒山剑法) | 300 |
| hengshan-sword (衡山剑法) | 300 |
| huashan-jian (华山剑法) | 300 |
| songshan-sword (嵩山剑法) | 300 |
| blade (刀法) | 280 |
| danding-dao (丹碇刀法) | 280 |
| throwing (暗器) | 280 |
| heixue-shenzhen (黑血神针) | 280 |
| martial-cognize (武学修养) | 320 |
| literate (读书写字) | 320 |

#### 不可学习 (no_teach)

- 任我行 `no_teach` 共 5 项（全部为五岳剑派剑法）：
  - `taishan-sword`（“你给我好好专研本门武功，五岳剑派的剑法学它作甚？」）
  - `hengshan-jian`（“你给我好好专研本门武功，五岳剑派的剑法学它作甚？」）
  - `hengshan-sword`（“你给我好好专研本门武功，五岳剑派的剑法学它作甚？」）
  - `huashan-jian`（“你给我好好专研本门武功，五岳剑派的剑法学它作甚？」）
  - `songshan-sword`（“你给我好好专研本门武功，五岳剑派的剑法学它作甚？」）

- 此外 `xixing-dafa`（吸星大法）通过 `try_to_learn_xixingdafa()` 授予（非 `no_teach`，非 `ask_*`），要求 `force>180`。

#### 绝招授予 (`ask_skill1`–`ask_skill5`)

- 任我行开放 5 项绝招授予，均要求 `family/family_name == "日月神教"`：

  1. `天地归元` → `ask_skill1()`：`yuanshi-jian>=1`、`gongxian>=500`、`shen > -120000` 即拒绝（需 `shen <= -120000`）、`force>=200`、`yuanshi-jian>=140`；授 `can_perform/yuanshi-jian/gui`，消耗 `gongxian=500`。
  2. `天旋地转` → `ask_skill2()`：`yuanshi-jian>=1`、`gongxian>=1400`、`shen > -130000` 即拒绝、`force>=260`、`yuanshi-jian>=180`；授 `can_perform/yuanshi-jian/xuan`，消耗 `gongxian=1400`。
  3. `大巧若拙` → `ask_skill3()`：`guzhuo-zhang>=1`、`gongxian>=600`、`shen > -120000` 即拒绝、`max_neili>=1800`、`force>=220`、`guzhuo-zhang>=150`；授 `can_perform/guzhuo-zhang/zhuo`，消耗 `gongxian=600`。
  4. `大智若愚` → `ask_skill4()`：`guzhuo-zhang>=1`、`gongxian>=1200`、`shen > -150000` 即拒绝、`max_neili>=2800`、`force>=260`、`guzhuo-zhang>=180`；授 `can_perform/guzhuo-zhang/yu`，消耗 `gongxian=1200`。
  5. `反璞归真` → `ask_skill5()`：`guzhuo-zhang>=1`、`gongxian>=2200`、`shen > -200000` 即拒绝、**需先学会「大巧若拙」和「大智若愚」**、`max_neili>=3600`、`force>=300`、`guzhuo-zhang>=220`；授 `can_perform/guzhuo-zhang/zhen`，消耗 `gongxian=2200`。

> 5 项绝招基于 `yuanshi-jian`（原始剑法）或 `guzhuo-zhang`（古拙掌法），`gongxian` 消耗 500–2200，`shen` 需为负值（<= -120000 到 -200000），`反璞归真` 为「大巧若拙」+「大智若愚」的合招。

---

### 2.62 日月神教 (Sun Moon God Sect) — 任盈盈

**师父**：任盈盈 (Ren Yingying)
**位置**：黑木崖（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "riyue_ying")
**LPC 源码**：`/c/files/git/mud/kungfu/class/riyue/ying.c`

#### 加入条件 (`apprentice` 块)

- LPC `ying.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen > 0` 即拒绝（需 `shen <= 0`）；`gender != "女性"` 即拒绝（仅收女弟子）；
  满足后 `command("recruit ...")` 收徒。

> LPC `ying.c:116-132`。任盈盈为日月神教圣姑（gen=14），仅收女性弟子，且要求 shen <= 0。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，18 项，等级 80–240）。

#### 任盈盈 (riyue_ying) 自身武功 (LPC `ying.c:40-95`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| riyue-xinfa (日月心法) | 160 |
| tianhuan-shenjue (天幻神诀) | 80 |
| dodge (轻功) | 160 |
| juechen-shenfa (绝尘神法) | 160 |
| dagger (匕首) | 160 |
| jifeng-cixuefa (疾风刺穴法) | 160 |
| parry (招架) | 160 |
| strike (掌法) | 140 |
| qingmang-zhang (青芒掌) | 140 |
| throwing (暗器) | 140 |
| heixue-shenzhen (黑血神针) | 140 |
| martial-cognize (武学修养) | 150 |
| literate (读书写字) | 220 |
| tanqin-jifa (弹琴剑法) | 240 |
| guangling-san (广陵散) | 220 |
| qingxin-pushan (清心普善咒) | 240 |
| xiaoao-jianghu (笑傲江湖) | 220 |

#### 不可学习 (no_teach)

- `tianhuan-shenjue (天幻神诀)`（“这门内功我都没学好，怎么教你呀。」）。

#### 绝招授予 / 杂项问询 (`inquiry`)

- 任盈盈：无 `ask_*` 函数，无绝招授予。`inquiry` 中包含 `天蝎藏针`（→「这招你去让桑三娘教你吧。」）、`令狐冲`（→「……他…他现在……唉……」）、`鱼肠剑`（→「这是我的随身物品，你打听这个干嘛？」）等纯文回答，均不授武功。

---

### 2.63 日月神教 (Sun Moon God Sect) — 向问天

**师父**：向问天 (Xiang Wentian)
**位置**：黑木崖（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "riyue_xiang")
**LPC 源码**：`/c/files/git/mud/kungfu/class/riyue/xiang.c`

#### 加入条件 (`apprentice` 块)

- LPC `xiang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen > -50000` 即拒绝（`killair` + 毁灭文案，需 `shen <= -50000`）；`combat_exp>=300000`；`int>=30`；
  满足后 `command("recruit ...")` 收徒。

> LPC `xiang.c`。向问天为日月神教光明右使（gen=13），收徒要求 shen <= -50000，exp>=300000，int>=30。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，22 项，等级 100–260）。

#### 向问天 (riyue_xiang) 自身武功 (LPC `xiang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 280 |
| xixing-xiaofa (吸功入地小法) | 280 |
| tianhuan-shenjue (天幻神诀) | 280 |
| riyue-xinfa (日月心法) | 260 |
| dodge (轻功) | 260 |
| feiyan-zoubi (飞燕走壁) | 260 |
| juechen-shenfa (绝尘神法) | 260 |
| strike (掌法) | 240 |
| qingmang-zhang (青芒掌) | 240 |
| cuff (拳法) | 260 |
| zhenyu-quan (振玉拳) | 260 |
| claw (爪法) | 260 |
| poyue-zhao (破岳抓) | 260 |
| parry (招架) | 280 |
| whip (鞭法) | 280 |
| panlong-suo (霹雳盘龙索) | 280 |
| blade (刀法) | 260 |
| danding-dao (丹碇刀法) | 260 |
| throwing (暗器) | 240 |
| heixue-shenzhen (黑血神针) | 240 |
| martial-cognize (武学修养) | 260 |
| literate (读书写字) | 240 |

#### 不可学习 (no_teach)

- `xixing-xiaofa (吸功入地小法)`（“吸星小法？没听说过。」）。

#### 绝招授予 / 杂项问询 (`inquiry` `ask_skill1` / `ask_skill2`)

- 向问天开放 3 项问询（`ask_functions` 抽取为 `bian`/`skill1`/`skill2` 占位符，ex 端需核对 LPC 实现）：

  1. `赤龙金索` → `ask_bian()`（鞭法绝招，实现待核）。
  2. `跗骨缠魂` → `ask_skill1()`（实现待核）。
  3. `绝命七杀` → `ask_skill2()`（实现待核）。

> 向问天的 `ask_*` 函数体未在此次核读范围内，`ask_functions` 抽取为占位符，ex 端对齐时需逐一核对 LPC 文件中的实现及对应 `can_perform` 键。

---

### 2.64 日月神教 (Sun Moon God Sect) — 三位长老/旗主 (贾布、秦伟邦、上官云)

**师父**：贾布 (Jia Bu)、秦伟邦 (Qin Weibang)、上官云 (Shangguan Yun)
**位置**：黑木崖（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "riyue_jia" / "riyue_qin" / "riyue_shangguan")
**LPC 源码**：`/c/files/git/mud/kungfu/class/riyue/jia.c`、`qin.c`、`shangguan.c`

#### 加入条件 (`apprentice` 块)

- 三位均**先调用 `permit_recruit(ob)`**，失败即返回；

  分项条件：

  - **贾布**（gen=13，青龙堂长老）：`shen > -25000` 即拒绝（需 `shen <= -25000`）；`combat_exp>=200000`；`dagger>=80`。
  - **秦伟邦**（gen=14，旗主）：`shen > 0` 即拒绝（需 `shen <= 0`）；`gender == "女性"` 即拒绝（仅收男弟子）。
  - **上官云**（gen=13，白虎堂长老）：`shen > -30000` 即拒绝（`killair` + 毁灭文案，需 `shen <= -30000`）；`combat_exp>=200000`；`blade>=80`。

#### 可学习武功 (`teach_skills`)

- 三位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 130–180）。

#### 贾布 (Jia Bu) (青龙堂长老) 自身武功 (LPC `riyue/jia.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| riyue-xinfa (日月心法) | 220 |
| tianhuan-shenjue (天幻神诀) | 220 |
| dodge (轻功) | 240 |
| feiyan-zoubi (飞燕走壁) | 240 |
| juechen-shenfa (绝尘神法) | 240 |
| dagger (匕首) | 240 |
| jifeng-cixuefa (疾风刺穴法) | 240 |
| canghong-bifa (苍虹笔法) | 240 |
| claw (爪法) | 200 |
| da-qinna (大擒拿) | 180 |
| xiao-qinna (小擒拿) | 180 |
| strike (掌法) | 200 |
| qingmang-zhang (青芒掌) | 200 |
| parry (招架) | 240 |
| martial-cognize (武学修养) | 180 |
| literate (读书写字) | 220 |

#### 秦伟邦 (Qin Weibang) (旗主) 自身武功 (LPC `riyue/qin.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| riyue-xinfa (日月心法) | 160 |
| dodge (轻功) | 150 |
| feiyan-zoubi (飞燕走壁) | 150 |
| blade (刀法) | 160 |
| danding-dao (丹碇刀法) | 160 |
| parry (招架) | 150 |
| cuff (拳法) | 150 |
| zhenyu-quan (振玉拳) | 150 |
| claw (爪法) | 150 |
| poyue-zhao (破岳抓) | 150 |
| martial-cognize (武学修养) | 150 |
| literate (读书写字) | 160 |

#### 上官云 (Shangguan Yun) (白虎堂长老) 自身武功 (LPC `riyue/shangguan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| tianhuan-shenjue (天幻神诀) | 240 |
| riyue-xinfa (日月心法) | 220 |
| dodge (轻功) | 220 |
| juechen-shenfa (绝尘神法) | 240 |
| feiyan-zoubi (飞燕走壁) | 220 |
| blade (刀法) | 240 |
| danding-dao (丹碇刀法) | 240 |
| shiying-lianhuan (弑鹰九连环) | 240 |
| strike (掌法) | 180 |
| qingmang-zhang (青芒掌) | 180 |
| parry (招架) | 220 |
| cuff (拳法) | 200 |
| zhenyu-quan (振玉拳) | 200 |
| claw (爪法) | 200 |
| poyue-zhao (破岳抓) | 200 |
| martial-cognize (武学修养) | 220 |
| literate (读书写字) | 140 |

#### 不可学习 (no_teach)

- 三位均无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry` `ask_skill1` / `ask_skill2` / `ask_skill3`)

- 贾布：`惊虹一笔` → `ask_skill1()`（`ask_functions` 抽取为 `skill1` 占位符，实现待核）。
- 秦伟邦：`环环相扣` → `ask_skill1()`（`ask_functions` 抽取为 `skill1` 占位符，实现待核）。
- 上官云：`无痕杀` → `ask_skill1()`、`断脉破岳` → `ask_skill2()`、`百鬼恸哭` → `ask_skill3()`（`ask_functions` 抽取为 `skill1`/`skill2`/`skill3` 占位符，实现待核）。

> 贾布/秦伟邦/上官云的 `ask_*` 函数体未在此次核读范围内，`ask_functions` 抽取为占位符，ex 端对齐时需逐一核对 LPC 实现。

---

### 2.65 日月神教 (Sun Moon God Sect) — 六位前辈/长老 (范松、张乘风、张乘云、赵鹤、童百熊、王诚)

**师父**：范松 (Fan Song)、张乘风 (Zhang Chengfeng)、张乘云 (Zhang Chengyun)、赵鹤 (Zhao He)、童百熊 (Tong Baixiong)、王诚 (Wang Cheng)
**位置**：黑木崖（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "riyue_fan" … "riyue_wang")
**LPC 源码**：`/c/files/git/mud/kungfu/class/riyue/fan.c`、`feng.c`、`yun.c`、`zhao.c`、`tong.c`、`wang.c`

#### 加入条件 (`apprentice` 块)

- 六位均**先调用 `permit_recruit(ob)`**，随后直接拒绝，不收任何徒弟：

  - 范松/张乘风/张乘云/赵鹤（gen=7，前辈长老）：`command("say 走开，我不收徒。")`；`return;`。
  - 童百熊（gen=13，风雷堂长老）：`command("say 老夫年岁已大，不再收徒，你去找其他长老好了。")`；`return;`。
  - 王诚（gen=14，旗主）：`command("say 我不收徒，你去找教内的其余长老好了。")`；`return;`。

> 六位均为「名义上的 F_MASTER」但不实际收徒。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 六位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 130–180）。

#### 范松 (Fan Song) (前辈长老) 自身武功 (LPC `riyue/fan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| tianhuan-shenjue (天幻神诀) | 260 |
| riyue-xinfa (日月心法) | 220 |
| dodge (轻功) | 220 |
| juechen-shenfa (绝尘神法) | 220 |
| cuff (拳法) | 240 |
| zhenyu-quan (振玉拳) | 240 |
| claw (爪法) | 240 |
| poyue-zhao (破岳抓) | 240 |
| parry (招架) | 240 |
| hammer (锤法) | 260 |
| pangu-qishi (盘古七势) | 260 |
| club (基本棍法) | 220 |
| jinyuan-gun (金猿棍法) | 220 |
| martial-cognize (武学修养) | 240 |
| literate (读书写字) | 180 |

#### 张乘风 (Zhang Chengfeng) (前辈长老) 自身武功 (LPC `riyue/feng.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| tianhuan-shenjue (天幻神诀) | 260 |
| riyue-xinfa (日月心法) | 220 |
| dodge (轻功) | 220 |
| juechen-shenfa (绝尘神法) | 220 |
| cuff (拳法) | 240 |
| zhenyu-quan (振玉拳) | 240 |
| claw (爪法) | 240 |
| poyue-zhao (破岳抓) | 240 |
| parry (招架) | 240 |
| hammer (锤法) | 220 |
| pangu-qishi (盘古七势) | 220 |
| club (基本棍法) | 260 |
| jinyuan-gun (金猿棍法) | 260 |
| martial-cognize (武学修养) | 240 |
| literate (读书写字) | 180 |

#### 张乘云 (Zhang Chengyun) (前辈长老) 自身武功 (LPC `riyue/yun.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| tianhuan-shenjue (天幻神诀) | 260 |
| riyue-xinfa (日月心法) | 220 |
| dodge (轻功) | 220 |
| juechen-shenfa (绝尘神法) | 220 |
| cuff (拳法) | 240 |
| zhenyu-quan (振玉拳) | 240 |
| claw (爪法) | 240 |
| poyue-zhao (破岳抓) | 240 |
| parry (招架) | 240 |
| hammer (锤法) | 220 |
| pangu-qishi (盘古七势) | 220 |
| club (基本棍法) | 260 |
| jinyuan-gun (金猿棍法) | 260 |
| martial-cognize (武学修养) | 240 |
| literate (读书写字) | 180 |

#### 赵鹤 (Zhao He) (前辈长老) 自身武功 (LPC `riyue/zhao.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| tianhuan-shenjue (天幻神诀) | 260 |
| riyue-xinfa (日月心法) | 220 |
| dodge (轻功) | 220 |
| juechen-shenfa (绝尘神法) | 220 |
| cuff (拳法) | 240 |
| zhenyu-quan (振玉拳) | 240 |
| claw (爪法) | 240 |
| poyue-zhao (破岳抓) | 240 |
| parry (招架) | 240 |
| hammer (锤法) | 260 |
| pangu-qishi (盘古七势) | 260 |
| club (基本棍法) | 220 |
| jinyuan-gun (金猿棍法) | 220 |
| martial-cognize (武学修养) | 240 |
| literate (读书写字) | 180 |

#### 童百熊 (Tong Baixiong) (风雷堂长老) 自身武功 (LPC `riyue/tong.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| tianhuan-shenjue (天幻神诀) | 240 |
| riyue-xinfa (日月心法) | 220 |
| dodge (轻功) | 220 |
| juechen-shenfa (绝尘神法) | 220 |
| cuff (拳法) | 220 |
| zhenyu-quan (振玉拳) | 220 |
| claw (爪法) | 220 |
| poyue-zhao (破岳抓) | 220 |
| parry (招架) | 220 |
| hammer (锤法) | 240 |
| pangu-qishi (盘古七势) | 240 |
| club (基本棍法) | 220 |
| jinyuan-gun (金猿棍法) | 220 |
| martial-cognize (武学修养) | 220 |
| literate (读书写字) | 180 |

#### 王诚 (Wang Cheng) (旗主) 自身武功 (LPC `riyue/wang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| riyue-xinfa (日月心法) | 160 |
| dodge (轻功) | 150 |
| feiyan-zoubi (飞燕走壁) | 150 |
| blade (刀法) | 160 |
| danding-dao (丹碇刀法) | 160 |
| parry (招架) | 150 |
| cuff (拳法) | 150 |
| zhenyu-quan (振玉拳) | 150 |
| claw (爪法) | 150 |
| poyue-zhao (破岳抓) | 150 |
| martial-cognize (武学修养) | 150 |
| literate (读书写字) | 160 |

#### 不可学习 (no_teach)

- 六位均无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry`)

- 范松：`破阳神斧` → `ask_fu()`、`开天辟地` → `ask_skill1()`（`ask_functions` 抽取为 `fu`/`skill1` 占位符，实现待核）。
- 张乘风：`南海神木` → `ask_gun()`、`乾坤一击` → `ask_skill1()`、`上崖/回崖/回去` → `ask_back()`（`ask_functions` 抽取为占位符，实现待核）。
- 童百熊、王诚、张乘云、赵鹤：无特殊问询，无绝招授予。

> 范松/张乘风的 `ask_*` 函数体未在此次核读范围内，`ask_functions` 抽取为占位符，ex 端对齐时需逐一核对 LPC 实现。

---
