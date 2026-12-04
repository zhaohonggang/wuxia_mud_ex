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
| force | 240 | 0 |
| bibo_shengong | 240 | 0 |
| luoying_xinfa | 220 | 0 |
| hand | 240 | 0 |
| strike | 240 | 0 |
| pikong_zhang | 220 | 0 |
| luoying_shenzhang | 240 | 0 |
| dodge | 240 | 0 |
| anying_fuxiang | 240 | 0 |
| parry | 220 | 0 |
| sword | 220 | 0 |
| luoying_shenjian | 220 | 0 |
| yuxiao_jian | 220 | 0 |
| lanhua_shou | 240 | 0 |
| staff | 240 | 0 |
| dagou_bang | 240 | 0 |
| unarmed | 200 | 0 |
| xiaoyaoyou | 200 | 0 |
| throwing | 200 | 0 |
| mantianhuayu_zhen | 200 | 0 |
| qimen_wuxing | 280 | 0 |
| count | 280 | 0 |
| jingluo_xue | 260 | 0 |
| literate | 280 | 0 |
| mathematics | 280 | 0 |
| cooking | 280 | 0 |
| martial_cognize | 220 | 0 |

#### 黄蓉 (taohua_rong) 自身武功 (LPC `taohua/rong.c`)

| 武功 | 等级 |
|------|------|
| force | 240 |
| bibo-shengong | 240 |
| luoying-xinfa | 220 |
| hand | 240 |
| strike | 240 |
| pikong-zhang | 220 |
| luoying-shenzhang | 240 |
| dodge | 240 |
| anying-fuxiang | 240 |
| parry | 220 |
| sword | 220 |
| luoying-shenjian | 220 |
| yuxiao-jian | 220 |
| lanhua-shou | 240 |
| staff | 240 |
| dagou-bang | 240 |
| unarmed | 200 |
| xiaoyaoyou | 200 |
| throwing | 200 |
| mantianhuayu-zhen | 200 |
| qimen-wuxing | 280 |
| count | 280 |
| jingluo-xue | 260 |
| literate | 280 |
| mathematics | 280 |
| cooking | 280 |
| martial-cognize | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
