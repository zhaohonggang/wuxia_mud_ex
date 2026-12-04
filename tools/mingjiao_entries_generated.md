### 2.102 明教 (Mingjiao) — 冷谦 (Leng Qian)

**师父**：冷谦
**位置**：明教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "mingjiao_lengqian")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/mingjiao/lengqian.c`

#### 加入条件 (`apprentice` 块)

- LPC `lengqian.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen >= 0`（`shen < 0` 即拒绝，"阁下身染邪气，还是及早回头得好。"）；满足后 `command("recruit " + ob->query("id"))` 收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=0`，`min_shen_deny="阁下身染邪气，还是及早回头得好。"`。

> 冷谦为明教五散人（gen=37，冷面先生），收徒门槛最低（shen>=0，无 class/性别限制，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 140 | 0 |
| shenghuo_xinfa (圣火心法) | 140 | 0 |
| dodge (轻功) | 120 | 0 |
| shenghuo_bu (圣火步) | 120 | 0 |
| cuff (拳法) | 140 | 0 |
| pili_quan (霹雳拳) | 140 | 0 |
| parry (招架) | 140 | 0 |
| strike (掌法) | 140 | 0 |
| sword (剑法) | 140 | 0 |
| literate (读书写字) | 120 | 0 |
| martial_cognize (武学修养) | 100 | 0 |

#### 冷谦 (mingjiao_lengqian) 自身武功 (LPC `mingjiao/lengqian.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| shenghuo-xinfa (圣火心法) | 140 |
| dodge (轻功) | 120 |
| shenghuo-bu (圣火步) | 120 |
| cuff (拳法) | 140 |
| pili-quan (霹雳拳) | 140 |
| parry (招架) | 140 |
| strike (掌法) | 140 |
| sword (剑法) | 140 |
| literate (读书写字) | 120 |
| martial-cognize (武学修养) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`accept_ask` / `inquiry` / `sect_master_grant`)

  1. `紫雷劲` → `accept_ask()` / `inquiry`（`pili-quan/jin`） —— min_shen=500, min_gongxian=80, cost=80, pili_quan>=40, force>=120

---

### 2.103 明教 (Mingjiao) — 韦一笑 (Wei Yixiao)

**师父**：韦一笑
**位置**：明教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "mingjiao_weiyixiao")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/mingjiao/weiyixiao.c`

#### 加入条件 (`apprentice` 块)

- LPC `weiyixiao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen >= 10000`；`shenghuo-xinfa >= 100`；`dodge >= 100`；满足后收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=10000`，`min_skills={shenghuo_xinfa=100, dodge=100}`，`recruit_skill_order=[shenghuo-xinfa, dodge]`。

> 韦一笑为明教青翼蝠王（gen=36），收徒门槛中等（shen>=10000，圣火心法>=100，基本轻功>=100，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 220 | 0 |
| dodge (轻功) | 240 | 0 |
| strike (掌法) | 240 | 0 |
| sword (剑法) | 220 | 0 |
| claw (爪法) | 220 | 0 |
| sougu_yingzhua (搜骨鹰爪功) | 220 | 0 |
| parry (招架) | 220 | 0 |
| shenghuo_xinfa (圣火心法) | 220 | 0 |
| qingfu_shenfa (青蝠身法) | 240 | 0 |
| shenghuo_bu (圣火步) | 240 | 0 |
| hanbing_mianzhang (寒冰绵掌) | 240 | 0 |
| literate (读书写字) | 200 | 0 |
| martial_cognize (武学修养) | 180 | 0 |

#### 韦一笑 (mingjiao_weiyixiao) 自身武功 (LPC `mingjiao/weiyixiao.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| dodge (轻功) | 240 |
| strike (掌法) | 240 |
| sword (剑法) | 220 |
| claw (爪法) | 220 |
| sougu-yingzhua (搜骨鹰爪功) | 220 |
| parry (招架) | 220 |
| shenghuo-xinfa (圣火心法) | 220 |
| qingfu-shenfa (青蝠身法) | 240 |
| shenghuo-bu (圣火步) | 240 |
| hanbing-mianzhang (寒冰绵掌) | 240 |
| literate (读书写字) | 200 |
| martial-cognize (武学修养) | 180 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`accept_ask` / `inquiry` / `sect_master_grant`)

  1. `赤血爪` → `accept_ask()` / `inquiry`（`sougu-yingzhua/xue`） —— min_shen=11000, min_gongxian=200, cost=200, sougu_yingzhua>=60, force>=80
  2. `连绵不绝` → `accept_ask()` / `inquiry`（`hanbing-mianzhang/jue`） —— min_shen=14000, min_gongxian=480, cost=480, hanbing_mianzhang>=100

