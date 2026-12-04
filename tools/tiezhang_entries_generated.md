### 2.135 铁掌帮 (Tiezhang) — 裘千仞 (Qiu Qianren)

**师父**：裘千仞
**位置**：铁掌帮（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "tiezhang_qiuqianren")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/tiezhang/qiuqianren.c`

#### 加入条件 (`apprentice` 块)

- LPC `qiuqianren.c` 自定义 `attempt_apprentice(object me)`（非 null）：先 `permit_recruit(me)`，失败直接 return；若玩家为 绝情谷 且师父为裘千尺，则 `nod`、`say` 同意并设 `move_party/绝情谷--铁掌帮` 标记（defer 由裘千尺考察）；依次检查 shen > -60000（拒，需足够邪恶）、combat_exp < 500000（拒）、force < 220（拒）、strike < 160（拒），全部达标后 `say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`no_min_shen=true`，`max_shen=-60000`（shen 必须 ≤ -60000），`min_exp=500000`，`min_skills={force:220, strike:160}`（AND 门，全部达标），`recruit_skill_order=["force","strike"]`，`allow_families=["绝情谷"]`，`allow_master_name="裘千尺"`，`defer_family="绝情谷"`，`defer_master_name="裘千尺"`，`defer_continue=true`，`delete_mark_on_accept=true`。
  门神：侠义值 shen ≤ -60000（邪派，越低越好）；江湖经验 ≥ 500,000；内功 force ≥ 220；掌法 strike ≥ 160。绝情谷裘千尺门下先 defer，转由裘千仞考察。

> 裘千仞（铁掌水上漂）为铁掌帮帮主（gen 14，shen_type=-1 邪派）。**收徒**（`permit_recruit=true`，`shen<=-60000`，`exp>=500000`，`force>=220`，`strike>=160`，AND 门；绝情谷裘千尺门下 defer 并设移门标记）。UCL 有 `teach` 块（18 项武功，gongxian=0）；问询「掌心雷/九穹绝刹掌/龙影掌/五指刀/阴阳磨/春雷炸空/五雷连闪」→ `sect_master_grant` 授予绝招；「历练/历炼/锻炼」→ `quest_lilian` 师傅历练任务，gate_order `lpc_masterd`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 280 | 0 |
| tiezhang_xinfa (铁掌心法) | 280 | 0 |
| tianlei_shengong (天雷神功) | 280 | 0 |
| dodge (轻功) | 320 | 0 |
| dengping_dushui (登渡渡水) | 320 | 0 |
| strike (掌法) | 320 | 0 |
| parry (招架) | 280 | 0 |
| tie_zhang (铁掌掌法) | 320 | 0 |
| chuanxin_zhang (穿心掌) | 280 | 0 |
| cuff (拳法) | 280 | 0 |
| tiexian_quan (铁线拳) | 280 | 0 |
| unarmed (拳脚) | 280 | 0 |
| feilong_zhang (飞龙杖法) | 260 | 0 |
| staff (杖法) | 260 | 0 |
| blade (刀法) | 260 | 0 |
| tianlei_dao (天雷刀法) | 260 | 0 |
| literate (读书写字) | 200 | 0 |
| martial_cognize (武学修养) | 200 | 0 |

#### 裘千仞 (tiezhang_qiuqianren) 自身武功 (LPC `tiezhang/qiuqianren.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 280 |
| tiezhang-xinfa (铁掌心法) | 280 |
| tianlei-shengong (天雷神功) | 280 |
| dodge (轻功) | 320 |
| dengping-dushui (登渡渡水) | 320 |
| strike (掌法) | 320 |
| parry (招架) | 280 |
| tie-zhang (铁掌掌法) | 320 |
| chuanxin-zhang (穿心掌) | 280 |
| cuff (拳法) | 280 |
| tiexian-quan (铁线拳) | 280 |
| unarmed (拳脚) | 280 |
| feilong-zhang (飞龙杖法) | 260 |
| staff (杖法) | 260 |
| blade (刀法) | 260 |
| tianlei-dao (天雷刀法) | 260 |
| literate (读书写字) | 200 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `掌心雷` → `sect_master_grant` 授予 `tie-zhang/lei`（铁掌绝招「掌心雷」），gate_order `lpc_masterd`，min_gongxian=600，需 tie_zhang≥160，force≥220，max_neili≥2200，max_shen≤-65000
  2. `九穹绝刹掌` → `sect_master_grant` 授予 `tie-zhang/juesha`（铁掌绝招「九穹绝刹掌」），gate_order `lpc_masterd`，min_gongxian=800，需 tie_zhang≥200，force≥300，max_neili≥2200，max_shen≤-85000
  3. `龙影掌` → `sect_master_grant` 授予 `tie-zhang/long`（铁掌绝招「龙影掌」），gate_order `lpc_masterd`，min_gongxian=300，需 tie_zhang≥100，force≥80，max_neili≥1300，max_shen≤-60000
  4. `五指刀` → `sect_master_grant` 授予 `tie-zhang/dao`（铁掌绝招「五指刀」），gate_order `lpc_masterd`，min_gongxian=700，需 tie_zhang≥180，force≥260，max_neili≥2500，max_shen≤-90000
  5. `阴阳磨` → `sect_master_grant` 授予 `tie-zhang/yin`（铁掌绝招「阴阳磨」），gate_order `lpc_masterd`，min_gongxian=900，需 tie_zhang≥220，force≥300，max_neili≥3500，max_shen≤-95000
  6. `春雷炸空` → `sect_master_grant` 授予 `tianlei-dao/zha`（天雷绝刀绝招「春雷炸空」），gate_order `lpc_masterd`，min_gongxian=600，需 tianlei_dao≥150，force≥140，max_neili≥1500，max_shen≤-75000
  7. `五雷连闪` → `sect_master_grant` 授予 `tianlei-dao/shan`（天雷绝刀绝招「五雷连闪」），gate_order `lpc_masterd`，min_gongxian=600，需 tianlei_dao≥150，force≥150，max_neili≥1500，max_shen≤-75000
  8. `历练 / 历炼 / 锻炼` → `quest_lilian` 师傅历练任务（min_combat_exp=50000，min_score=100，完成后赠地图册）

