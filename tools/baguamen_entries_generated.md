### 2.141 八卦门 (Baguamen) — 王剑杰 (Wang Jianjie)

**师父**：王剑杰
**位置**：八卦门 / 镇远镖局（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "zhenyuan_wangjianjie")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/zhenyuan/wangjianjie.c`

#### 加入条件 (`apprentice` 块)

- LPC `wangjianjie.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(me)`，失败直接 return；依次检查 combat_exp < 20000（拒），达标后 `say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`min_exp=20000`，`family="八卦门"`，`betray_sect_deny`/`betray_times_deny`/`other_family_deny` 分别覆写叛师、背信、已有师承的拒绝文案，`accept_msg` 为收徒同意文案。无 min_skills、无 min_int_con_both。
  门神：江湖经验 ≥ 20,000；本门或无师承（已有其他师父则以 `other_family_deny` 拒绝）；叛师/背信记录拒绝。

> 王剑杰为王维扬次子、镇远镖局总镖头（gen 2，fighter，“八卦门第二代高手”）。**收徒**（`permit_recruit=true`，`exp>=20000`；无技能/侠义门控；已有师承或叛师背信均拒）。UCL 有 `teach` 块（16 项武功，gongxian=0，family="八卦门"）+`no_teach`（wai-bagua/nei-bagua/bagua-dao 由父/兄亲授）；问询「劈卦拳/背心钉/蝰蟒盘身」→ `sect_master_grant` 授予绝招，gate_order `lpc_kunlun`。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| parry (招架) | 160 | 0 |
| force (内功) | 160 | 0 |
| bagua_xinfa (八卦心法) | 140 | 0 |
| dodge (轻功) | 140 | 0 |
| bagua_bu (八卦步) | 140 | 0 |
| blade (刀法) | 160 | 0 |
| kuimang_dao (奣 mang 刀) | 160 | 0 |
| strike (掌法) | 160 | 0 |
| bagua_zhang (八卦掌) | 140 | 0 |
| bazhen_zhang (八阵掌) | 160 | 0 |
| cuff (拳法) | 140 | 0 |
| bagua_quan (八卦拳) | 140 | 0 |
| throwing (暗器) | 140 | 0 |
| bagua_biao (八卦镖诀) | 140 | 0 |
| literate (读书写字) | 160 | 0 |
| martial_cognize (武学修养) | 140 | 0 |

#### 王剑杰 (zhenyuan_wangjianjie) 自身武功 (LPC `zhenyuan/wangjianjie.c`)

| 武功 | 等级 |
|------|------|
| parry (招架) | 160 |
| wai-bagua (外八卦) | 160 |
| force (内功) | 160 |
| nei-bagua (内八卦) | 160 |
| bagua-xinfa (八卦心法) | 140 |
| dodge (轻功) | 140 |
| bagua-bu (八卦步) | 140 |
| blade (刀法) | 160 |
| bagua-dao (八卦刀) | 160 |
| kuimang-dao (奣 mang 刀) | 160 |
| strike (掌法) | 160 |
| bagua-zhang (八卦掌) | 140 |
| bazhen-zhang (八阵掌) | 160 |
| cuff (拳法) | 140 |
| bagua-quan (八卦拳) | 140 |
| throwing (暗器) | 140 |
| bagua-biao (八卦镖诀) | 140 |
| literate (读书写字) | 160 |
| martial-cognize (武学修养) | 140 |

#### 不可学习 (no_teach)

