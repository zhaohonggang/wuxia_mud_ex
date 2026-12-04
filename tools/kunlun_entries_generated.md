### 2.157 昆仑派 (Kunlun Sect) — 班淑娴 (Ban Shuxian)

**师父**：班淑娴
**位置**：昆仑山（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/kunlun/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "kunlun_banshuxian")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/kunlun/banshuxian.c`

#### 加入条件 (`apprentice` 块)

- LPC `banshuxian.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控。
  UCL `apprentice` 块：`family = "昆仑派"`，`permit_recruit = true`，`gender = "女性"`，
  `gender_deny = "我看见你们这些臭男人就烦，快给我滚开！"`，
  `min_exp = 150000`，`min_skills = { kunlun_xinfa = 80 }`，
  `betray_sect_deny` / `betray_times_deny` / `other_family_deny`（拒叛教与入他派）。
  门神：仅收 女性，min_exp≥150000，kunlun_xinfa≥80，拒叛教/他派。

> 班淑娴为昆仑派第四代弟子（gen 4，女性，职业 null，title「昆仑派掌门夫人」，`create_family("昆仑派", 4, "掌门夫人")`，shen_type 未标注/中立，LPC/UCL 均位于 `kungfu/class/kunlun/`）。**收徒门控**：仅收 女性，江湖经验≥150000，本门内功昆仑心法≥80，拒收叛教/入他派者。UCL `teach` 块 21 项武功（全部 gongxian=0）；`no_teach` 无；通过 `inquiry` 授予 2 项绝招（损筋诀/无声无色）及 7 项纯文本问询（含「域外梵音」等 5 项指向夫君）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 210 | 0 |
| kunlun_xinfa (昆仑心法) | 200 | 0 |
| liangyi_shengong (两仪神功) | 210 | 0 |
| dodge (轻功) | 180 | 0 |
| chuanyun_bu (穿云步) | 180 | 0 |
| hand (手法) | 210 | 0 |
| sanyin_shou (三阴手) | 210 | 0 |
| cuff (拳法) | 210 | 0 |
| zhentian_quan (震天拳) | 210 | 0 |
| parry (招架) | 200 | 0 |
| sword (剑法) | 200 | 0 |
| kunlun_jian (昆仑剑) | 200 | 0 |
| xunlei_jian (迅雷剑) | 200 | 0 |
| zhengliangyi_jian (正宗两仪剑) | 200 | 0 |
| throwing (暗器) | 180 | 0 |
| kunlun_qifa (昆仑奇功) | 180 | 0 |
| tanqin_jifa (弹琴剑法) | 160 | 0 |
| qiuyue_lai (秋月籁) | 160 | 0 |
| literate (读书写字) | 220 | 0 |
| martial_cognize (武学修养) | 200 | 0 |

