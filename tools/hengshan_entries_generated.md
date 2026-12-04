### 2.131 衡山 (Hengshan) — 鲁连荣 (Lu Lianrong)

**师父**：鲁连荣
**位置**：衡山（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "henshan_lu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/henshan/lu.c`

#### 加入条件 (`apprentice` 块)

- LPC `lu.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；依次检查 shen≥5000、combat_exp≥50000、henshan-jian≥50、force≥100，全部达标后 `say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=5000`，`min_exp=50000`，`min_skills={henshan_jian:50, force:100}`（AND 门，全部达标），`recruit_skill_order=["henshan-jian","force"]`。
  门神：侠义值 shen ≥ 5000；江湖经验 ≥ 50,000；衡山剑法 henshan-jian ≥ 50；内功 force ≥ 100。

> 鲁连荣（金眼雕）为衡山派四弟子（gen 14）。**收徒**（`permit_recruit=true`，`shen>=5000`，`exp>=50000`，`henshan-jian>=50`，`force>=100`，AND 门）。UCL 有 `teach` 块（15 项武功，gongxian=0）+`no_teach`（zhenyue-jue 镇岳诀不授）；问询「幻剑式」→ `henshan-jian/huan` 绝招，「烟云锁身」→ `tianzhu-jian/suo` 绝招，gate_order `lpc_masterd`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 140 | 0 |
| henshan_xinfa (衡山心法) | 140 | 0 |
| dodge (轻功) | 140 | 0 |
| henshan_shenfa (衡山身法) | 140 | 0 |
| cuff (拳法) | 140 | 0 |
| henshan_quan (衡山拳) | 140 | 0 |
| sword (剑法) | 160 | 0 |
| henshan_jian (衡山剑) | 160 | 0 |
| tianzhu_jian (天柱剑) | 160 | 0 |
| zigai_jian (紫盖剑) | 140 | 0 |
| strike (掌法) | 140 | 0 |
| biluo_zhang (碧落掌) | 140 | 0 |
| parry (招架) | 140 | 0 |
| literate (读书写字) | 140 | 0 |
| martial_cognize (武学修养) | 120 | 0 |

#### 鲁连荣 (henshan_lu) 自身武功 (LPC `henshan/lu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| henshan-xinfa (衡山心法) | 140 |
| zhenyue-jue (镇岳诀) | 100 |
| dodge (轻功) | 140 |
| henshan-shenfa (衡山身法) | 140 |
| cuff (拳法) | 140 |
| henshan-quan (衡山拳) | 140 |
| sword (剑法) | 160 |
| henshan-jian (衡山剑) | 160 |
| tianzhu-jian (天柱剑) | 160 |
| zigai-jian (紫盖剑) | 140 |
| strike (掌法) | 140 |
| biluo-zhang (碧落掌) | 140 |
| parry (招架) | 140 |
| literate (读书写字) | 140 |
| martial-cognize (武学修养) | 120 |

#### 不可学习 (no_teach)

- `zhenyue_jue (镇岳诀)` — LPC `set("no_teach/zhenyue_jue", "这门内功我也是刚练不久，生疏得紧。")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `幻剑式` → `sect_master_grant` 授予 `henshan-jian/huan`（衡山剑法绝招「幻剑式」），gate_order `lpc_masterd`，min_gongxian=50，需 henshan-jian≥60，force≥80
  2. `烟云锁身` → `sect_master_grant` 授予 `tianzhu-jian/suo`（天柱剑法绝招「烟云锁身」），gate_order `lpc_masterd`，min_gongxian=300，需 tianzhu-jian≥120，force≥150，dodge≥150

---

### 2.132 衡山 (Hengshan) — 米为义 (Mi Weiyi)

**师父**：米为义
**位置**：衡山（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "henshan_mi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/henshan/mi.c`

#### 加入条件 (`apprentice` 块)

- LPC `mi.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`；若玩家 `family/master_id == "xiang danian"`（已拜向大年为师）则拒绝；若 shen<0 拒绝；否则 `say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=0`（shen<0 按 `min_shen_deny` 拒绝），`reject_master_name="xiang danian"`，无 min_exp、无 min_skills。
  门神：侠义值 shen ≥ 0；未拜向大年（xiang danian）为师。

