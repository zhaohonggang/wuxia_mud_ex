### 2.127 梅庄 (Meizhuang) — 丁坚 (Ding Jian)

**师父**：丁坚
**位置**：梅庄（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "meizhuang_ding")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/meizhuang/ding.c`

#### 加入条件 (`apprentice` 块)

- LPC `ding.c` 无自定义 `attempt_apprentice(object ob)`（JSON "attempt_apprentice": null），招收完全由 UCL `apprentice` 块 + `gate_order="lpc_meizhuang"` 门控：
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_meizhuang"`，`min_shen=-1000`，`max_shen=1000`，`allow_families=["日月神教"]`，`defer_family="日月神教"`，`defer_master_name="东方不败"`。
  门神：侠义值 shen 必须在 [-1000, 1000] 区间内（超出按 `min_shen_deny`/`max_shen_deny` 拒绝）；日月神教弟子（东方不败门下）先 defer，转由东方不败考察（`defer_continue`）。

> 丁坚为梅庄仆从（一字电剑，梅庄四友排行第四）。**收徒**（`permit_recruit=true`，`shen∈[-1000,1000]`，日月神教徒弟 defer 东方不败）。UCL 有 `teach` 块（11 项武功，gongxian=0）；问询「电光四射」→ `sect_master_grant` 授予 `jidian-jian/dian`（疾电剑法绝招）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 120 | 0 |
| wuzheng_xinfa (五正心法) | 120 | 0 |
| sword (剑法) | 140 | 0 |
| jidian_jian (疾电剑法) | 140 | 0 |
| dodge (轻功) | 140 | 0 |
| feiyan_zoubi (飞燕走壁) | 140 | 0 |
| parry (招架) | 120 | 0 |
| strike (掌法) | 120 | 0 |
| qingmang_zhang (青芒掌) | 120 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 120 | 0 |

#### 丁坚 (meizhuang_ding) 自身武功 (LPC `meizhuang/ding.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| wuzheng-xinfa (五正心法) | 120 |
| sword (剑法) | 140 |
| jidian-jian (疾电剑法) | 140 |
| dodge (轻功) | 140 |
| feiyan-zoubi (飞燕走壁) | 140 |
| parry (招架) | 120 |
| strike (掌法) | 120 |
| qingmang-zhang (青芒掌) | 120 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 120 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `电光四射` → `sect_master_grant` 授予 `jidian-jian/dian`（疾电剑法绝招「电光四射」），gate_order `lpc_meizhuang`，min_gongxian=50，需 jidian-jian≥100，force≥150

---

### 2.128 梅庄 (Meizhuang) — 黑白子 (Hei Baizi)

**师父**：黑白子
**位置**：梅庄（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "meizhuang_heibai")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/meizhuang/heibai.c`

#### 加入条件 (`apprentice` 块)

- LPC `heibai.c` 无自定义 `attempt_apprentice(object ob)`（JSON "attempt_apprentice": null），招收完全由 UCL `apprentice` 块 + `gate_order="lpc_meizhuang"` 门控：
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_meizhuang"`，`no_min_shen=true`，`min_exp=200000`，`min_skills={force:120}`。
  门神：不限制 shen；需江湖经验 ≥ 200,000；内功 force ≥ 120（`min_skills` 为 AND 门，全部达标）。