#### 班淑娴 (kunlun_banshuxian) 自身武功 (LPC `kunlun/banshuxian.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 210 |
| kunlun-xinfa (昆仑心法) | 200 |
| liangyi-shengong (两仪神功) | 210 |
| dodge (轻功) | 180 |
| chuanyun-bu (穿云步) | 180 |
| hand (手法) | 210 |
| sanyin-shou (三阴手) | 210 |
| cuff (拳法) | 210 |
| zhentian-quan (震天拳) | 210 |
| parry (招架) | 200 |
| sword (剑法) | 200 |
| kunlun-jian (昆仑剑) | 200 |
| xunlei-jian (迅雷剑) | 200 |
| zhengliangyi-jian (正宗两仪剑) | 200 |
| throwing (暗器) | 180 |
| kunlun-qifa (昆仑奇功) | 180 |
| tanqin-jifa (弹琴剑法) | 160 |
| qiuyue-lai (秋月籁) | 160 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

  1. `损筋诀` → UCL `inquiries` `sect_master_grant` 授予 `sanyin-shou/sun`（招式 hand），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 400`，`cost_gongxian = 400`，`min_levels force = 200 / sanyin_shou = 140`，`level_order = ["force", "sanyin-shou"]`，`improve_skills = [hand, sanyin-shou, martial-cognize]`。LPC `ask_skill1`：昆仑派门徒、gongxian≥400、force≥200、sanyin-shou≥140 → 绝招授予，学会「损筋诀」。
  2. `无声无色` → UCL `inquiries` `sect_master_grant` 授予 `zhengliangyi-jian/wu`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 1200`，`cost_gongxian = 1200`，`min_levels force = 220 / dodge = 220 / dex = 45 / zhengliangyi_jian = 160`，`level_order = ["force", "dodge", "dex", "zhengliangyi-jian"]`，`improve_skills = [sword, zhengliangyi-jian, martial-cognize]`。LPC `ask_skill2`：昆仑派门徒、gongxian≥1200、force≥220、dodge≥220、dex≥45、zhengliangyi-jian≥160 → 绝招授予，学会「无声无色」。
  3. `域外梵音` → 纯文本回答："这招你找我丈夫学去，别来烦我。"（班淑娴将三阴手绝技让给夫君贺兰铁心/何足道等掌门人亲授）。
  4. `流星电闪` → 纯文本回答："这招你找我丈夫学去，别来烦我。"
  5. `玉碎昆冈` → 纯文本回答："这招你找我丈夫学去，别来烦我。"
  6. `石破天惊` → 纯文本回答："这招你找我丈夫学去，别来烦我。"
  7. `迅雷一击` → 纯文本回答："这招你找我丈夫学去，别来烦我。"
  8. `绝技` → 纯文本回答："你要问什么绝技？"
  9. `绝招` → 纯文本回答："你要问什么绝招？"

---

### 2.158 昆仑派 (Kunlun Sect) — 何足道 (He Zudao)

**师父**：何足道
**位置**：昆仑山（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/kunlun/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "kunlun_hezudao")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/kunlun/hezudao.c`

#### 加入条件 (`apprentice` 块)

- LPC `hezudao.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控。
  UCL `apprentice` 块：`family = "昆仑派"`，`permit_recruit = true`，
  `min_shen = 10000`（正派门控），`min_exp = 400000`，`hard_min_int = 38`，
  `min_skills = { liangyi_shengong = 100, zhengliangyi_jian = 100 }`（两项需同时达标），
  `betray_sect_deny` / `betray_times_deny` / `other_family_deny`（拒叛教与入他派）。
  门神：正派 shen≥10000，min_exp≥400000，int≥38，两仪神功≥100 且 正两仪剑法≥100，拒叛教/他派。

> 何足道为昆仑派开山祖师（gen 1，男性，shen_type=1 正派，职业 null，绰号「昆仑三圣」，title「昆仑派开山祖师」，`create_family("昆仑派", 1, "祖师")`，LPC/UCL 均位于 `kungfu/class/kunlun/`）。**收徒门控**：正派 侠义值≥10000，江湖经验≥400000，悟性≥38，两仪神功≥100 且 正两仪剑法≥100，拒收叛教/入他派者。UCL `teach` 块 29 项武功（全部 gongxian=0）；`no_teach` 无；通过 `inquiry` 授予 4 项绝招（乾坤劲/日月乾坤/逆转乾坤/日入空山）+ 1 项物品授予（两极剑）及 2 项纯文本问询。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 300 | 0 |
| kunlun_xinfa (昆仑心法) | 300 | 0 |
| liangyi_shengong (两仪神功) | 300 | 0 |
| dodge (轻功) | 300 | 0 |
| chuanyun_bu (穿云步) | 300 | 0 |
| strike (掌法) | 300 | 0 |
| kunlun_zhang (昆仑掌法) | 300 | 0 |
| hand (手法) | 300 | 0 |
| sanyin_shou (三阴手) | 300 | 0 |
| cuff (拳法) | 300 | 0 |
| zhentian_quan (震天拳) | 300 | 0 |
| parry (招架) | 300 | 0 |
| sword (剑法) | 320 | 0 |
| kunlun_jian (昆仑剑) | 300 | 0 |
| xunlei_jian (迅雷剑) | 300 | 0 |
| zhengliangyi_jian (正宗两仪剑) | 300 | 0 |
| qiankun_jian (乾坤神剑) | 320 | 0 |
| throwing (暗器) | 300 | 0 |
| kunlun_qifa (昆仑奇功) | 300 | 0 |
| tanqin_jifa (弹琴剑法) | 320 | 0 |
| jian_jia (蒹葭) | 320 | 0 |
| qiuyue_lai (秋月籁) | 320 | 0 |
| tieqin_yin (铁琴引) | 300 | 0 |
| chess (棋艺) | 320 | 0 |
| literate (读书写字) | 280 | 0 |
| martial_cognize (武学修养) | 300 | 0 |