- `wai-bagua (外八卦)` — LPC `set("no_teach/wai-bagua", "这个…外八卦神功…你还是找我爹或是我哥教你好了。")` 确认。
- `nei-bagua (内八卦)` — LPC `set("no_teach/nei-bagua", "我爹说过了，内八卦神功不能随便传授，你直接找我爹好了。")` 确认。
- `bagua-dao (八卦刀)` — LPC `set("no_teach/bagua-dao", "八卦刀法向来便是由我父亲亲自教授。")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `劈卦拳` → `sect_master_grant` 授予 `bagua-quan/gua`（「劈卦拳」），gate_order `lpc_kunlun`，min_gongxian=100/cost_gongxian=100，force≥100，bagua_quan≥70
  2. `背心钉` → `sect_master_grant` 授予 `bagua-zhang/ding`（「背心钉」），gate_order `lpc_kunlun`，min_gongxian=150/cost_gongxian=150，force≥120，bagua_zhang≥80
  3. `蝰蟒盘身` → `sect_master_grant` 授予 `kuimang-dao/pan`（「蝰蟒盘身」），gate_order `lpc_kunlun`，min_gongxian=50/cost_gongxian=50，force≥60，kuimang_dao≥40

---

### 2.142 八卦门 (Baguamen) — 王剑英 (Wang Jianying)

**师父**：王剑英
**位置**：八卦门 / 镇远镖局（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "zhenyuan_wangjianying")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/zhenyuan/wangjianying.c`

#### 加入条件 (`apprentice` 块)

- LPC `wangjianying.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(me)`，失败直接 return；依次检查 combat_exp < 100000（拒）、bagua_xinfa < 80（拒），达标后 `say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`min_exp=100000`，`min_skills={bagua_xinfa:80}`（AND 门，需 ≥80），`family="八卦门"`，`betray_sect_deny`/`betray_times_deny`/`other_family_deny` 覆写相应拒绝文案，`accept_msg` 为收徒同意文案。
  门神：江湖经验 ≥ 100,000；八卦心法 bagua_xinfa ≥ 80（本门内功修为）；叛师/背信/已有师承均拒。

> 王剑英为王维扬大子、当世八卦门第一高手（gen 2，fighter）。**收徒**（`permit_recruit=true`，`exp>=100000`，`bagua_xinfa>=80` AND 门；叛师/背信/已有师承均拒）。UCL 有 `teach` 块（17 项武功，gongxian=0，family="八卦门"）+`no_teach`（nei-bagua/bagua-dao 由父亲亲授）；问询「掌中夹镖/镖中现掌」→ `sect_master_grant` 授予绝招，gate_order `lpc_kunlun`，双技能存在门（bagua-zhang 与 bagua-biao 皆需≥1）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| parry (招架) | 160 | 0 |
| wai_bagua (外八卦) | 160 | 0 |
| force (内功) | 180 | 0 |
| bagua_xinfa (八卦心法) | 160 | 0 |
| dodge (轻功) | 160 | 0 |
| bagua_bu (八卦步) | 160 | 0 |
| blade (刀法) | 180 | 0 |
| kuimang_dao (奣 mang 刀) | 160 | 0 |
| strike (掌法) | 160 | 0 |
| bagua_zhang (八卦掌) | 160 | 0 |
| bazhen_zhang (八阵掌) | 160 | 0 |
| cuff (拳法) | 160 | 0 |
| bagua_quan (八卦拳) | 160 | 0 |
| throwing (暗器) | 160 | 0 |
| bagua_biao (八卦镖诀) | 160 | 0 |
| literate (读书写字) | 140 | 0 |
| martial_cognize (武学修养) | 160 | 0 |

#### 王剑英 (zhenyuan_wangjianying) 自身武功 (LPC `zhenyuan/wangjianying.c`)

| 武功 | 等级 |
|------|------|
| parry (招架) | 160 |
| wai-bagua (外八卦) | 160 |
| force (内功) | 180 |
| nei-bagua (内八卦) | 180 |
| bagua-xinfa (八卦心法) | 160 |
| dodge (轻功) | 160 |
| bagua-bu (八卦步) | 160 |
| blade (刀法) | 180 |
| bagua-dao (八卦刀) | 180 |
| kuimang-dao (奣 mang 刀) | 160 |
| strike (掌法) | 160 |
| bagua-zhang (八卦掌) | 160 |
| bazhen-zhang (八阵掌) | 160 |
| cuff (拳法) | 160 |
| bagua-quan (八卦拳) | 160 |
| throwing (暗器) | 160 |
| bagua-biao (八卦镖诀) | 160 |
| literate (读书写字) | 140 |
| martial-cognize (武学修养) | 160 |

#### 不可学习 (no_teach)

- `nei-bagua (内八卦)` — LPC `set("no_teach/nei-bagua", "内八卦神功必须由我父亲亲自传授。")` 确认。
- `bagua-dao (八卦刀)` — LPC `set("no_teach/bagua-dao", "八卦刀法向来便是由我父亲亲自教授。")` 确认。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `掌中夹镖` → `sect_master_grant` 授予 `bagua-zhang/jia`（「掌中夹镖」），gate_order `lpc_kunlun`，presence_skills=[bagua-zhang, bagua-biao]，min_gongxian=400/cost_gongxian=400，bagua_zhang≥120，bagua_biao≥120，force≥150
  2. `镖中现掌` → `sect_master_grant` 授予 `bagua-biao/xian`（「镖中现掌」），gate_order `lpc_kunlun`，presence_skills=[bagua-zhang, bagua-biao]，min_gongxian=400/cost_gongxian=400，bagua_zhang≥120，bagua_biao≥120，force≥200

---

### 2.143 八卦门 (Baguamen) — 王维扬 (Wang Weiyang)

**师父**：王维扬
**位置**：八卦门 / 镇远镖局（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "zhenyuan_wangweiyang")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/zhenyuan/wangweiyang.c`

