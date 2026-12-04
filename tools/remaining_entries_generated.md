### 2.186 嵩山派 (Songshan Sect) — 左冷禅 (Zuo Lengchan)

**师父**：左冷禅
**位置**：嵩山铁梁（`songshan.ucl` room `tieliang`）
**数据文件**：`data/world/songshan.ucl` (characters "zuo"，room `tieliang`)
**LPC 源码**：`/c/files/git/mud/kungfu/class/songshan/zuo.c`

#### 加入条件 (`apprentice` 块)

- LPC `songshan/zuo.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：`shen <= -30000`（侠义高于 -30000 直接拒收：「我最看不惯你们这些侠义之士」）→ `combat_exp >= 360000` → `songshan-jian >= 160` → `songshan-xinfa >= 160`；
  满足后 `command("haha")` + `command("say 孺子可教，孺子可教。今日我就收下你吧。")` + `command("recruit ...")`。
  UCL `apprentice` 块对齐：`permit_recruit = true`、`no_min_shen = true`、`max_shen = -30000`、`min_exp = 360000`、`recruit_skill_order = ["songshan-jian","songshan-xinfa"]`、`min_skills = { songshan_jian = 160, songshan_xinfa = 160 }`。

> 左冷禅（嵩山派掌门，`shen_type=-1`，gen 13，class=swordsman）。**只收阴面玩家**（`max_shen = -30000`，`no_min_shen = true` 以免缺省 `min_shen=0` 把负侠义玩家全拒），另有 exp>=360000、嵩山剑法>=160、嵩山心法>=160。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 19 门：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| cuff (拳法) | 240 | 0 |
| strike (掌法) | 260 | 0 |
| sword (剑法) | 260 | 0 |
| force (内功) | 280 | 0 |
| parry (招架) | 240 | 0 |
| dodge (轻功) | 240 | 0 |
| lingxu_bu (灵虚步) | 240 | 0 |
| songshan_jian (嵩山剑) | 260 | 0 |
| lingyun_jian (凌云剑法) | 260 | 0 |
| chuanyue_jian (穿月剑法) | 260 | 0 |
| jiuqu_jian (九曲剑) | 260 | 0 |
| poyang_jian (破阳冷光剑) | 260 | 0 |
| songshan_xinfa (嵩山心法) | 280 | 0 |
| hanbing_zhenqi (寒冰真气) | 280 | 0 |
| hanbing_zhang (寒冰掌) | 260 | 0 |
| songshan_zhang (嵩山掌) | 260 | 0 |
| songshan_quan (嵩山拳) | 240 | 0 |
| literate (读书写字) | 220 | 0 |
| martial_cognize (武学修养) | 200 | 0 |

#### 左冷禅 自身武功 (LPC `songshan/zuo.c`)

| 武功 | 等级 |
|------|------|
| cuff (拳法) | 240 |
| strike (掌法) | 260 |
| sword (剑法) | 260 |
| force (内功) | 280 |
| parry (招架) | 240 |
| dodge (轻功) | 240 |
| lingxu-bu (灵虚步) | 240 |
| songshan-jian (嵩山剑) | 260 |
| lingyun-jian (凌云剑法) | 260 |
| chuanyue-jian (穿月剑法) | 260 |
| jiuqu-jian (九曲剑) | 260 |
| poyang-jian (破阳冷光剑) | 260 |
| songshan-xinfa (嵩山心法) | 280 |
| hanbing-zhenqi (寒冰真气) | 280 |
| hanbing-zhang (寒冰掌) | 260 |
| songshan-zhang (嵩山掌) | 260 |
| songshan-quan (嵩山拳) | 240 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

- 无 `inquiry` 绝招授予，无特殊问询。

---

### 2.187 嵩山派 (Songshan Sect) — 狄修 (Di Xiu)

**师父**：狄修
**位置**：嵩山铁梁（`songshan.ucl` room `tieliang`）
**数据文件**：`data/world/songshan.ucl` (characters "di"，room `tieliang`)
**LPC 源码**：`/c/files/git/mud/kungfu/class/songshan/di.c`

#### 加入条件 (`apprentice` 块)

- LPC `songshan/di.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  唯一门槛：`shen >= 0`（负侠义拒收：「你这人不做好事，我嵩山派可容你不得。」）；
  满足后 `command("say 既然如此，那你以后就跟着我吧。")` + `command("recruit ...")`。
  UCL `apprentice` 块对齐：`permit_recruit = true`、`min_shen_deny = "你这人不做好事，我嵩山派可容你不得。"`、`accept_msg = "既然如此，那你以后就跟着我吧。"`。

