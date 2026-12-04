### 2.171 五毒教 (Wudu Sect) — 岑其斯 (Cen Qisi)

**师父**：岑其斯
**位置**：五毒教/万毒窟（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/wudu/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "wudu_cenqisi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudu/cenqisi.c`

#### 加入条件 (`apprentice` 块)

- LPC `cenqisi.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -5000 拒绝（说「做我五毒教弟子必须心狠手辣。」），再按 wudu-xinfa < 40 / wudu-qishu < 30 拒绝，达标后 nod/recruit。
  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`reject_master_name = "何铁手"`。
  shen 门：shen > -5000 拒。技能门：wudu_xinfa >= 40 且 wudu_qishu >= 30（AND 门）。
  门神：permit_recruit 先行，再 shen > -5000 拒，再 wudu_xinfa/wudu_qishu AND 门，达标后 recruit，授 title「五毒教护法」。

> 岑其斯为五毒教护法（gen ?, 男性，shen_type=-1 阴派，title「五毒教护法」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen <= -5000 → wudu_xinfa>=40 && wudu_qishu>=30 → recruit。无 `teach` 块，不授常规武功。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授常规武功（仅 via `inquiry` 绝招授予）。

#### 岑其斯 (wudu_cenqisi) 自身武功 (LPC `wudu/cenqisi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| wudu-xinfa (五毒心法) | 120 |
| dodge (轻功) | 110 |
| jinshe-youshenbu (金蛇游身步) | 110 |
| strike (掌法) | 110 |
| tianchan-zhang (天蝉掌) | 110 |
| claw (爪法) | 110 |
| wusheng-zhao (无生抓) | 110 |
| parry (招架) | 120 |
| whip (鞭法) | 120 |
| xiewei-bian (蝎尾鞭) | 120 |
| literate (读书写字) | 60 |
| poison (用毒) | 120 |
| wudu-qishu (五毒异术) | 120 |
| martial-cognize (武学修养) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.172 五毒教 (Wudu Sect) — 游方道人 (Youfang Daoren)

**师父**：游方道人
**位置**：五毒教/万毒窟（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/wudu/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "wudu_daoshi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudu/daoshi.c`

#### 加入条件 (`apprentice` 块)

- LPC `daoshi.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > 0 拒绝（说「我教弟子贵在随心所欲，不收伪君子。」），达标后 recruit，设 title「五毒教教众」。
  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`recruit_title = "五毒教教众"`，`reject_master_name = "何铁手"`。
  shen 门：shen > 0 拒。无 min_exp、无 min_skills 数值门控。
  门神：permit_recruit 先行，再 shen <= 0 → recruit，授 title「五毒教教众」。

> 游方道人为五毒教教众（gen ?, 男性，shen_type=-1 阴派，title「五毒教教众」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen <= 0 → recruit。无 `teach` 块，不授常规武功。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授常规武功（仅 via `inquiry` 绝招授予）。

#### 游方道人 (wudu_daoshi) 自身武功 (LPC `wudu/daoshi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 80 |
| wudu-xinfa (五毒心法) | 80 |
| dodge (轻功) | 80 |
| jinshe-youshenbu (金蛇游身步) | 80 |
| strike (掌法) | 80 |
| tianchan-zhang (天蝉掌) | 80 |
| claw (爪法) | 80 |
| wusheng-zhao (无生抓) | 80 |
| parry (招架) | 80 |
| literate (读书写字) | 50 |
| poison (用毒) | 80 |
| wudu-qishu (五毒异术) | 80 |
| martial-cognize (武学修养) | 60 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

  1. `五毒教` → 纯文本回答（UCL `inquiries` key "五毒教"，`kind = "me"`，指自身门派介绍）。
  2. `回去` → 纯文本回答（UCL `inquiries` key "回去"，`kind = "me"`）。
  3. `回教` → 纯文本回答（UCL `inquiries` key "回教"，`kind = "me"`）。
  4. `回五毒教` → 纯文本回答（UCL `inquiries` key "回五毒教"，`kind = "me"`）。

---

