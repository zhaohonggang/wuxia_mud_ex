### 2.144 桃花岛 (Taohua Island) — 黄蓉 (Huang Rong)

**师父**：黄蓉
**位置**：桃花岛（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "taohua_rong")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/taohua/rong.c`

#### 加入条件 (`apprentice` 块)

- LPC `taohua/rong.c` `attempt_apprentice` 直接 `return`（LPC `permit_recruit` 直接 return 0「现在国难当头，我哪里有时间收徒啊。」，无自定义收徒逻辑，无 min_exp/min_skills/shen 门控）。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "现在国难当头，我哪里有时间收徒啊。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，黄蓉不收任何徒弟。

> 黄蓉为桃花岛岛主黄药师独生女（gen 2，scholar，女性，绰号「丐帮前任帮主」）。**不收徒**（`deny_all=true`，`deny_msg="现在国难当头，我哪里有时间收徒啊。"`）。UCL 有 `teach` 块（27 项武功，gongxian=0，family="桃花岛"）；无 `no_teach`，无 `ask_*` 函数，无 `inquiry` 绝招授予。自身武功 27 项（见下表）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 240 | 0 |
| bibo_shengong (碧波神功) | 240 | 0 |
| luoying_xinfa (落英心法) | 220 | 0 |
| hand (手法) | 240 | 0 |
| strike (掌法) | 240 | 0 |
| pikong_zhang (劈空掌) | 220 | 0 |
| luoying_shenzhang (落英神掌) | 240 | 0 |
| dodge (轻功) | 240 | 0 |
| anying_fuxiang (暗影浮香) | 240 | 0 |
| parry (招架) | 220 | 0 |
| sword (剑法) | 220 | 0 |
| luoying_shenjian (落英神剑) | 220 | 0 |
| yuxiao_jian (玉箫剑) | 220 | 0 |
| lanhua_shou (兰花手) | 240 | 0 |
| staff (杖法) | 240 | 0 |
| dagou_bang (打狗棒法) | 240 | 0 |
| unarmed (拳脚) | 200 | 0 |
| xiaoyaoyou (逍遥游拳法) | 200 | 0 |
| throwing (暗器) | 200 | 0 |
| mantianhuayu_zhen (满天花雨掷金针) | 200 | 0 |
| qimen_wuxing (奇门五行) | 280 | 0 |
| count (算术) | 280 | 0 |
| jingluo_xue (经络学) | 260 | 0 |
| literate (读书写字) | 280 | 0 |
| mathematics (数学) | 280 | 0 |
| cooking (基本厨艺) | 280 | 0 |
| martial_cognize (武学修养) | 220 | 0 |

#### 黄蓉 (taohua_rong) 自身武功 (LPC `taohua/rong.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| bibo-shengong (碧波神功) | 240 |
| luoying-xinfa (落英心法) | 220 |
| hand (手法) | 240 |
| strike (掌法) | 240 |
| pikong-zhang (劈空掌) | 220 |
| luoying-shenzhang (落英神掌) | 240 |
| dodge (轻功) | 240 |
| anying-fuxiang (暗影浮香) | 240 |
| parry (招架) | 220 |
| sword (剑法) | 220 |
| luoying-shenjian (落英神剑) | 220 |
| yuxiao-jian (玉箫剑) | 220 |
| lanhua-shou (兰花手) | 240 |
| staff (杖法) | 240 |
| dagou-bang (打狗棒法) | 240 |
| unarmed (拳脚) | 200 |
| xiaoyaoyou (逍遥游拳法) | 200 |
| throwing (暗器) | 200 |
| mantianhuayu-zhen (满天花雨掷金针) | 200 |
| qimen-wuxing (奇门五行) | 280 |
| count (算术) | 280 |
| jingluo-xue (经络学) | 260 |
| literate (读书写字) | 280 |
| mathematics (数学) | 280 |
| cooking (基本厨艺) | 280 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