> 狄修（嵩山派弟子，`shen_type=1`，gen 14，class=swordsman）。门槛仅 `shen >= 0`，是嵩山派三位中最低的一位。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 13 门：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| cuff (拳法) | 60 | 0 |
| songshan_quan (嵩山拳) | 60 | 0 |
| strike (掌法) | 60 | 0 |
| songshan_zhang (嵩山掌) | 60 | 0 |
| sword (剑法) | 80 | 0 |
| songshan_jian (嵩山剑) | 80 | 0 |
| force (内功) | 80 | 0 |
| parry (招架) | 60 | 0 |
| dodge (轻功) | 60 | 0 |
| lingxu_bu (灵虚步) | 60 | 0 |
| songshan_xinfa (嵩山心法) | 80 | 0 |
| literate (读书写字) | 80 | 0 |
| martial_cognize (武学修养) | 60 | 0 |

#### 狄修 自身武功 (LPC `songshan/di.c`)

| 武功 | 等级 |
|------|------|
| cuff (拳法) | 60 |
| songshan-quan (嵩山拳) | 60 |
| strike (掌法) | 60 |
| songshan-zhang (嵩山掌) | 60 |
| sword (剑法) | 80 |
| songshan-jian (嵩山剑) | 80 |
| force (内功) | 80 |
| parry (招架) | 60 |
| dodge (轻功) | 60 |
| songshan-jian (嵩山剑) | 80 |
| lingxu-bu (灵虚步) | 60 |
| songshan-xinfa (嵩山心法) | 80 |
| literate (读书写字) | 80 |
| martial-cognize (武学修养) | 60 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

- 无 `inquiry` 绝招授予，无特殊问询。

---

### 2.188 嵩山派 (Songshan Sect) — 费彬 (Fei Bin)

**师父**：费彬
**位置**：嵩山铁梁（`songshan.ucl` room `tieliang`）
**数据文件**：`data/world/songshan.ucl` (characters "fei"，room `tieliang`)
**LPC 源码**：`/c/files/git/mud/kungfu/class/songshan/fei.c`

#### 加入条件 (`apprentice` 块)