### 2.173 五毒教 (Wudu Sect) — 何铁手 (He Tieshou)

**师父**：何铁手
**位置**：五毒教/万毒窟（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/wudu/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "wudu_hetieshou")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudu/hetieshou.c`

#### 加入条件 (`apprentice` 块)

- LPC `hetieshou.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -1000 拒（说「我越看你越象六扇门派来的卧底。」），再按 shen > -50000 拒（说「像你这样心慈手软的人是干不成大事的！」），再按 exp < 350000 拒，再按 wudu-xinfa < 120 / wudu-qishu < 120 拒，达标后 recruit，设 title「五毒教长老」。
  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`min_exp = 350000`，`recruit_title = "五毒教长老"`，`reject_master_name = "何铁手"`，`min_skills = { wudu_xinfa: 120, wudu_qishu: 120 }`（AND 门）。
  shen 门：两级 ladder，shen > -1000 拒，shen > -50000 拒。exp 门：>= 350000。技能门：wudu_xinfa>=120 且 wudu_qishu>=120。
  门神：permit_recruit 先行，再 shen ladder（-1000，-50000），再 min_exp 350000，再 min_skills AND 门，达标后 recruit，授 title「五毒教长老」。

> 何铁手为五毒教教主（gen ?, 女性，shen_type=-1 阴派，title「五毒教教主」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen ladder(-1000/-50000) → exp>=350000 → wudu_xinfa>=120 && wudu_qishu>=120 → recruit。无 `teach` 块，不授常规武功；via `inquiry` 授予金蜈钩/软红蛛索/含沙射影/盘鹰诀/搏虎诀/锁龙诀/金钩夺魄/无影针/千蛛万毒手 等绝招，及 give_item 毒经下篇。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授常规武功（仅 via `inquiry` 绝招授予）。

#### 何铁手 (wudu_hetieshou) 自身武功 (LPC `wudu/hetieshou.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| wudu-xinfa (五毒心法) | 240 |
| xiuluo-yinshagong (修罗阴煞功) | 260 |
| dodge (轻功) | 240 |
| jinshe-youshenbu (金蛇游身步) | 240 |
| strike (掌法) | 240 |
| tianchan-zhang (天蝉掌) | 240 |
| claw (爪法) | 240 |
| wusheng-zhao (无生抓) | 240 |
| parry (招架) | 240 |
| sword (剑法) | 260 |
| jinwu-goufa (金吾钩法) | 260 |
| whip (鞭法) | 260 |
| ruanhong-zhusuo (软红蛛索) | 260 |
| xiewei-bian (蝎尾鞭) | 260 |
| throwing (暗器) | 240 |
| hansha-sheying (寒蛇射影) | 240 |
| literate (读书写字) | 220 |
| poison (用毒) | 300 |
| wudu-qishu (五毒异术) | 300 |
| martial-cognize (武学修养) | 240 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

  1. `金蜈钩` → UCL `inquiries` 绝招授予路径（JSON inquiry_topics `gou`），LPC `ask_gou`：武器授予，持有者状态机/score 读档属 §5 GAP。
  2. `软红蛛索` → UCL `inquiries` 绝招授予路径（JSON inquiry_topics `suo`），LPC `ask_suo`：武器授予，持有者状态机/score 读档属 §5 GAP。
  3. `含沙射影` → UCL `inquiries` 绝招授予路径（JSON inquiry_topics `she`），LPC `ask_she`：绝招授予。
  4. `下篇` → UCL `inquiries` `give_item` 授予 `wudu:dujing3`（毒经下篇），`family = "五毒教"`，`max_shen = -30000`，`min_combat_exp = 150000`，`max_skill_levels = { wudu_qishu = 149 }`，`unique = true`，`owner_check = true`。
  5. `盘鹰诀` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill1`），LPC `ask_skill1`：绝招授予。
  6. `搏虎诀` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill2`），LPC `ask_skill2`：绝招授予。
  7. `锁龙诀` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill3`），LPC `ask_skill3`：绝招授予。
  8. `金钩夺魄` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill4`），LPC `ask_skill4`：绝招授予。
  9. `无影针` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill5`），LPC `ask_skill5`：绝招授予。
  10. `千蛛万毒手` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill6`），LPC `ask_skill6`：绝招授予。