#### 何足道 (kunlun_hezudao) 自身武功 (LPC `kunlun/hezudao.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 300 |
| kunlun-xinfa (昆仑心法) | 300 |
| liangyi-shengong (两仪神功) | 300 |
| dodge (轻功) | 300 |
| chuanyun-bu (穿云步) | 300 |
| strike (掌法) | 300 |
| kunlun-zhang (昆仑掌法) | 300 |
| hand (手法) | 300 |
| sanyin-shou (三阴手) | 300 |
| cuff (拳法) | 300 |
| zhentian-quan (震天拳) | 300 |
| parry (招架) | 300 |
| sword (剑法) | 320 |
| kunlun-jian (昆仑剑) | 300 |
| xunlei-jian (迅雷剑) | 300 |
| zhengliangyi-jian (正宗两仪剑) | 300 |
| qiankun-jian (乾坤神剑) | 320 |
| throwing (暗器) | 300 |
| kunlun-qifa (昆仑奇功) | 300 |
| tanqin-jifa (弹琴剑法) | 320 |
| jian-jia (蒹葭) | 320 |
| qiuyue-lai (秋月籁) | 320 |
| tieqin-yin (铁琴引) | 300 |
| chess (棋艺) | 320 |
| literate (读书写字) | 280 |
| martial-cognize (武学修养) | 300 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

  1. `乾坤劲` → UCL `inquiries` `sect_master_grant` 授予 `qiankun-jian/qian`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 300`，`cost_gongxian = 300`，`min_levels force = 150 / qiankun_jian = 100`，`level_order = ["force", "qiankun-jian"]`，`improve_skills = [sword, qiankun-jian, martial-cognize]`。LPC `ask_skill1`：昆仑派门徒、gongxian≥300、force≥150、qiankun-jian≥100 → 绝招授予，学会「乾坤劲」。
  2. `日月乾坤` → UCL `inquiries` `sect_master_grant` 授予 `qiankun-jian/riyue`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 1500`，`cost_gongxian = 1500`，`min_levels force = 220 / qiankun_jian = 150`，`level_order = ["force", "qiankun-jian"]`，`improve_skills = [sword, qiankun-jian, martial-cognize]`。LPC `ask_skill2`：昆仑派门徒、gongxian≥1500、force≥220、qiankun-jian≥150 → 绝招授予，学会「日月乾坤」。
  3. `逆转乾坤` → UCL `inquiries` `sect_master_grant` 授予 `qiankun-jian/ni`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`requires_perform = "qiankun-jian/qian"`（须先通晓乾坤劲），`min_gongxian = 1800`，`cost_gongxian = 1800`，`min_levels force = 300 / qiankun_jian = 180`，`level_order = ["force", "qiankun-jian"]`，`improve_skills = [force, liangyi-shengong, sword, qiankun-jian, martial-cognize]`。LPC `ask_skill3`：昆仑派门徒、已会乾坤劲、gongxian≥1800、force≥300、qiankun-jian≥180 → 绝招授予，学会「逆转乾坤」。
  4. `日入空山` → UCL `inquiries` `sect_master_grant` 授予 `kunlun-zhang/kong`（招式 strike），`gate_order = "lpc_kunlun"`，`family = "昆仑派"`，`min_gongxian = 600`，`cost_gongxian = 600`，`min_levels force = 150 / kunlun_zhang = 120`，`level_order = ["force", "kunlun-zhang"]`，`improve_skills = [strike, kunlun-zhang, martial-cognize]`。LPC `ask_skill4`：昆仑派门徒、gongxian≥600、force≥150、kunlun-zhang≥120 → 绝招授予，学会「日入空山」。
  5. `两极剑` → UCL `inquiries` `npc_item_grant` 授予物品 `clone_lib:liangjijian`（两极剑），`count = liangji_count`（reset 1 条），`family = "昆仑派"`，`master_id = true`（仅弟子），`min_skill_levels = { qiankun_jian = 150 }`，`min_skill_levels_or = { tanqin_jifa = 120, chess = 120 }`（琴或棋≥120 亦可），`success = "既然这样，我这柄两极剑你就暂时拿去用吧。"`，`no_item = "你来晚了，我的两极剑现在并不在我手中。"`。LPC `accept_object`：非两极剑拒收（"你给我这种东西干什么？"）。
  6. `绝技` → 纯文本回答："你要问什么绝技？"
  7. `绝招` → 纯文本回答："你要问什么绝招？"