- LPC `songshan/fei.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：`shen >= 30000` → `combat_exp >= 200000` → `songshan-jian >= 120` → `songshan-xinfa >= 100`；
  满足后 `command("haha")` + `command("recruit ...")`。
  UCL `apprentice` 块对齐：`permit_recruit = true`、`min_shen = 30000`、`min_exp = 200000`、`recruit_skill_order = ["songshan-jian","songshan-xinfa"]`、`min_skills = { songshan_jian = 120, songshan_xinfa = 100 }`。

> 费彬（嵩山派护法，`shen_type=1`，gen 13，class=swordsman）。嵩山三师中唯一要求**正侠义**（shen>=30000）的一位，另需 exp>=200000、嵩山剑法>=120、嵩山心法>=100。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 16 门：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| cuff (拳法) | 200 | 0 |
| strike (掌法) | 220 | 0 |
| sword (剑法) | 220 | 0 |
| force (内功) | 200 | 0 |
| parry (招架) | 200 | 0 |
| dodge (轻功) | 200 | 0 |
| songshan_jian (嵩山剑) | 220 | 0 |
| lingyun_jian (凌云剑法) | 220 | 0 |
| chuanyue_jian (穿月剑法) | 220 | 0 |
| jiuqu_jian (九曲剑) | 220 | 0 |
| songshan_xinfa (嵩山心法) | 200 | 0 |
| songyang_zhang (嵩阳掌) | 200 | 0 |
| songshan_zhang (嵩山掌) | 200 | 0 |
| songshan_quan (嵩山拳) | 200 | 0 |
| literate (读书写字) | 200 | 0 |
| martial_cognize (武学修养) | 180 | 0 |

#### 费彬 自身武功 (LPC `songshan/fei.c`)

| 武功 | 等级 |
|------|------|
| cuff (拳法) | 200 |
| strike (掌法) | 220 |
| sword (剑法) | 220 |
| force (内功) | 200 |
| parry (招架) | 200 |
| dodge (轻功) | 200 |
| songshan-jian (嵩山剑) | 220 |
| lingyun-jian (凌云剑法) | 220 |
| chuanyue-jian (穿月剑法) | 220 |
| jiuqu-jian (九曲剑) | 220 |
| songshan-xinfa (嵩山心法) | 200 |
| songyang-zhang (嵩阳掌) | 200 |
| songshan-zhang (嵩山掌) | 200 |
| songshan-quan (嵩山拳) | 200 |
| literate (读书写字) | 200 |
| martial-cognize (武学修养) | 180 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

- 无 `inquiry` 绝招授予，无特殊问询。

---

### 2.189 古墓派 (Gumu Sect) — 林朝英 (Lin Chaoying)

**师父**：林朝英
**位置**：古墓密室（`gumu.ucl` room `mishi8`）
**数据文件**：`data/world/clone_lib.ucl` (characters "gumu_lin")；落位 `data/world/gumu.ucl` room `mishi8`
**LPC 源码**：`/c/files/git/mud/kungfu/class/gumu/lin.c`

#### 加入条件 (`apprentice` 块)

- LPC `gumu/lin.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：师父名不得为「李莫愁」（`reject_master_name`：「我林朝英可不收那叛徒的徒弟。」）→ `int >= 35`（「我古墓派的功夫最讲一个悟字」）→ `yunv-xinjing >= 120`；
  满足后 `command("say 好吧，看你也是性情中人，我就收下你这个徒弟了。")` + `command("recruit ...")`。
  UCL `apprentice` 块对齐：`permit_recruit = true`、`reject_master_name = "李莫愁"`、`hard_min_int = 35`、`no_min_shen = true`、`min_skills = { yunv_xinjing = 120 }`。

> 林朝英（古墓派开山祖师，`shen_type=1`，gen 1，女性）。**不收李莫愁的徒弟**，另需 int>=35、玉女心经>=120；无侠义门槛（`no_min_shen = true`）。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 11 门（全部 `max = 320`、`gongxian = 0`）：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| force (内功) | 320 | 0 |
| sword (剑法) | 320 | 0 |
| suxin_jian (玉女素心剑) | 320 | 0 |
| dodge (轻功) | 320 | 0 |
| parry (招架) | 320 | 0 |
| unarmed (拳脚) | 320 | 0 |
| meinv_quan (美女拳) | 320 | 0 |
| strike (掌法) | 320 | 0 |
| tianluo_diwang (天罗地网掌) | 320 | 0 |
| whip (鞭法) | 320 | 0 |
| yinsuo_jinling (银索金铃) | 320 | 0 |

#### 林朝英 自身武功 (LPC `gumu/lin.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 320 |
| suxin-jue (素心诀) | 320 |
| yunv-xinjing (玉女心经) | 320 |
| sword (剑法) | 320 |
| yunv-jian (玉女剑法) | 320 |
| suxin-jian (玉女素心剑) | 320 |
| dodge (轻功) | 320 |
| yunv-shenfa (玉女身法) | 320 |
| parry (招架) | 320 |
| unarmed (拳脚) | 320 |
| meinv-quan (美女拳) | 320 |
| strike (掌法) | 320 |
| tianluo-diwang (天罗地网掌) | 320 |
| whip (鞭法) | 320 |
| yinsuo-jinling (银索金铃) | 320 |
| literate (读书写字) | 300 |
| taoism (道学心法) | 300 |
| throwing (暗器) | 320 |
| yufeng-zhen (玉蜂针) | 320 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

- 无 `inquiry` 绝招授予，无特殊问询。

---

### 2.190 古墓派 (Gumu Sect) — 杨过 (Yang Guo)

**师父**：杨过
**位置**：古墓后厅（`gumu.ucl` room `houting`）
**数据文件**：`data/world/clone_lib.ucl` (characters "gumu_yang")；落位 `data/world/gumu.ucl` room `houting`
**LPC 源码**：`/c/files/git/mud/kungfu/class/gumu/yang.c`

#### 加入条件 (`apprentice` 块)