> 黑白子为梅庄二庄主（梅庄四友排行第二）。**收徒**（`permit_recruit=true`，`exp>=200000`，`force>=120`，不限 shen）。UCL 有 `teach` 块（16 项武功，gongxian=0）；问询「冰坚地狱」、「射日诀」、「风雷四击」→ `sect_master_grant` 授予绝招；「日月神教」→ `meizhuang_riyue` 授予风雷盘法入门；「玄铁棋盘」→ `give_item` 赠予玄铁棋盘。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 220 | 0 |
| wuzheng_xinfa (五正心法) | 200 | 0 |
| xuantian_wujigong (玄天无极功) | 220 | 0 |
| dodge (轻功) | 220 | 0 |
| meihua_zhuang (天罡梅花桩) | 220 | 0 |
| parry (招架) | 220 | 0 |
| hammer (锤法) | 240 | 0 |
| finger (指法) | 240 | 0 |
| xuantian_zhi (玄天指) | 240 | 0 |
| fenglei_panfa (风雷盘法) | 240 | 0 |
| strike (掌法) | 200 | 0 |
| qingmang_zhang (青芒掌) | 200 | 0 |
| literate (读书写字) | 200 | 0 |
| fenglei_zifa (风雷子法) | 240 | 0 |
| throwing (暗器) | 240 | 0 |
| chess (棋艺) | 280 | 0 |
| martial_cognize (武学修养) | 220 | 0 |

#### 黑白子 (meizhuang_heibai) 自身武功 (LPC `meizhuang/heibai.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| wuzheng-xinfa (五正心法) | 200 |
| xuantian-wujigong (玄天无极功) | 220 |
| dodge (轻功) | 220 |
| meihua-zhuang (天罡梅花桩) | 220 |
| parry (招架) | 220 |
| hammer (锤法) | 240 |
| finger (指法) | 240 |
| xuantian-zhi (玄天指) | 240 |
| fenglei-panfa (风雷盘法) | 240 |
| strike (掌法) | 200 |
| qingmang-zhang (青芒掌) | 200 |
| literate (读书写字) | 200 |
| fenglei-zifa (风雷子法) | 240 |
| throwing (暗器) | 240 |
| chess (棋艺) | 280 |
| martial-cognize (武学修养) | 220 |
| fenglei-panfa (风雷盘法) | 10 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `日月神教` → `meizhuang_riyue`，授予风雷盘法入门（granted_level=10，unlock `fenglei-panfa/fenglei`），min_gongxian=10000，min_bank_coins=10000000000
  2. `射日诀` → `sect_master_grant` 授予 `fenglei-zifa/she`（风雷子法绝招「射日诀」），min_gongxian=300，需 fenglei-zifa≥100
  3. `风雷四击` → `sect_master_grant` 授予 `fenglei-panfa/fenglei`（风雷盘法绝招「风雷四击」），min_gongxian=1000，需 force≥200，fenglei-panfa≥150
  4. `冰坚地狱` → `sect_master_grant` 授予 `xuantian-zhi/bing`（玄天指绝招「冰坚地狱」），min_gongxian=1500，需 xuantian-wujigong≥180，xuantian-zhi≥180
  5. `玄铁棋盘` → `give_item` 赠予玄铁棋盘（unique，master_id），需 fenglei-panfa≥150，chess≥100，replenish_item=meizhuang:qipan

---

### 2.129 梅庄 (Meizhuang) — 黄钟公 (Huang Zhonggong)

**师父**：黄钟公
**位置**：梅庄（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "meizhuang_huang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/meizhuang/huang.c`

#### 加入条件 (`apprentice` 块)

- LPC `huang.c` 无自定义 `attempt_apprentice(object ob)`（JSON "attempt_apprentice": null），招收完全由 UCL `apprentice` 块 + `gate_order="lpc_meizhuang"` 门控：
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_meizhuang"`，`no_min_shen=true`，`min_exp=400000`，`min_skills={force:180,sword:100,unarmed:100}`，`allow_families=["日月神教"]`，`defer_family="日月神教"`，`defer_master_name="东方不败"`。
  门神：不限制 shen；需江湖经验 ≥ 400,000；内功 force ≥ 180、剑法 sword ≥ 100、拳脚 unarmed ≥ 100（`min_skills` 为 AND 门，全部达标）；日月神教弟子（东方不败门下）先 defer，转由东方不败考察。