---

### 2.159 昆仑派 (Kunlun Sect) — 卫四娘 (Wei Siniang)

**师父**：卫四娘
**位置**：昆仑山（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/kunlun/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "kunlun_weisiniang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/kunlun/weisiniang.c`

#### 加入条件 (`apprentice` 块)

- LPC `weisiniang.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控。
  UCL `apprentice` 块：`family = "昆仑派"`，`permit_recruit = true`，`gender = "女性"`，
  `gender_deny = "师傅不准我收男弟子，你去找我师兄去吧。"`，
  `min_exp = 10000`，`min_skills = { kunlun_xinfa = 30 }`，
  `betray_sect_deny` / `betray_times_deny` / `other_family_deny`（拒叛教与入他派）。
  门神：仅收 女性，min_exp≥10000，kunlun_xinfa≥30，拒叛教/他派。

> 卫四娘为昆仑派第五代弟子（gen 5，女性，职业 null，绰号「闪电娘娘」，title「弟子」，`create_family("昆仑派", 5, "弟子")`，shen_type 未标注，LPC/UCL 均位于 `kungfu/class/kunlun/`）。**收徒门控**：仅收 女性，江湖经验≥10000，本门内功昆仑心法≥30，拒收叛教/入他派者。UCL `teach` 块 17 项武功（全部 gongxian=0）；`no_teach` 屏蔽 两仪神功/正两仪剑法（均由掌门人亲传，字符串逐字拒绝）；无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 130 | 0 |
| kunlun_xinfa (昆仑心法) | 130 | 0 |
| dodge (轻功) | 130 | 0 |
| chuanyun_bu (穿云步) | 130 | 0 |
| hand (手法) | 140 | 0 |
| sanyin_shou (三阴手) | 140 | 0 |
| cuff (拳法) | 140 | 0 |
| zhentian_quan (震天拳) | 140 | 0 |
| parry (招架) | 140 | 0 |
| sword (剑法) | 130 | 0 |
| xunlei_jian (迅雷剑) | 130 | 0 |
| throwing (暗器) | 140 | 0 |
| kunlun_qifa (昆仑奇功) | 140 | 0 |
| literate (读书写字) | 140 | 0 |
| liangyi_shengong (两仪神功) | 130 | 0 |
| zhengliangyi_jian (正宗两仪剑) | 130 | 0 |
| martial_cognize (武学修养) | 120 | 0 |

#### 卫四娘 (kunlun_weisiniang) 自身武功 (LPC `kunlun/weisiniang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 130 |
| kunlun-xinfa (昆仑心法) | 130 |
| dodge (轻功) | 130 |
| chuanyun-bu (穿云步) | 130 |
| hand (手法) | 140 |
| sanyin-shou (三阴手) | 140 |
| cuff (拳法) | 140 |
| zhentian-quan (震天拳) | 140 |
| parry (招架) | 140 |
| sword (剑法) | 130 |
| xunlei-jian (迅雷剑) | 130 |
| throwing (暗器) | 140 |
| kunlun-qifa (昆仑奇功) | 140 |
| literate (读书写字) | 140 |
| liangyi-shengong (两仪神功) | 130 |
| zhengliangyi-jian (正宗两仪剑) | 130 |
| martial-cognize (武学修养) | 120 |