- LPC `gumu/yang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：`str >= 45`（「连玄铁剑都拿不动，怎么做我徒弟。」）→ `yunv-xinjing >= 120` → `max_neili >= 2000`；
  满足后 `command("say 好吧，看你资质尚可，我就收下你这个徒弟了。")` + `command("recruit ...")`。
  UCL `apprentice` 块对齐：`gate_order = "lpc_gumu_yang"`、`permit_recruit = true`、`min_str = 45`、`no_min_shen = true`、`min_skills = { yunv_xinjing = 120 }`、`min_max_neili = 2000`。

> 杨过（古墓派传人，`shen_type=1`，gen 3）。门槛为 **str>=45**（玄铁剑）、玉女心经>=120、内力上限>=2000；无侠义门槛。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 18 门（`max` 340–390、`gongxian = 0`）：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| force (内功) | 390 | 0 |
| yunv_xinjing (玉女心经) | 390 | 0 |
| surge_force (怒海狂涛) | 390 | 0 |
| sword (剑法) | 380 | 0 |
| yunv_jian (玉女剑法) | 380 | 0 |
| quanzhen_jian (全真剑) | 380 | 0 |
| xuantie_jian (玄铁剑法) | 380 | 0 |
| dodge (轻功) | 350 | 0 |
| yunv_shenfa (玉女身法) | 350 | 0 |
| parry (招架) | 385 | 0 |
| unarmed (拳脚) | 385 | 0 |
| meinv_quan (美女拳) | 370 | 0 |
| strike (掌法) | 380 | 0 |
| sad_strike (黯然销魂掌) | 380 | 0 |
| fireice_strike (烈焰寒冰掌) | 380 | 0 |
| tianluo_diwang (天罗地网掌) | 360 | 0 |
| throwing (暗器) | 340 | 0 |
| yufeng_zhen (玉蜂针) | 340 | 0 |

#### 杨过 自身武功 (LPC `gumu/yang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 390 |
| yunv-xinjing (玉女心经) | 390 |
| surge-force (怒海狂涛) | 390 |
| sword (剑法) | 380 |
| yunv-jian (玉女剑法) | 380 |
| quanzhen-jian (全真剑) | 380 |
| xuantie-jian (玄铁剑法) | 380 |
| dodge (轻功) | 350 |
| yunv-shenfa (玉女身法) | 350 |
| parry (招架) | 385 |
| unarmed (拳脚) | 385 |
| meinv-quan (美女拳) | 370 |
| strike (掌法) | 380 |
| sad-strike (黯然销魂掌) | 380 |
| fireice-strike (烈焰寒冰掌) | 380 |
| tianluo-diwang (天罗地网掌) | 360 |
| literate (读书写字) | 250 |
| taoism (道学心法) | 300 |
| medical (医术) | 380 |
| throwing (暗器) | 340 |
| yufeng-zhen (玉蜂针) | 340 |
| martial-cognize (武学修养) | 300 |
| sad-strike (黯然销魂掌) | 10 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

- 无 `inquiry` 绝招授予，无特殊问询。

---

### 2.191 星宿派 (Xingxiu Sect) — 摘星子 (Zhai Xingzi)

