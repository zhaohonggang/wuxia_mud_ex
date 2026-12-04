### 2.137 玄冥谷 (Xuanming) — 鹤笔翁 (He Biweng)

**师父**：鹤笔翁
**位置**：玄冥谷（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xuanming_he")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xuanming/he.c`

#### 加入条件 (`apprentice` 块)

- LPC `he.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；（LPC 中对「师兄鹿杖客」的检查已被注释掉，不生效）；依次检查 shen > 0（拒，需足够邪恶），达标后 `nod`、`say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`no_min_shen=true`，`max_shen=0`（shen 必须 ≤ 0，中立或邪恶），无 min_exp、无 min_skills。
  门神：侠义值 shen ≤ 0。

> 鹤笔翁为玄冥谷二代弟子（gen 2，shen_type=-1 邪派，师弟）。**收徒**（`permit_recruit=true`，`shen<=0`，无经验/技能门槛）。UCL 有 `teach` 块（14 项武功，gongxian=0）+`no_teach`（xuanming_shengong/xuanming_zhang/dulong_shenzhua 均不授，需找百损道人或鹿杖客）；问询「掌打飞花/卷字决/残月刺/内点乾坤/如影相随」→ `sect_master_grant` 授予绝招，「鹤形笔」→ `give_item` 赠予鹤形笔，gate_order `lpc_masterd`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 260 | 0 |
| minggu_xinfa (冥谷心法) | 260 | 0 |
| dodge (轻功) | 240 | 0 |
| liuying_bu (流影步) | 240 | 0 |
| dagger (匕首) | 240 | 0 |
| jingyue_bifa (惊月笔法) | 260 | 0 |
| strike (掌法) | 260 | 0 |
| feihua_zhang (飞花掌) | 260 | 0 |
| cuff (拳法) | 260 | 0 |
| piaofeng_quan (飘风拳) | 260 | 0 |
| parry (招架) | 240 | 0 |
| claw (爪法) | 240 | 0 |
| literate (读书写字) | 220 | 0 |
| martial_cognize (武学修养) | 200 | 0 |

#### 鹤笔翁 (xuanming_he) 自身武功 (LPC `xuanming/he.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| xuanming-shengong (玄冥神功) | 260 |
| minggu-xinfa (冥谷心法) | 260 |
| dodge (轻功) | 240 |
| liuying-bu (流影步) | 240 |
| dagger (匕首) | 240 |
| jingyue-bifa (惊月笔法) | 260 |
| hexing-bifa (鹤形笔法) | 260 |
| strike (掌法) | 260 |
| feihua-zhang (飞花掌) | 260 |
| xuanming-zhang (玄冥神掌) | 260 |
| cuff (拳法) | 260 |
| piaofeng-quan (飘风拳) | 260 |
| parry (招架) | 240 |
| claw (爪法) | 240 |
| dulong-shenzhua (毒龙神爪) | 240 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- `xuanming_shengong (玄冥神功)` — LPC `set("no_teach/xuanming_shengong", "玄冥神功要我师父百损道人亲自传授。")` 确认。
- `xuanming_zhang (玄冥神掌)` — LPC `set("no_teach/xuanming_zhang", "玄冥神掌要我师父亲自传授，你还是去找他老人家吧！")` 确认。
- `dulong_shenzhua (毒龙神爪)` — LPC `set("no_teach/dulong_shenzhua", "这个你还是找我师兄鹿杖客吧，他比我厉害多了！")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `掌打飞花` → `sect_master_grant` 授予 `feihua-zhang/fei`（飞花掌绝招「掌打飞花」），gate_order `lpc_masterd`，min_gongxian=100，需 feihua_zhang≥40，max_shen≤-2000
  2. `卷字决` → `sect_master_grant` 授予 `piaofeng-quan/juan`（飘风拳绝招「卷字决」），gate_order `lpc_masterd`，min_gongxian=80，需 piaofeng_quan≥30，max_shen≤-500
  3. `残月刺` → `sect_master_grant` 授予 `jingyue-bifa/ci`（惊月笔绝招「残月刺」），gate_order `lpc_masterd`，min_gongxian=200，需 jingyue_bifa≥30，max_shen≤-2400
  4. `内点乾坤` → `sect_master_grant` 授予 `hexing-bifa/dian`（鹤形笔绝招「内点乾坤」），gate_order `lpc_masterd`，min_gongxian=320，需 hexing_bifa≥100，max_shen≤-8000
  5. `如影相随` → `sect_master_grant` 授予 `xuanming-zhang/ying`（玄冥神掌绝招「如影相随」），gate_order `lpc_masterd`，min_gongxian=380，需 xuanming_zhang≥100，dodge≥180，max_shen≤-32000
  6. `鹤形笔` → `give_item` 赠予鹤形笔（unique），min_skill_levels={hexing_bifa:100}，max_shen≤-10000，owner_check=true

---

### 2.138 玄冥谷 (Xuanming) — 鹿杖客 (Luzhang Ke)

**师父**：鹿杖客
**位置**：玄冥谷（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "xuanming_lu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/xuanming/lu.c`