---

### 2.174 五毒教 (Wudu Sect) — 沙千里 (Sha Qianli)

**师父**：沙千里
**位置**：五毒教/万毒窟（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/wudu/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "wudu_jiaotou")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudu/jiaotou.c`

#### 加入条件 (`apprentice` 块)

- LPC `jiaotou.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -1000 拒绝（说「我教弟子贵在随心所欲，不收伪君子」），达标后 recruit，设 title「五毒教护法弟子」。
  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`recruit_title = "五毒教护法弟子"`，`reject_master_name = "何铁手"`。
  shen 门：shen > -1000 拒。无 min_exp、无 min_skills 数值门控。
  门神：permit_recruit 先行，再 shen <= -1000 → recruit，授 title「五毒教护法弟子」。

> 沙千里为五毒教护法弟子（gen ?, 男性，shen_type=-1 阴派，title「五毒教护法弟子」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen <= -1000 → recruit。无 `teach` 块，不授常规武功。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授常规武功（仅 via `inquiry` 绝招授予）。

#### 沙千里 (wudu_jiaotou) 自身武功 (LPC `wudu/jiaotou.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 80 |
| wudu-xinfa (五毒心法) | 80 |
| dodge (轻功) | 80 |
| jinshe-youshenbu (金蛇游身步) | 80 |
| strike (掌法) | 80 |
| tianchan-zhang (天蝉掌) | 80 |
| claw (爪法) | 80 |
| wusheng-zhao (无生抓) | 80 |
| parry (招架) | 80 |
| literate (读书写字) | 50 |
| poison (用毒) | 80 |
| wudu-qishu (五毒异术) | 80 |
| martial-cognize (武学修养) | 60 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.175 五毒教 (Wudu Sect) — 潘秀达 (Pan Xiuda)

**师父**：潘秀达
**位置**：五毒教/万毒窟（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/wudu/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "wudu_panxiuda")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudu/panxiuda.c`

#### 加入条件 (`apprentice` 块)

- LPC `panxiuda.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -5000 拒绝（说「做我五毒教弟子必须心狠手辣。」），再按 wudu-xinfa < 40 / wudu-qishu < 30 拒绝，达标后 smile/说不错/recruit。
  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`reject_master_name = "何铁手"`，`min_skills = { wudu_xinfa: 40, wudu_qishu: 30 }`（AND 门）。
  shen 门：shen > -5000 拒。技能门：wudu_xinfa >= 40 且 wudu_qishu >= 30（AND 门）。
  门神：permit_recruit 先行，再 shen > -5000 拒，再 wudu_xinfa/wudu_qishu AND 门，达标后 recruit。

> 潘秀达为五毒教护法（gen ?, 男性，shen_type=-1 阴派，title「五毒教护法」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen <= -5000 → wudu_xinfa>=40 && wudu_qishu>=30 → recruit。无 `teach` 块，不授常规武功。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授常规武功（仅 via `inquiry` 绝招授予）。