**师父**：摘星子
**位置**：星宿海（`xiyu.ucl` room `xxh1`）
**数据文件**：`data/world/clone_lib.ucl` (characters "xingxiu_zhaixing")；落位 `data/world/xiyu.ucl` room `xxh1`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xingxiu/zhaixing.c`

#### 加入条件 (`apprentice` 块)

- LPC `xingxiu/zhaixing.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`**；
  唯一门槛：`shen <= 0`（正侠义拒收：「老仙最讨厌你们这些正道中人，你还是回去吧！」）；
  满足后 `command("say 好吧，我就收下你了。")` + `welcome(ob)` + `command("recruit ...")`。
  UCL `apprentice` 块对齐：`permit_recruit = true`、`no_min_shen = true`、`max_shen = 0`、`accept_msg = "好吧，我就收下你了。"`。

> 摘星子（星宿派弟子，`shen_type=-1`，gen 2，class=fighter）。**只收非正侠义玩家**（`max_shen = 0`），无经验/技能门槛，是星宿派最易拜的师父。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 18 门（`max` 120–140、`gongxian = 0`）：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| force (内功) | 140 | 0 |
| guixi_gong (归心功) | 140 | 0 |
| throwing (暗器) | 120 | 0 |
| feixing_shu (飞星输神) | 120 | 0 |
| dodge (轻功) | 120 | 0 |
| zhaixing_gong (绝星掌) | 120 | 0 |
| whip (鞭法) | 120 | 0 |
| chanhun_suo (缠魂索) | 120 | 0 |
| strike (掌法) | 120 | 0 |
| chousui_zhang (抽髓掌) | 120 | 0 |
| claw (爪法) | 120 | 0 |
| sanyin_wugongzhao (三阴蜘掌) | 120 | 0 |
| parry (招架) | 120 | 0 |
| staff (杖法) | 120 | 0 |
| tianshan_zhang (天山杖法) | 120 | 0 |
| poison (用毒) | 140 | 0 |
| medical (医术) | 120 | 0 |
| xingxiu_qishu (星宿奇术) | 140 | 0 |

#### 摘星子 自身武功 (LPC `xingxiu/zhaixing.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| huagong-dafa (化功大法) | 140 |
| guixi-gong (归心功) | 140 |
| throwing (暗器) | 120 |
| feixing-shu (飞星输神) | 120 |
| dodge (轻功) | 120 |
| zhaixing-gong (绝星掌) | 120 |
| whip (鞭法) | 120 |
| chanhun-suo (缠魂索) | 120 |
| strike (掌法) | 120 |
| chousui-zhang (抽髓掌) | 120 |
| claw (爪法) | 120 |
| sanyin-wugongzhao (三阴蜘掌) | 120 |
| parry (招架) | 120 |
| staff (杖法) | 120 |
| tianshan-zhang (天山杖法) | 120 |
| poison (用毒) | 140 |
| medical (医术) | 120 |
| xingxiu-qishu (星宿奇术) | 140 |

#### 不可学习 (no_teach)

- `huagong-dafa (化功大法)` — 化功大法要老仙亲自传授。

#### 绝招授予 / `inquiry`

  1. `炼心弹` → `give_item`（`xiyu:lianxindan`，`count = dan_count`、`family="星宿派"`）
  2. `秘籍` → `give_item`（`clone_lib:throw_book`，`count = book_count`、`family="星宿派"`）
  3. `天山器法` → `give_item`（`clone_lib:throw_book`，`count = book_count`、`family="星宿派"`）
  4. `如蛆附骨` → `sect_master_grant`（`tianshan-zhang/fugu`、`max_shen=-2200`、`min_gongxian=80`）
  5. `冰雪纷飞` → `sect_master_grant`（`tianshan-zhang/xue`、`max_shen=-22000`、`min_gongxian=80`）
  6. `满天花雨` → `sect_master_grant`（`feixing-shu/hua`、`max_shen=-5500`、`min_gongxian=400`）
  7. `锁魂势` → `sect_master_grant`（`chanhun-suo/suo`、`max_shen=-6500`、`min_gongxian=400`）
  8. `三阴毒爪` → `sect_master_grant`（`sanyin-wugongzhao/zhua`、`max_shen=-7000`、`min_gongxian=500`）
  9. `腐尸毒` → `sect_master_grant`（`chousui-zhang/shi`、`max_shen=-10000`、`min_gongxian=500`）

---

### 2.192 无门派 (Ultra · 剑法大宗师) — 独孤求败 (Dugu Qiubai)

**师父**：独孤求败
**位置**：华山山洞（`huashan.ucl` room `shandong`；LPC startroom `/d/huashan/shandong`）
**数据文件**：`data/world/huashan.ucl` (characters "ultra_dugu"，room `shandong`)
**LPC 源码**：`/c/files/git/mud/kungfu/class/ultra/dugu.c`

#### 加入条件 (`apprentice` 块)