#### 加入条件 (`apprentice` 块)

- LPC `lu.c` 自定义 `attempt_apprentice(object ob)`（非 null）：先 `permit_recruit(ob)`，失败直接 return；依次检查 shen > -20000（拒，需足够邪恶）、minggu-xinfa < 120（拒）、strike < 120（拒），全部达标后 `nod`、`say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_xuanming"`，`no_min_shen=true`，`max_shen=-20000`（shen 必须 ≤ -20000），`min_skills={minggu_xinfa:120, strike:120}`（AND 门，全部达标），无 min_exp。
  门神：侠义值 shen ≤ -20000（邪派，越低越好）；冥谷心法 minggu-xinfa ≥ 120；基本掌法 strike ≥ 120。

> 鹿杖客为玄冥谷二代弟子（gen 2，shen_type=-1 邪派，鹤笔翁师兄）。**收徒**（`permit_recruit=true`，`shen<=-20000`，`minggu-xinfa>=120`，`strike>=120`，AND 门）。UCL 有 `teach` 块（16 项武功，gongxian=0）+`no_teach`（xuanming_shengong/xuanming_zhang 均不授，需找百损道人或鹤笔翁）；问询「缤纷雪舞/通天彻地/只手遮天」→ `sect_master_grant` 授予绝招，「鹿头杖」→ `give_item` 赠予鹿头杖（unique，master_id），gate_order `lpc_masterd`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 280 | 0 |
| minggu_xinfa (冥谷心法) | 280 | 0 |
| dodge (轻功) | 260 | 0 |
| liuying_bu (流影步) | 260 | 0 |
| staff (杖法) | 280 | 0 |
| ningxue_zhang (凝雪杖法) | 280 | 0 |
| lutou_zhang (鹿头杖法) | 280 | 0 |
| strike (掌法) | 280 | 0 |
| feihua_zhang (飞花掌) | 280 | 0 |
| cuff (拳法) | 260 | 0 |
| piaofeng_quan (飘风拳) | 260 | 0 |
| parry (招架) | 260 | 0 |
| claw (爪法) | 260 | 0 |
| literate (读书写字) | 240 | 0 |
| martial_cognize (武学修养) | 220 | 0 |

#### 鹿杖客 (xuanming_lu) 自身武功 (LPC `xuanming/lu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 280 |
| xuanming-shengong (玄冥神功) | 280 |
| minggu-xinfa (冥谷心法) | 280 |
| dodge (轻功) | 260 |
| liuying-bu (流影步) | 260 |
| staff (杖法) | 280 |
| ningxue-zhang (凝雪杖法) | 280 |
| lutou-zhang (鹿头杖法) | 280 |
| strike (掌法) | 280 |
| feihua-zhang (飞花掌) | 280 |
| xuanming-zhang (玄冥神掌) | 280 |
| cuff (拳法) | 260 |
| piaofeng-quan (飘风拳) | 260 |
| parry (招架) | 260 |
| claw (爪法) | 260 |
| dulong-shenzhua (毒龙神爪) | 260 |
| literate (读书写字) | 240 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- `xuanming_shengong (玄冥神功)` — LPC `set("no_teach/xuanming_shengong", "玄冥神功要我师父百损道人亲自传授。")` 确认。
- `xuanming_zhang (玄冥神掌)` — LPC `set("no_teach/xuanming_zhang", "玄冥神掌要我师父亲自传授，你还是去找他老人家吧！")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `缤纷雪舞` → `sect_master_grant` 授予 `ningxue-zhang/xue`（凝雪杖绝招「缤纷雪舞」），gate_order `lpc_masterd`，min_gongxian=220，需 ningxue_zhang≥50，max_shen≤-20000
  2. `通天彻地` → `sect_master_grant` 授予 `lutou-zhang/tong`（鹿头杖绝招「通天彻地」），gate_order `lpc_masterd`，min_gongxian=380，需 lutou_zhang≥100，force≥140，max_shen≤-23000
  3. `只手遮天` → `sect_master_grant` 授予 `xuanming-zhang/zhe`（玄冥神掌绝招「只手遮天」），gate_order `lpc_masterd`，min_gongxian=880，需 xuanming_zhang≥150，xuanming_shengong≥150，min_max_neili=2000，max_shen≤-50000
  4. `鹿头杖` → `give_item` 赠予鹿头杖（unique，master_id），min_skill_levels={lutou_zhang:100}，max_shen≤-20000，master_deny: "只有我的弟子才配使用，你还是走吧。"

---