#### 潘秀达 (wudu_panxiuda) 自身武功 (LPC `wudu/panxiuda.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| wudu-xinfa (五毒心法) | 120 |
| dodge (轻功) | 110 |
| jinshe-youshenbu (金蛇游身步) | 110 |
| strike (掌法) | 110 |
| tianchan-zhang (天蝉掌) | 110 |
| claw (爪法) | 110 |
| wusheng-zhao (无生抓) | 110 |
| parry (招架) | 120 |
| sword (剑法) | 120 |
| jinwu-goufa (金吾钩法) | 120 |
| literate (读书写字) | 60 |
| poison (用毒) | 120 |
| wudu-qishu (五毒异术) | 120 |
| martial-cognize (武学修养) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.176 五毒教 (Wudu Sect) — 齐云敖 (Qi Yun'ao)

**师父**：齐云敖
**位置**：五毒教/万毒窟（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/wudu/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "wudu_qiyunao")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudu/qiyunao.c`

#### 加入条件 (`apprentice` 块)

- LPC `qiyunao.c` `attempt_apprentice`：先 `if (! permit_recruit(ob)) return;`，再按 shen > -1000 拒（说「我越看你越象六扇门派来的卧底。」），再按 shen > -15000 拒（说「你心慈手软，我是不会收你的！」），再按 exp < 150000 拒，再按 wudu-xinfa < 80 / wudu-qishu < 80 拒，达标后 nod/说不错/recruit，设 title「五毒教护法」。
  UCL `apprentice` 块：`family = "五毒教"`，`gate_order = "lpc_wudu"`，`permit_recruit = true`，`min_exp = 150000`，`recruit_title = "五毒教护法"`，`reject_master_name = "何铁手"`，`min_skills = { wudu_xinfa: 80, wudu_qishu: 80 }`（AND 门）。
  shen 门：两级 ladder，shen > -1000 拒，shen > -15000 拒。exp 门：>= 150000。技能门：wudu_xinfa>=80 且 wudu_qishu>=80。
  门神：permit_recruit 先行，再 shen ladder（-1000/-15000），再 min_exp 150000，再 min_skills AND 门，达标后 recruit，授 title「五毒教护法」。

> 齐云敖为五毒教长老（gen ?, 男性，shen_type=-1 阴派，title「五毒教长老」，`create_family("五毒教")`，LPC/UCL 均位于 `kungfu/class/wudu/`）。门控：permit_recruit → shen ladder(-1000/-15000) → exp>=150000 → wudu_xinfa>=80 && wudu_qishu>=80 → recruit。无 `teach` 块，不授常规武功；via `inquiry` 授予腾蛇诀/毒蟾掌/夺命连环 等绝招。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授常规武功（仅 via `inquiry` 绝招授予）。

#### 齐云敖 (wudu_qiyunao) 自身武功 (LPC `wudu/qiyunao.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| wudu-xinfa (五毒心法) | 220 |
| xiuluo-yinshagong (修罗阴煞功) | 180 |
| dodge (轻功) | 180 |
| jinshe-youshenbu (金蛇游身步) | 180 |
| strike (掌法) | 200 |
| tianchan-zhang (天蝉掌) | 200 |
| claw (爪法) | 200 |
| wusheng-zhao (无生抓) | 200 |
| parry (招架) | 200 |
| sword (剑法) | 200 |
| jinwu-goufa (金吾钩法) | 180 |
| whip (鞭法) | 180 |
| xiewei-bian (蝎尾鞭) | 180 |
| ruanhong-zhusuo (软红蛛索) | 180 |
| throwing (暗器) | 180 |
| literate (读书写字) | 100 |
| poison (用毒) | 250 |
| wudu-qishu (五毒异术) | 250 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- `xiuluo_yinshagong (修罗阴煞功)` — UCL `no_teach`：修罗阴煞功乃本门镇派神功，齐云敖不轻易传授。
- `ruanhong_zhusuo (软红蛛索)` — UCL `no_teach`：软红蛛索乃何铁手亲传，齐云敖不传。
- `ruanhong-zhusuo (软红蛛索)` — JSON `no_teach` 数组项，逐字拒绝。
- `xiuluo-yinshagong (修罗阴煞功)` — JSON `no_teach` 数组项，逐字拒绝。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

  1. `中篇` → 纯文本回答（UCL `inquiries` key "中篇"，`kind = "me"`，unimplemented）。
  2. `毒经中篇` → 纯文本回答（UCL `inquiries` key "毒经中篇"，`kind = "me"`，unimplemented）。
  3. `腾蛇诀` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill1`），LPC `ask_skill1`：绝招授予。
  4. `毒蟾掌` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill2`），LPC `ask_skill2`：绝招授予。
  5. `夺命连环` → UCL `inquiries` `sect_master_grant` 授予（JSON inquiry_topics `skill3`），LPC `ask_skill3`：绝招授予。

---