- LPC `ultra/dugu.c` **无 `attempt_apprentice`**（`attempt_apprentice: null`），不参与常规拜师流程。
  LPC `recognize_apprentice(object me, string skill)` **整段被 `/* ... */` 注释禁用**：原逻辑要求 `character == "狡黠多变"`、`ultrap(me)`（大宗师）、技能 < 180、`never-defeated` 需先置 `can_learn/dugu/never-defeated` —— 已全部失效。
  **UCL 实现**：`characters "ultra_dugu"` 位于 zone 文件 `data/world/huashan.ucl`（startroom `/d/huashan/shandong`），与 LPC 一致**不放 `apprentice` / `teach` 块**；`ask_handler = "Kantele.NPC.Ultra"`、`ultra { category = "weapon", opinion_type = "兵器功夫", opinions = ["sword","blade","staff","hammer","club","whip","dagger"] }`。`clone_lib.ucl` / `liuxi.ucl` 仅以木剑 `owner = "独孤求败"` 引用，属物品归属、非角色实体。

> 独孤求败（剑魔，无 `create_family`，`shen_type=1`）。**不收徒、不授艺**（`recognize_apprentice` 已注释禁用）。LPC 独有：`accept_kill` 要求 `combat_exp >= 500000`，否则一掌打昏；`ask_opinion` 走「大宗师评价」系统。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不开放 `teach_skills`。

#### 独孤求败 自身武功 (LPC `ultra/dugu.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 500 |
| sword (剑法) | 500 |
| blade (刀法) | 500 |
| staff (杖法) | 500 |
| hammer (锤法) | 500 |
| club (基本棍法) | 500 |
| whip (鞭法) | 500 |
| dagger (匕首) | 500 |
| throwing (暗器) | 500 |
| parry (招架) | 500 |
| dodge (轻功) | 500 |
| force (内功) | 500 |
| never-defeated (不败神功) | 500 |
| martial-cognize (武学修养) | 500 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []；`inquiry` 为 7 条纯文本（UCL `inquiries`，均无门槛），另有大宗师评价系统：

  1. `独孤九剑` → 纯文本（剑意非剑招）
  2. `剑意` → 纯文本（剑招为形、剑意为神，笔录于「独孤九剑残本」）
  3. `空室` → 纯文本（华山山洞峭壁、六锁机关）
  4. `锁` → 纯文本（六把火炬点燃即开锁）
  5. `无招胜有招` → 纯文本（「那就是独孤九剑的最高境界！」）
  6. `独孤九剑残本` → 纯文本（拿来残本可传其精妙）
  7. `武学修养` → 纯文本（martial-cognize 乃武术大义）
  8. `评价` → `ultra` 评价系统（`ask_handler = "Kantele.NPC.Ultra"`，`calc_mode = "action"`，需持兵器）

---

### 2.193 无门派 (Ultra · 轻功大宗师) — 葵花太监 (Kuihua Taijian)

**师父**：葵花太监
**位置**：北京山路（`beijing.ucl` room `shanlu3`；LPC startroom `/d/beijing/shanlu3`）
**数据文件**：`data/world/beijing.ucl` (characters "ultra_kuihua"，room `shanlu3`)
**LPC 源码**：`/c/files/git/mud/kungfu/class/ultra/kuihua.c`

#### 加入条件 (`apprentice` 块)

- LPC `ultra/kuihua.c` **无 `attempt_apprentice`**；`recognize_apprentice` **整段注释禁用**。
  UCL `characters "ultra_kuihua"`（`data/world/beijing.ucl`）**无 `apprentice` / `teach` 块**，与 LPC 一致：不收徒、不授艺。

> 葵花太监（大宗师·轻功，`shen_type=1`，title「大宗师」）。**不收徒、不授艺**；UCL 用 `ultra` 块 + `ask_handler = "Kantele.NPC.Ultra"` 提供「大宗师评价」系统。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不开放 `teach_skills`。

#### 葵花太监 自身武功 (LPC `ultra/kuihua.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 500 |
| finger (指法) | 500 |
| parry (招架) | 500 |
| dodge (轻功) | 500 |
| force (内功) | 500 |
| sword (剑法) | 500 |
| kuihua-mogong (葵花魔功) | 500 |
| martial-cognize (武学修养) | 500 |
| literate (读书写字) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

  1. `葵花宝典` → 纯文本（「那是我写的一本关于轻功方面的心得，怎么，你有兴趣？」）
  2. `武学修养` → 纯文本（「学习深奥武功，没有深厚的武学修养(martial-cognize)，提也休提！」）
  3. `评价` → `ultra` 评价系统（`ask_handler = "Kantele.NPC.Ultra"`）