> 黄钟公为梅庄大庄主（梅庄四友排行第一）。**收徒**（`permit_recruit=true`，`exp>=400000`，`force>=180`+`sword>=100`+`unarmed>=100`，不限 shen，日月神教徒弟 defer 东方不败）。UCL 有 `teach` 块（20 项武功，gongxian=0）+`no_teach`（longzhua-gong 龙爪功不授）；问询「七弦无形音/七弦黄龙闪/七弦连环诛」→ `sect_master_grant` 授予七弦无形剑绝招；「白玉瑶琴/绿玉洞箫」→ `give_item` 赠予宝物。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 260 | 0 |
| wuzheng_xinfa (五正心法) | 240 | 0 |
| xuantian_wujigong (玄天无极功) | 260 | 0 |
| dodge (轻功) | 260 | 0 |
| meihua_zhuang (天罡梅花桩) | 260 | 0 |
| parry (招架) | 260 | 0 |
| sword (剑法) | 260 | 0 |
| unarmed (拳脚) | 260 | 0 |
| qixian_wuxingjian (七弦无形剑) | 260 | 0 |
| cuff (拳法) | 240 | 0 |
| zuiquan_sanda (醉拳三打) | 240 | 0 |
| claw (爪法) | 200 | 0 |
| strike (掌法) | 240 | 0 |
| qingmang_zhang (青芒掌) | 240 | 0 |
| literate (读书写字) | 240 | 0 |
| buddhism (佛学) | 150 | 0 |
| tanqin_jifa (弹琴剑法) | 400 | 0 |
| guangling_san (广陵散) | 400 | 0 |
| qingxin_pushan (清心普善咒) | 400 | 0 |
| martial_cognize (武学修养) | 240 | 0 |

#### 黄钟公 (meizhuang_huang) 自身武功 (LPC `meizhuang/huang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| wuzheng-xinfa (五正心法) | 240 |
| xuantian-wujigong (玄天无极功) | 260 |
| dodge (轻功) | 260 |
| meihua-zhuang (天罡梅花桩) | 260 |
| parry (招架) | 260 |
| sword (剑法) | 260 |
| unarmed (拳脚) | 260 |
| qixian-wuxingjian (七弦无形剑) | 260 |
| cuff (拳法) | 240 |
| zuiquan-sanda (醉拳三打) | 240 |
| claw (爪法) | 200 |
| longzhua-gong (龙爪功) | 200 |
| strike (掌法) | 240 |
| qingmang-zhang (青芒掌) | 240 |
| literate (读书写字) | 240 |
| buddhism (佛学) | 150 |
| tanqin-jifa (弹琴剑法) | 400 |
| guangling-san (广陵散) | 400 |
| qingxin-pushan (清心普善咒) | 400 |
| martial-cognize (武学修养) | 240 |
| qixian-wuxingjian (七弦无形剑) | 10 |

#### 不可学习 (no_teach)

- `longzhua-gong (龙爪功)` — LPC `set("no_teach/longzhua-gong")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `日月神教` → `meizhuang_riyue`，授予七弦无形剑入门（granted_level=10，unlock `qixian-wuxingjian/yin/shan/zhu`），min_gongxian=10000，min_bank_coins=10000000000
  2. `七弦无形音` → `sect_master_grant` 授予 `qixian-wuxingjian/yin`（七弦无形剑绝招「七弦无形音」），min_gongxian=500，需 force≥250，qixian-wuxingjian≥160，tanqin-jifa≥120
  3. `七弦黄龙闪` → `sect_master_grant` 授予 `qixian-wuxingjian/shan`（七弦无形剑绝招「七弦黄龙闪」），min_gongxian=500，需 force≥250，qixian-wuxingjian≥160，tanqin-jifa≥120
  4. `七弦连环诛` → `sect_master_grant` 授予 `qixian-wuxingjian/zhu`（七弦无形剑绝招「七弦连环诛」），min_gongxian=2000，需 force≥300，qixian-wuxingjian≥180，tanqin-jifa≥150
  5. `绿玉洞箫` → `give_item` 赠予绿玉洞箫（unique，master_id），需 qixian_wuxingjian≥150，tanqin_jifa≥150
  6. `白玉瑶琴` → `give_item` 赠予白玉瑶琴（unique，master_id），需 qixian_wuxingjian≥150，tanqin_jifa≥150

---

### 2.130 梅庄 (Meizhuang) — 秃笔翁 (Tu Bi Weng)

**师父**：秃笔翁
**位置**：梅庄（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "meizhuang_tubi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/meizhuang/tubi.c`