---

### 2.104 明教 (Mingjiao) — 谢逊 (Xie Xun)

**师父**：谢逊
**位置**：明教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "mingjiao_xiexun")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/mingjiao/xiexun.c`

#### 加入条件 (`apprentice` 块)

- LPC `xiexun.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen >= 40000`；`shenghuo-xinfa >= 140`；`combat_exp >= 380000`；满足后收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=40000`，`min_skills={shenghuo_xinfa=140}`，`min_exp=380000`，`recruit_skill_order=[shenghuo-xinfa]`。

> 谢逊为明教金毛狮王（gen=36），收徒门槛较高（shen>=40000，圣火心法>=140，经验>=380000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 280 | 0 |
| dodge (轻功) | 260 | 0 |
| parry (招架) | 260 | 0 |
| hand (手法) | 280 | 0 |
| cuff (拳法) | 280 | 0 |
| shenghuo_xinfa (圣火心法) | 280 | 0 |
| shenghuo_bu (圣火步) | 260 | 0 |
| pili_shou (混元霹雳手) | 280 | 0 |
| pili_quan (霹雳拳) | 280 | 0 |
| qishang_quan (七伤拳) | 280 | 0 |
| literate (读书写字) | 240 | 0 |
| martial_cognize (武学修养) | 220 | 0 |

#### 谢逊 (mingjiao_xiexun) 自身武功 (LPC `mingjiao/xiexun.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 280 |
| dodge (轻功) | 260 |
| parry (招架) | 260 |
| hand (手法) | 280 |
| cuff (拳法) | 280 |
| shenghuo-xinfa (圣火心法) | 280 |
| shenghuo-bu (圣火步) | 260 |
| pili-shou (混元霹雳手) | 280 |
| pili-quan (霹雳拳) | 280 |
| qishang-quan (七伤拳) | 280 |
| literate (读书写字) | 240 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`accept_ask` / `inquiry` / `sect_master_grant`)

  1. `天地混元` → `accept_ask()` / `inquiry`（`pili-shou/hun`） —— min_shen=48000, min_gongxian=550, cost=550, pili_shou>=140, force>=240
  2. `伤字诀` → `accept_ask()` / `inquiry`（`qishang-quan/shang`） —— min_shen=48000, min_gongxian=550, cost=550, qishang_quan>=120, force>=180
  3. `魂魄飞扬` → `accept_ask()` / `inquiry`（`qishang-quan/fei`） —— min_shen=68000, min_gongxian=850, cost=850, qishang_quan>=160, force>=260

---

### 2.105 明教 (Mingjiao) — 杨逍 (Yang Xiao)

**师父**：杨逍
**位置**：明教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "mingjiao_yangxiao")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/mingjiao/yangxiao.c`

#### 加入条件 (`apprentice` 块)

- LPC `yangxiao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen >= 80000`；`shenghuo-xinfa >= 160`；`dodge >= 160`；`combat_exp >= 700000`；满足后收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=80000`，`min_skills={shenghuo_xinfa=160, dodge=160}`，`min_exp=700000`，`recruit_skill_order=[shenghuo-xinfa, dodge]`。

> 杨逍为明教光明左使（gen=36），收徒门槛较高（shen>=80000，圣火心法>=160，基本轻功>=160，经验>=700000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 320 | 0 |
| dodge (轻功) | 340 | 0 |
| strike (掌法) | 340 | 0 |
| sword (剑法) | 320 | 0 |
| parry (招架) | 320 | 0 |
| cuff (拳法) | 320 | 0 |
| unarmed (拳脚) | 320 | 0 |
| pili_quan (霹雳拳) | 320 | 0 |
| shenghuo_xinfa (圣火心法) | 320 | 0 |
| shenghuo_bu (圣火步) | 340 | 0 |
| pomopima_jian (泼墨披麻剑) | 340 | 0 |
| xiaoyao_jian (逍遥剑法) | 340 | 0 |
| literate (读书写字) | 300 | 0 |
| martial_cognize (武学修养) | 280 | 0 |