---

### 2.194 无门派 (Ultra · 内家大宗师) — 霍山 (Huo Shan)

**师父**：霍山
**位置**：明教悬天石（`mingjiao.ucl` room `xuantianshi`；LPC startroom `/d/mingjiao/xuantianshi`）
**数据文件**：`data/world/mingjiao.ucl` (characters "ultra_huoshan"，room `xuantianshi`)
**LPC 源码**：`/c/files/git/mud/kungfu/class/ultra/huoshan.c`

#### 加入条件 (`apprentice` 块)

- LPC `ultra/huoshan.c` **无 `attempt_apprentice`**；`recognize_apprentice` **整段注释禁用**。
  UCL `characters "ultra_huoshan"`（`data/world/mingjiao.ucl`）**无 `apprentice` / `teach` 块**，与 LPC 一致：不收徒、不授艺。

> 霍山（大宗师·内家，`shen_type=1`，title「大宗师」，class=fighter）。**不收徒、不授艺**；UCL 用 `ultra` 块 + `Kantele.NPC.Ultra` 提供评价系统。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不开放 `teach_skills`。

#### 霍山 自身武功 (LPC `ultra/huoshan.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 500 |
| parry (招架) | 500 |
| dodge (轻功) | 500 |
| force (内功) | 500 |
| sword (剑法) | 500 |
| jiuyang-shengong (九阳神功) | 500 |
| qiankun-danuoyi (乾坤大挪移) | 500 |
| martial-cognize (武学修养) | 500 |
| literate (读书写字) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

  1. `乾坤大挪移` → 纯文本（「嘿，这东西乃是我中年时所创，算不得什么。」）
  2. `武学修养` → 纯文本（「好好提高自己的武学修养(martial-cognize)，到时候什么武功都如小儿科！」）
  3. `评价` → `ultra` 评价系统（`ask_handler = "Kantele.NPC.Ultra"`）

---

### 2.195 无门派 (Ultra · 拳脚大宗师) — 黄裳 (Huang Shang)

**师父**：黄裳
**位置**：大理泸水沿岸（`dali.ucl` room `lushui`；LPC startroom `/d/dali/lushui`）
**数据文件**：`data/world/dali.ucl` (characters "ultra_huang"，room `lushui`)
**LPC 源码**：`/c/files/git/mud/kungfu/class/ultra/huang.c`

#### 加入条件 (`apprentice` 块)

- LPC `ultra/huang.c` **无 `attempt_apprentice`**；`recognize_apprentice` **整段注释禁用**。
  UCL `characters "ultra_huang"`（`data/world/dali.ucl`）**无 `apprentice` / `teach` 块**，与 LPC 一致：不收徒、不授艺。

> 黄裳（大宗师·拳脚，`shen_type=1`，title「大宗师」）。**不收徒、不授艺**。UCL `inquiries` 两条纯文本（九阴真经 / 武学修养），另有 `ultra` 块：`category = "unarmed"`、`opinions = ["unarmed","finger","strike","cuff","hand","claw"]`、`accept` 收集 `clone_lib:zhenjing1` / `zhenjing2`（九阴真经上下册）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不开放 `teach_skills`。

#### 黄裳 自身武功 (LPC `ultra/huang.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 500 |
| finger (指法) | 500 |
| claw (爪法) | 500 |
| strike (掌法) | 500 |
| hand (手法) | 500 |
| cuff (拳法) | 500 |
| parry (招架) | 500 |
| dodge (轻功) | 500 |
| force (内功) | 500 |
| jiuyin-shengong (九阴神功) | 500 |
| martial-cognize (武学修养) | 500 |
| literate (读书写字) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

  1. `九阴真经` → 纯文本回答（「想不到当年我随手写的一本武学心得竟成为危害江湖的不祥之物。」）
  2. `武学修养` → 纯文本回答（「武学修养(martial-cognize)不到家，还谈什么武功呢？」）
  3. `摄心大法` → LPC `accept_ask` 路径：需集齐九阴真经上、下册交还 → 授 `can_perform/jiuyin-shengong/xin`；UCL 以 `ultra.msgs.skill_need_books` 呈现，ex 由 `Kantele.NPC.Ultra` 在献书达标时落地该绝招标记。

---