#### 加入条件 (`apprentice` 块)

- LPC `wangweiyang.c` 自定义 `attempt_apprentice`（非 null）：先 `permit_recruit(me)`，失败直接 return；依次检查 int<35 且 con<35（两项同时低于 35 才拒，即 min_int_con_both=35）、combat_exp < 320000（拒）、bagua_xinfa < 100（拒），达标后 `say` 同意并 `recruit`。
  UCL `apprentice` 块：`permit_recruit=true`，`min_int_con_both=35`（int 与 con 双派生值均≥35 方放行，任一低于则拒），`min_exp=320000`，`min_skills={bagua_xinfa:100}`（本门内功 ≥100），`family="八卦门"`，`allow_families=["商家堡"]`、`allow_master_name="商剑鸣"`（他派门例外：商家堡弟子或师父为商剑鸣者放行），`betray_sect_deny`/`betray_times_deny`/`other_family_deny` 覆写拒绝文案，`accept_msg` 为收徒同意文案。
  门神：智力 int≥35 且体质 con≥35（两项同时低于35才拒）；江湖经验 ≥ 320,000；八卦心法 bagua_xinfa ≥ 100。商家堡弟子或师父商剑鸣推荐者优先放行。叛师/背信/已有师承均拒。

> 王维扬为镇远镖局创始人、八卦门掌门（gen 1，fighter，绰号「威震河朔」，“宁碰阎王，莫碰老王”）。**收徒**（`permit_recruit=true`，`int>=35 且 con>=35`，`exp>=320000`，`bagua_xinfa>=100`；商家堡弟子或师父商剑鸣者放行；叛师/背信/已有师承均拒）。UCL 有 `teach` 块（22 项武功，gongxian=0，family="八卦门"），无 `no_teach`（八卦门武学尽传）；问询「八卦震/神卦天印/乾坤一掷/翻卦连环掌/劈天神芒/天刀八势/杀龙无悔」→ `sect_master_grant` 授予绝招（gate_order `lpc_kunlun`，天刀八势走专属 `lpc_zhenyuan_tian` 并设商家堡专属分支）；「厚背紫金刀」→ `give_item` 授予 `clone_lib:houbeidao`（unique，master_id，owner_check，bagua_dao≥120）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 260 | 0 |
| nei_bagua (内八卦) | 260 | 0 |
| bagua_xinfa (八卦心法) | 240 | 0 |
| parry (招架) | 260 | 0 |
| wai_bagua (外八卦) | 260 | 0 |
| dodge (轻功) | 240 | 0 |
| bagua_bu (八卦步) | 240 | 0 |
| unarmed (拳脚) | 240 | 0 |
| youshen_zhang (游身八卦掌) | 240 | 0 |
| strike (掌法) | 240 | 0 |
| bagua_zhang (八卦掌) | 240 | 0 |
| bazhen_zhang (八阵掌) | 240 | 0 |
| cuff (拳法) | 240 | 0 |
| bagua_quan (八卦拳) | 240 | 0 |
| yanqing_quan (燕青拳) | 240 | 0 |
| blade (刀法) | 260 | 0 |
| bagua_dao (八卦刀) | 260 | 0 |
| kuimang_dao (奣 mang 刀) | 240 | 0 |
| throwing (暗器) | 240 | 0 |
| bagua_biao (八卦镖诀) | 240 | 0 |
| literate (读书写字) | 220 | 0 |
| martial_cognize (武学修养) | 240 | 0 |