#### 加入条件 (`apprentice` 块)

- LPC `tubi.c` 无自定义 `attempt_apprentice(object ob)`（JSON "attempt_apprentice": null），招收完全由 UCL `apprentice` 块 + `gate_order="lpc_meizhuang"` 门控：
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order="lpc_meizhuang"`，`no_min_shen=true`，`min_exp=50000`，`any_min_skills={wuzheng_xinfa:80,xuantian_wujigong:80}`，`allow_families=["日月神教"]`。
  门神：不限制 shen；需江湖经验 ≥ 50,000；任一门内功达标即可（五正心法 wuzheng_xinfa ≥ 80 或 玄天无极功 xuantian_wujigong ≥ 80；`any_min_skills` 为 OR 门）。

> 秃笔翁为梅庄三庄主（梅庄四友排行第三）。**收徒**（`permit_recruit=true`，`exp>=50000`，任一门内功>=80，不限 shen）。UCL 有 `teach` 块（13 项武功，gongxian=0）；问询「神笔封穴」、「诗意纵横」→ `sect_master_grant` 授予石鼓打穴笔法绝招。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 220 | 0 |
| wuzheng_xinfa (五正心法) | 200 | 0 |
| xuantian_wujigong (玄天无极功) | 220 | 0 |
| dodge (轻功) | 200 | 0 |
| meihua_zhuang (天罡梅花桩) | 200 | 0 |
| dagger (匕首) | 220 | 0 |
| shigu_bifa (石鼓打穴笔法) | 220 | 0 |
| parry (招架) | 200 | 0 |
| strike (掌法) | 200 | 0 |
| qingmang_zhang (青芒掌) | 200 | 0 |
| calligraphy (书法) | 300 | 0 |
| literate (读书写字) | 300 | 0 |
| martial_cognize (武学修养) | 200 | 0 |

#### 秃笔翁 (meizhuang_tubi) 自身武功 (LPC `meizhuang/tubi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| wuzheng-xinfa (五正心法) | 200 |
| xuantian-wujigong (玄天无极功) | 220 |
| dodge (轻功) | 200 |
| meihua-zhuang (天罡梅花桩) | 200 |
| dagger (匕首) | 220 |
| shigu-bifa (石鼓打穴笔法) | 220 |
| parry (招架) | 200 |
| strike (掌法) | 200 |
| qingmang-zhang (青芒掌) | 200 |
| calligraphy (书法) | 300 |
| literate (读书写字) | 300 |
| martial-cognize (武学修养) | 200 |
| shigu-bifa (石鼓打穴笔法) | 10 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `日月神教` → `meizhuang_riyue`，授予石鼓打穴笔法入门（granted_level=10，unlock `shigu-bifa/feng/shiyi`），min_gongxian=10000，min_bank_coins=10000000000
  2. `神笔封穴` → `sect_master_grant` 授予 `shigu-bifa/feng`（石鼓打穴笔法绝招「神笔封穴」），min_gongxian=300，需 calligraphy≥100，shigu-bifa≥100，force≥150
  3. `诗意纵横` → `sect_master_grant` 授予 `shigu-bifa/shiyi`（石鼓打穴笔法绝招「诗意纵横」），min_gongxian=300，需 calligraphy≥100，shigu-bifa≥100，force≥150

---