> 米为义为衡山派弟子（gen 15）。**收徒**（`permit_recruit=true`，`shen>=0`，未拜向大年为师）。UCL 有 `teach` 块（13 项武功，gongxian=0）；问询「青天揽日月」→ `henshan-quan/lan` 绝招，gate_order `lpc_masterd`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| henshan_xinfa (衡山心法) | 100 | 0 |
| dodge (轻功) | 80 | 0 |
| henshan_shenfa (衡山身法) | 80 | 0 |
| cuff (拳法) | 80 | 0 |
| henshan_quan (衡山拳) | 80 | 0 |
| strike (掌法) | 80 | 0 |
| biluo_zhang (碧落掌) | 80 | 0 |
| sword (剑法) | 100 | 0 |
| henshan_jian (衡山剑) | 100 | 0 |
| parry (招架) | 80 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |

#### 米为义 (henshan_mi) 自身武功 (LPC `henshan/mi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| henshan-xinfa (衡山心法) | 100 |
| dodge (轻功) | 80 |
| henshan-shenfa (衡山身法) | 80 |
| cuff (拳法) | 80 |
| henshan-quan (衡山拳) | 80 |
| strike (掌法) | 80 |
| biluo-zhang (碧落掌) | 80 |
| sword (剑法) | 100 |
| henshan-jian (衡山剑) | 100 |
| parry (招架) | 80 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `青天揽日月` → `sect_master_grant` 授予 `henshan-quan/lan`（衡山拳法绝招「青天揽日月」），gate_order `lpc_masterd`，min_gongxian=50，需 henshan-quan≥60，force≥80

---

### 2.133 衡山 (Hengshan) — 莫大 (Mo Da)

**师父**：莫大
**位置**：衡山（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "henshan_mo")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/henshan/mo.c`

#### 加入条件 (`apprentice` 块)

- LPC `mo.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；依次检查 shen≥40000、combat_exp≥300000、henshan-jian≥120、force≥180，全部达标后 `nod`、`say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=40000`，`min_exp=300000`，`min_skills={henshan_jian:120, force:180}`（AND 门，全部达标），`recruit_skill_order=["henshan-jian","force"]`。
  门神：侠义值 shen ≥ 40000；江湖经验 ≥ 300,000；衡山剑法 henshan-jian ≥ 120；内功 force ≥ 180。

> 莫大（潇湘夜雨）为衡山派掌门（gen 13）。**收徒**（`permit_recruit=true`，`shen>=40000`，`exp>=300000`，`henshan-jian>=120`，`force>=180`，AND 门）。UCL 有 `teach` 块（20 项武功，gongxian=0）；问询「紫盖回翔/落英纷飞/流云叠影/排山倒海」→ `sect_master_grant` 授予绝招；「历练/历炼/锻炼」→ `quest_lilian` 师傅历练任务；「镇岳尚方」→ `give_item` 赠予镇岳尚方宝剑，gate_order `lpc_masterd`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 240 | 0 |
| henshan_xinfa (衡山心法) | 240 | 0 |
| zhenyue_jue (镇岳诀) | 240 | 0 |
| dodge (轻功) | 240 | 0 |
| henshan_shenfa (衡山身法) | 240 | 0 |
| cuff (拳法) | 240 | 0 |
| henshan_quan (衡山拳) | 240 | 0 |
| sword (剑法) | 260 | 0 |
| henshan_jian (衡山剑) | 260 | 0 |
| tianzhu_jian (天柱剑) | 260 | 0 |
| zigai_jian (紫盖剑) | 260 | 0 |
| furong_jian (芙蓉剑) | 260 | 0 |
| shilin_jian (石廪剑法) | 260 | 0 |
| strike (掌法) | 240 | 0 |
| biluo_zhang (碧落掌) | 240 | 0 |
| liuyun_zhang (流云掌) | 240 | 0 |
| parry (招架) | 240 | 0 |
| literate (读书写字) | 240 | 0 |
| tanqin_jifa (弹琴剑法) | 300 | 0 |
| xiaoxiang_yeyu (潇湘夜雨) | 300 | 0 |
| martial_cognize (武学修养) | 220 | 0 |