#### 王维扬 (zhenyuan_wangweiyang) 自身武功 (LPC `zhenyuan/wangweiyang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| nei-bagua (内八卦) | 260 |
| bagua-xinfa (八卦心法) | 240 |
| parry (招架) | 260 |
| wai-bagua (外八卦) | 260 |
| dodge (轻功) | 240 |
| bagua-bu (八卦步) | 240 |
| unarmed (拳脚) | 240 |
| youshen-zhang (游身八卦掌) | 240 |
| strike (掌法) | 240 |
| bagua-zhang (八卦掌) | 240 |
| bazhen-zhang (八阵掌) | 240 |
| cuff (拳法) | 240 |
| bagua-quan (八卦拳) | 240 |
| yanqing-quan (燕青拳) | 240 |
| blade (刀法) | 260 |
| bagua-dao (八卦刀) | 260 |
| kuimang-dao (奣 mang 刀) | 240 |
| throwing (暗器) | 240 |
| bagua-biao (八卦镖诀) | 240 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 240 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `八卦震` → `sect_master_grant` 授予 `wai-bagua/zhen`（「八卦震」），gate_order `lpc_kunlun`，min_gongxian=100/cost_gongxian=100，force≥100，wai_bagua≥60
  2. `神卦天印` → `sect_master_grant` 授予 `bazhen-zhang/yin`（「神卦天印」），gate_order `lpc_kunlun`，min_gongxian=500/cost_gongxian=500，force≥180，bazhen_zhang≥130
  3. `乾坤一掷` → `sect_master_grant` 授予 `bagua-biao/zhi`（「乾坤一掷」），gate_order `lpc_kunlun`，min_gongxian=800/cost_gongxian=800，force≥200，bagua_biao≥120
  4. `翻卦连环掌` → `sect_master_grant` 授予 `youshen-zhang/fan`（「翻卦连环掌」），gate_order `lpc_kunlun`，min_gongxian=500/cost_gongxian=500，force≥160，youshen_zhang≥120
  5. `劈天神芒` → `sect_master_grant` 授予 `bagua-dao/mang`（「劈天神芒」），gate_order `lpc_kunlun`，min_gongxian=1000/cost_gongxian=1000，bagua_dao≥140，wai_bagua≥140，force≥200
  6. `天刀八势` → `sect_master_grant` 授予 `bagua-dao/tian`（「天刀八势」），gate_order `lpc_zhenyuan_tian`（专属门序，family_exception="商家堡" 设专属拒绝文案），min_gongxian=2400/cost_gongxian=2400，bagua_dao≥200，wai_bagua≥200，nei_bagua≥200，max_neili≥3200
  7. `杀龙无悔` → `sect_master_grant` 授予 `bagua-dao/sha`（「杀龙无悔」），gate_order `lpc_kunlun`，min_gongxian=1800/cost_gongxian=1800，bagua_dao≥180，force≥250
  8. `厚背紫金刀` → `give_item` 授予 `clone_lib:houbeidao`（厚背紫金刀，unique），master_id=true（仅本师亲传），owner_check=true，min_skill_levels bagua_dao≥120

---