#### 杨逍 (mingjiao_yangxiao) 自身武功 (LPC `mingjiao/yangxiao.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 320 |
| dodge (轻功) | 340 |
| strike (掌法) | 340 |
| sword (剑法) | 320 |
| parry (招架) | 320 |
| cuff (拳法) | 320 |
| unarmed (拳脚) | 320 |
| pili-quan (霹雳拳) | 320 |
| shenghuo-xinfa (圣火心法) | 320 |
| shenghuo-bu (圣火步) | 340 |
| pomopima-jian (泼墨披麻剑) | 340 |
| xiaoyao-jian (逍遥剑法) | 340 |
| literate (读书写字) | 300 |
| martial-cognize (武学修养) | 280 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`accept_ask` / `inquiry` / `sect_master_grant`)

  1. `醉里乾坤` → `accept_ask()` / `inquiry`（`pomopima-jian/zui`） —— min_shen=80000, min_gongxian=700, cost=700, pomopima_jian>=120, force>=180
  2. `飞剑诀` → `accept_ask()` / `inquiry`（`xiaoyao-jian/fei`） —— min_shen=80000, min_gongxian=400, cost=400, xiaoyao_jian>=60
  3. `快剑诀` → `accept_ask()` / `inquiry`（`xiaoyao-jian/kuai`） —— min_shen=85000, min_gongxian=680, cost=680, xiaoyao_jian>=160, dodge>=260
  4. `奇剑诀` → `accept_ask()` / `inquiry`（`xiaoyao-jian/qi`） —— min_shen=88000, min_gongxian=780, cost=780, xiaoyao_jian>=160, max_neili>=3000
  5. `幻灵剑` → 物品授予（give_item(huanlingjian)） —— give_item, 非武功授予；min_shen=80000, xiaoyao_jian>=120, 仅限弟子

---

### 2.106 明教 (Mingjiao) — 殷天正 (Yin Tianzheng)

**师父**：殷天正
**位置**：明教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "mingjiao_yintianzheng")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/mingjiao/yintianzheng.c`

#### 加入条件 (`apprentice` 块)

- LPC `yintianzheng.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen >= 60000`；`shenghuo-xinfa >= 180`；`combat_exp >= 450000`；满足后收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=60000`，`min_skills={shenghuo_xinfa=180}`，`min_exp=450000`，`recruit_skill_order=[shenghuo-xinfa]`。

> 殷天正为明教白眉鹰王（gen=36），收徒门槛较高（shen>=60000，圣火心法>=180，经验>=450000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 280 | 0 |
| dodge (轻功) | 260 | 0 |
| parry (招架) | 260 | 0 |
| strike (掌法) | 280 | 0 |
| cuff (拳法) | 280 | 0 |
| pili_quan (霹雳拳) | 280 | 0 |
| finger (指法) | 280 | 0 |
| shenghuo_xinfa (圣火心法) | 280 | 0 |
| shenghuo_bu (圣火步) | 260 | 0 |
| yinfeng_dao (阴风刀) | 280 | 0 |
| tougu_zhen (透骨针) | 280 | 0 |
| literate (读书写字) | 240 | 0 |
| martial_cognize (武学修养) | 220 | 0 |

#### 殷天正 (mingjiao_yintianzheng) 自身武功 (LPC `mingjiao/yintianzheng.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 280 |
| dodge (轻功) | 260 |
| parry (招架) | 260 |
| strike (掌法) | 280 |
| cuff (拳法) | 280 |
| pili-quan (霹雳拳) | 280 |
| finger (指法) | 280 |
| shenghuo-xinfa (圣火心法) | 280 |
| shenghuo-bu (圣火步) | 260 |
| yinfeng-dao (阴风刀) | 280 |
| tougu-zhen (透骨针) | 280 |
| literate (读书写字) | 240 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`accept_ask` / `inquiry` / `sect_master_grant`)

  1. `封杀` → `accept_ask()` / `inquiry`（`tougu-zhen/feng`） —— min_shen=68000, min_gongxian=750, cost=750, tougu_zhen>=100, force>=260, max_neili>=2400
  2. `绝杀` → `accept_ask()` / `inquiry`（`yinfeng-dao/jue`） —— min_shen=68000, min_gongxian=750, cost=750, yinfeng_dao>=140, force>=260, max_neili>=2400

---

### 2.107 明教 (Mingjiao) — 张无忌 (Zhang Wuji)