#### 莫大 (henshan_mo) 自身武功 (LPC `henshan/mo.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| henshan-xinfa (衡山心法) | 240 |
| zhenyue-jue (镇岳诀) | 240 |
| dodge (轻功) | 240 |
| henshan-shenfa (衡山身法) | 240 |
| cuff (拳法) | 240 |
| henshan-quan (衡山拳) | 240 |
| sword (剑法) | 260 |
| henshan-jian (衡山剑) | 260 |
| tianzhu-jian (天柱剑) | 260 |
| zigai-jian (紫盖剑) | 260 |
| furong-jian (芙蓉剑) | 260 |
| shilin-jian (石廪剑法) | 260 |
| strike (掌法) | 240 |
| biluo-zhang (碧落掌) | 240 |
| liuyun-zhang (流云掌) | 240 |
| parry (招架) | 240 |
| literate (读书写字) | 240 |
| tanqin-jifa (弹琴剑法) | 300 |
| xiaoxiang-yeyu (潇湘夜雨) | 300 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `紫盖回翔` → `sect_master_grant` 授予 `zigai-jian/hui`（紫盖剑法绝招「紫盖回翔」），gate_order `lpc_masterd`，min_gongxian=200，需 zigai-jian≥120，force≥150，dodge≥120
  2. `落英纷飞` → `sect_master_grant` 授予 `shilin-jian/luo`（石廪剑法绝招「落英纷飞」），gate_order `lpc_masterd`，min_gongxian=500，需 shilin-jian≥120，force≥180
  3. `流云叠影` → `sect_master_grant` 授予 `liuyun-zhang/die`（流云掌绝招「流云叠影」），gate_order `lpc_masterd`，min_gongxian=300，需 liuyun-zhang≥100，dodge≥150
  4. `排山倒海` → `sect_master_grant` 授予 `liuyun-zhang/pai`（流云掌绝招「排山倒海」），gate_order `lpc_masterd`，min_gongxian=600，需 liuyun-zhang≥140，force≥180
  5. `历练 / 历炼 / 锻炼` → `quest_lilian` 师傅历练任务（min_combat_exp=50000，min_score=100，完成后赠地图册）
  6. `镇岳尚方` → `give_item` 赠予镇岳尚方宝剑（unique，master_id），min_shen=50000，需 henshan_jian≥120，master_deny: "这柄镇岳尚方乃我衡山镇派之宝，仅传直传弟子，你非我门下，休要妄求。"

---

### 2.134 衡山 (Hengshan) — 向大年 (Xiang Danian)

**师父**：向大年
**位置**：衡山（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "henshan_xiang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/henshan/xiang.c`

#### 加入条件 (`apprentice` 块)

- LPC `xiang.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；依次检查 shen≥2000、combat_exp≥20000、henshan-jian≥30、force≥80，全部达标后 `nod`、`say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`min_shen=2000`，`min_exp=20000`，`min_skills={henshan_jian:30, force:80}`（AND 门，全部达标），`recruit_skill_order=["henshan-jian","force"]`。
  门神：侠义值 shen ≥ 2000；江湖经验 ≥ 20,000；衡山剑法 henshan-jian ≥ 30；内功 force ≥ 80。

> 向大年为衡山派弟子（gen 15，向师兄）。**收徒**（`permit_recruit=true`，`shen>=2000`，`exp>=20000`，`henshan-jian>=30`，`force>=80`，AND 门）。UCL 有 `teach` 块（14 项武功，gongxian=0）；问询「峰连碧罗」→ `biluo-zhang/lian` 绝招，gate_order `lpc_masterd`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| henshan_xinfa (衡山心法) | 100 | 0 |
| dodge (轻功) | 100 | 0 |
| henshan_shenfa (衡山身法) | 100 | 0 |
| cuff (拳法) | 120 | 0 |
| henshan_quan (衡山拳) | 120 | 0 |
| sword (剑法) | 120 | 0 |
| henshan_jian (衡山剑) | 120 | 0 |
| zigai_jian (紫盖剑) | 120 | 0 |
| strike (掌法) | 100 | 0 |
| biluo_zhang (碧落掌) | 100 | 0 |
| parry (招架) | 100 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |

#### 向大年 (henshan_xiang) 自身武功 (LPC `henshan/xiang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| henshan-xinfa (衡山心法) | 100 |
| dodge (轻功) | 100 |
| henshan-shenfa (衡山身法) | 100 |
| cuff (拳法) | 120 |
| henshan-quan (衡山拳) | 120 |
| sword (剑法) | 120 |
| henshan-jian (衡山剑) | 120 |
| zigai-jian (紫盖剑) | 120 |
| strike (掌法) | 100 |
| biluo-zhang (碧落掌) | 100 |
| parry (招架) | 100 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `峰连碧罗` → `sect_master_grant` 授予 `biluo-zhang/lian`（碧罗掌绝招「峰连碧罗」），gate_order `lpc_masterd`，min_gongxian=200，需 biluo_zhang≥100，force≥120

---