#### 不可学习 (no_teach)

- `liangyi_shengong (两仪神功)` — 两仪神功需得掌门人亲自传授。（JSON no_teach 同项，已合并）
- `zhengliangyi_jian (正宗两仪剑)` — 正两仪剑法乃本门神功，需要掌门人亲自传授。（JSON no_teach 同项，已合并）


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.160 昆仑派 (Kunlun Sect) — 西华子 (Xi Huazi)

**师父**：西华子
**位置**：昆仑山（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/kunlun/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "kunlun_xihuazi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/kunlun/xihuazi.c`

#### 加入条件 (`apprentice` 块)

- LPC `xihuazi.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice { permit_recruit=true }` 默认门控。
  UCL `apprentice` 块：`family = "昆仑派"`，`permit_recruit = true`，`gender = "男性"`，
  `gender_deny = "师傅不准我收女弟子，你去找我几个师妹吧。"`，
  `min_exp = 10000`，`min_skills = { kunlun_xinfa = 30 }`，
  `betray_sect_deny` / `betray_times_deny` / `other_family_deny`（拒叛教与入他派）。
  门神：仅收 男性，min_exp≥10000，kunlun_xinfa≥30，拒叛教/他派。

> 西华子为昆仑派第五代弟子（gen 5，男性，职业 null，title「弟子」，`create_family("昆仑派", 5, "弟子")`，shen_type 未标注，LPC/UCL 均位于 `kungfu/class/kunlun/`，**继承 F_GUARDER**（守前厅，拒擅闯/背负他人，`meta.guarder` 由 loader 转换）。**收徒门控**：仅收 男性，江湖经验≥10000，本门内功昆仑心法≥30，拒收叛教/入他派者。UCL `teach` 块 17 项武功（全部 gongxian=0）；`no_teach` 屏蔽 两仪神功/正两仪剑法（均由掌门人亲传，字符串逐字拒绝）；无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 150 | 0 |
| kunlun_xinfa (昆仑心法) | 150 | 0 |
| dodge (轻功) | 120 | 0 |
| chuanyun_bu (穿云步) | 120 | 0 |
| hand (手法) | 120 | 0 |
| sanyin_shou (三阴手) | 120 | 0 |
| cuff (拳法) | 120 | 0 |
| zhentian_quan (震天拳) | 120 | 0 |
| parry (招架) | 120 | 0 |
| sword (剑法) | 150 | 0 |
| xunlei_jian (迅雷剑) | 150 | 0 |
| throwing (暗器) | 120 | 0 |
| kunlun_qifa (昆仑奇功) | 120 | 0 |
| literate (读书写字) | 140 | 0 |
| liangyi_shengong (两仪神功) | 120 | 0 |
| zhengliangyi_jian (正宗两仪剑) | 120 | 0 |
| martial_cognize (武学修养) | 100 | 0 |

#### 西华子 (kunlun_xihuazi) 自身武功 (LPC `kunlun/xihuazi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 150 |
| kunlun-xinfa (昆仑心法) | 150 |
| dodge (轻功) | 120 |
| chuanyun-bu (穿云步) | 120 |
| hand (手法) | 120 |
| sanyin-shou (三阴手) | 120 |
| cuff (拳法) | 120 |
| zhentian-quan (震天拳) | 120 |
| parry (招架) | 120 |
| sword (剑法) | 150 |
| xunlei-jian (迅雷剑) | 150 |
| throwing (暗器) | 120 |
| kunlun-qifa (昆仑奇功) | 120 |
| literate (读书写字) | 140 |
| liangyi-shengong (两仪神功) | 120 |
| zhengliangyi-jian (正宗两仪剑) | 120 |
| martial-cognize (武学修养) | 100 |

#### 不可学习 (no_teach)

- `liangyi_shengong (两仪神功)` — 两仪神功需得掌门人亲自传授。（JSON no_teach 同项，已合并）
- `zhengliangyi_jian (正宗两仪剑)` — 正两仪剑法乃本门神功，需要掌门人亲自传授。（JSON no_teach 同项，已合并）


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