---

### 2.136 铁掌帮 (Tiezhang) — 裘千丈 (Qiu Qianzhang)

**师父**：裘千丈
**位置**：铁掌帮（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "tiezhang_qiuqianzhang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/tiezhang/qiuqianzhang.c`

#### 加入条件 (`apprentice` 块)

- LPC `qiuqianzhang.c` 自定义 `attempt_apprentice(object me)`（非 null）：先 `permit_recruit(me)`，失败直接 return；若玩家为 绝情谷 且师父为裘千尺，则 `yi`、`say` 表示无法做主并建议去找二弟（defer/return）；依次检查 shen > 0（拒，需 shen ≤ 0，中立或邪恶），达标后 `say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`no_min_shen=true`，`max_shen=0`（shen 必须 ≤ 0），无 min_exp、无 min_skills，`allow_families=["绝情谷"]`，`allow_master_name="裘千尺"`，`defer_family="绝情谷"`，`defer_master_name="裘千尺"`，`defer_continue=true`。
  门神：侠义值 shen ≤ 0（中立或邪恶）。绝情谷裘千尺门下先 defer，建议去找二弟裘千仞。

> 裘千丈为铁掌帮弟子（gen 15，shen_type=-1 邪派，裘千仞二弟）。**收徒**（`permit_recruit=true`，`shen<=0`，无经验/技能门槛；绝情谷裘千尺门下 defer 并建议找二弟）。UCL 有 `teach` 块（13 项武功，gongxian=0）+`no_teach`（tie-zhang 铁掌不授，推荐通臂六合掌）；问询「孤雁出群/皓月惊空/龙飞势」→ `sect_master_grant` 授予绝招，gate_order `lpc_masterd`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| tiezhang_xinfa (铁掌心法) | 100 | 0 |
| dodge (轻功) | 120 | 0 |
| lingxu_bu (灵虚步) | 120 | 0 |
| strike (掌法) | 120 | 0 |
| parry (招架) | 120 | 0 |
| tongbi_zhang (通臂掌) | 120 | 0 |
| tie_zhang (铁掌掌法) | 120 | 0 |
| chuanxin_zhang (穿心掌) | 120 | 0 |
| feilong_zhang (飞龙杖法) | 120 | 0 |
| guyue_chan (孤月铲法) | 120 | 0 |
| staff (杖法) | 100 | 0 |
| literate (读书写字) | 80 | 0 |
| martial_cognize (武学修养) | 80 | 0 |

#### 裘千丈 (tiezhang_qiuqianzhang) 自身武功 (LPC `tiezhang/qiuqianzhang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| tiezhang-xinfa (铁掌心法) | 100 |
| dodge (轻功) | 120 |
| lingxu-bu (灵虚步) | 120 |
| strike (掌法) | 120 |
| parry (招架) | 120 |
| tongbi-zhang (通臂掌) | 120 |
| tie-zhang (铁掌掌法) | 120 |
| chuanxin-zhang (穿心掌) | 120 |
| feilong-zhang (飞龙杖法) | 120 |
| guyue-chan (孤月铲法) | 120 |
| staff (杖法) | 100 |
| literate (读书写字) | 80 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- `tie_zhang (铁掌掌法)` — LPC `set("no_teach/tie_zhang", "嘿嘿嘿，这玩意不厉害，我的通臂六合掌才是武林绝学，你还是用心练这个吧。")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `孤雁出群` → `sect_master_grant` 授予 `tongbi-zhang/chu`（通臂六合掌绝招「孤雁出群」），gate_order `lpc_masterd`，min_gongxian=60，需 tongbi_zhang≥80，force≥40，max_shen≤-5000
  2. `皓月惊空` → `sect_master_grant` 授予 `guyue-chan/jing`（孤月铲法绝招「皓月惊空」），gate_order `lpc_masterd`，min_gongxian=80，需 guyue_chan≥80，force≥40，max_shen≤-8000
  3. `龙飞势` → `sect_master_grant` 授予 `feilong-zhang/fei`（飞龙掌绝招「龙飞势」），gate_order `lpc_masterd`，min_gongxian=400，需 feilong_zhang≥160，force≥240，max_neili≥2500，max_shen≤-20000

---