**师父**：张无忌
**位置**：明教（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "mingjiao_zhangwuji")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/mingjiao/zhangwuji.c`

#### 加入条件 (`apprentice` 块)

- LPC `zhangwuji.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen >= 90000`；`shenghuo-xinfa >= 180`；`force >= 180`；`combat_exp >= 800000`；满足后收徒。
  UCL `apprentice` 块：`permit_recruit=true`，`gate_order=lpc_mingjiao`，`min_shen=90000`，`min_skills={shenghuo_xinfa=180, force=180}`，`min_exp=800000`，`recruit_skill_order=[shenghuo-xinfa, force]`。

> 张无忌为明教教主（gen=36，title=教主），收徒门槛最高（shen>=90000，圣火心法>=180，基本内功>=180，经验>=800000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 360 | 0 |
| unarmed (拳脚) | 340 | 0 |
| dodge (轻功) | 340 | 0 |
| parry (招架) | 340 | 0 |
| cuff (拳法) | 340 | 0 |
| sword (剑法) | 340 | 0 |
| jiuyang_shengong (九阳神功) | 360 | 0 |
| shenghuo_shengong (圣火神功) | 360 | 0 |
| shenghuo_xinfa (圣火心法) | 360 | 0 |
| qiankun_danuoyi (乾坤大挪移) | 360 | 0 |
| shenghuo_bu (圣火步) | 340 | 0 |
| qishang_quan (七伤拳) | 340 | 0 |
| taiji_quan (太极拳) | 340 | 0 |
| taiji_jian (太极剑) | 340 | 0 |
| shenghuo_ling (圣火令法) | 340 | 0 |

#### 张无忌 (mingjiao_zhangwuji) 自身武功 (LPC `mingjiao/zhangwuji.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 360 |
| unarmed (拳脚) | 340 |
| dodge (轻功) | 340 |
| parry (招架) | 340 |
| cuff (拳法) | 340 |
| sword (剑法) | 340 |
| jiuyang-shengong (九阳神功) | 360 |
| shenghuo-shengong (圣火神功) | 360 |
| shenghuo-xinfa (圣火心法) | 360 |
| qiankun-danuoyi (乾坤大挪移) | 360 |
| shenghuo-bu (圣火步) | 340 |
| qishang-quan (七伤拳) | 340 |
| taiji-quan (太极拳) | 340 |
| taiji-jian (太极剑) | 340 |
| shenghuo-ling (圣火令法) | 340 |

#### 不可学习 (no_teach)

- `jiuyang-shengong (九阳神功)` — LPC `set("no_teach/jiuyang-shengong")` 确认。
- `taiji-jian (太极剑)` — LPC `set("no_teach/taiji-jian")` 确认。
- `taiji-quan (太极拳)` — LPC `set("no_teach/taiji-quan")` 确认。
- `qishang-quan (七伤拳)` — LPC `set("no_teach/qishang-quan")` 确认。
- `qiankun-danuoyi (乾坤大挪移)` — LPC `set("no_teach/qiankun-danuoyi")` 确认。


#### 绝招授予 (`accept_ask` / `inquiry` / `sect_master_grant`)

  1. `吸焰令` → `accept_ask()` / `inquiry`（`shenghuo-ling/xi`） —— min_shen=100000, min_gongxian=800, cost=800, shenghuo_ling>=140, max_neili>=2000
  2. `敛心令` → `accept_ask()` / `inquiry`（`shenghuo-ling/lian`） —— min_shen=100000, min_gongxian=800, cost=800, shenghuo_ling>=160, max_neili>=2200
  3. `光华令` → `accept_ask()` / `inquiry`（`shenghuo-ling/hua`） —— min_shen=80000, min_gongxian=900, cost=900, shenghuo_ling>=160, max_neili>=2400
  4. `残血令` → `accept_ask()` / `inquiry`（`shenghuo-ling/can`） —— min_shen=100000, min_gongxian=1000, cost=1000, shenghuo_ling>=220, force>=350, max_neili>=5000
  5. `混沌一阳` → `accept_ask()` / `inquiry`（`jiuyang-shengong/hun`） —— no_family_check, jiuyang_shengong>=180, force>=270, max_neili>=2000
  6. `九曦混阳` → `accept_ask()` / `inquiry`（`jiuyang-shengong/jiu`） —— no_family_check, jiuyang_shengong>=200, force>=320, max_neili>=5000
  7. `金阳破岭` → `accept_ask()` / `inquiry`（`jiuyang-shengong/po`） —— no_family_check, jiuyang_shengong>=220, sword>=240, force>=240, max_neili>=5500
  8. `骄阳劈天` → `accept_ask()` / `inquiry`（`jiuyang-shengong/pi`） —— no_family_check, jiuyang_shengong>=220, blade>=240, force>=240, max_neili>=5500
  9. `魔光日无极` → `accept_ask()` / `inquiry`（`jiuyang-shengong/ri`） —— no_family_check, jiuyang_shengong>=260, max_neili>=8000
  10. `历练/历炼` → 任务授予（quest(mingjiao_lilian)） —— quest, 非武功授予；明教大殿历练任务

---
