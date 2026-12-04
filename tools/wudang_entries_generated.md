### 2.178 武当派 (Wudang Sect) — 陆菲青 (Lu Feiqing)

**师父**：陆菲青
**位置**：开封州桥（`kaifeng.ucl` room `road4`）；LPC 位于 `kungfu/class/honghua/lu.c`
**数据文件**：`data/world/clone_lib.ucl` (characters "honghua_lu")；落位 `data/world/kaifeng.ucl` room `road4`（州桥）
**LPC 源码**：`/c/files/git/mud/kungfu/class/honghua/lu.c`

#### 加入条件 (`apprentice` 块)

- LPC `honghua/lu.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`**，直接无条件拒收：`command("sigh")` + `command("say 我不收徒，若要拜师你直接去武当山好了。")`。
  UCL `characters "honghua_lu"` 的 `apprentice` 块与之一致：`family = "红花会"`、`deny_all = true`、`deny_msg = "我不收徒，若要拜师你直接去武当山好了。"`。
  **数据归属异常**：LPC `create_family("武当派", 17, "掌门")` 把陆菲青记作武当派掌门，但 UCL `teach.family = "红花会"`、`apprentice.family = "红花会"`，LPC 台词亦称「若要拜师你直接去武当山好了」。本条按 JSON `family = 武当派` 归入本批，实际门派归属以红花会为准（源数据误植，不自动修正）。

> 陆菲青（绵里藏针，`shen_type=1`，`combat_exp=4000000`，age 62，class=scholar，gen 17）。**不收徒**（LPC 无条件拒收 + UCL `deny_all=true`），但对红花会弟子开放 `recognize_apprentice` 教学：`require_family="红花会"`、`require_master_ids=["chen jialuo","wuchen daozhang","zhao banshan"]`、`min_shen=50000`，仅开放 `sword`/`rouyun-jian`/`unarmed`/`xuangong-quan`/`throwing`/`furong-jinzhen` 六门，`max_skill_levels` 三项均 179。

#### 可学习武功 (`teach_skills`)

- UCL `teach.family = "红花会"`（**非武当派**），`teach_skills` 共 14 门（`gongxian` 均为 5）：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| force (内功) | 260 | 5 |
| taiji_shengong (太极神功) | 260 | 5 |
| unarmed (拳脚) | 240 | 5 |
| xuangong_quan (无极玄功拳) | 240 | 5 |
| dodge (轻功) | 240 | 5 |
| tiyunzong (体云纵) | 240 | 5 |
| sword (剑法) | 240 | 5 |
| rouyun_jian (柔云剑法) | 240 | 5 |
| taiji_jian (太极剑) | 240 | 5 |
| parry (招架) | 240 | 5 |
| throwing (暗器) | 240 | 5 |
| furong_jinzhen (芙蓉金针) | 240 | 5 |
| martial_cognize (武学修养) | 220 | 5 |
| literate (读书写字) | 220 | 5 |

  `recognize` 块：`require_family = "红花会"`、`require_master_ids = ["chen jialuo", "wuchen daozhang", "zhao banshan"]`、`min_shen = 50000`、`allowed_skills = ["sword", "rouyun-jian", "unarmed", "xuangong-quan", "throwing", "furong-jinzhen"]`、`max_skill_levels = { sword = 179, unarmed = 179, throwing = 179 }`、`first_meet_mark = "can_learn/lufeiqing"`。

#### 陆菲青 (honghua_lu) 自身武功 (LPC `honghua/lu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| taiji-shengong (太极神功) | 260 |
| unarmed (拳脚) | 240 |
| xuangong-quan (无极玄功拳) | 240 |
| dodge (轻功) | 240 |
| tiyunzong (体云纵) | 240 |
| sword (剑法) | 240 |
| rouyun-jian (柔云剑法) | 240 |
| taiji-jian (太极剑) | 240 |
| parry (招架) | 240 |
| throwing (暗器) | 240 |
| furong-jinzhen (芙蓉金针) | 240 |
| martial-cognize (武学修养) | 220 |
| literate (读书写字) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。

  1. `芙蓉金针` → `give_item`（`kaifeng:jinzhen`，`count=zhen_count`（3 支）、`unique=false`、`allowed_families=["红花会","武当派"]`、`furong_jinzhen>=80`）
  2. `白龙剑` → `give_item`（`clone_lib:bailongjian`，`unique=true`、`allowed_families=["红花会","武当派"]`、`allowed_master_ids=["chen jialuo","wuchen daozhang","zhao banshan"]`、`min_shen=30000`、`rouyun_jian>=150`、`owner_check`）
  3. `金针现影` → `sect_master_grant`（`furong-jinzhen/xian`，`gate_order="lpc_honghua"`、`force>=120`、`furong_jinzhen>=80`、`min_gongxian=300`、`min_shen=30000`）
  4. `三环套月` → `sect_master_grant`（`rouyun-jian/tao`，`gate_order="lpc_honghua"`、`force>=180`、`dodge>=180` 等）
  5. `玄功无极劲` → `sect_master_grant`（`xuangong-quan/...`，`gate_order="lpc_honghua"`、`min_shen=50000`、`cost_gongxian=400`）

---

### 2.179 武当派 (Wudang Sect) — 谷虚道长 (Guxu Daozhang)

**师父**：谷虚道长
**位置**：武当山三清殿（`wudang.ucl` room `sanqingdian`）
**数据文件**：`data/world/wudang.ucl` (characters "wudang_guxu"，room `sanqingdian`)、`data/world/clone_lib.ucl` (模板库同 id)
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudang/guxu.c`

#### 加入条件 (`apprentice` 块)

- LPC `wudang/guxu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  随后仅一道门槛：`shen >= 0`（负侠义拒收）；
  满足后 `command("say 好吧，贫道就收下你了。即入武当门来，勿忘行善！")` + `command("recruit ...")` 收徒，**不改 class**。
  **UCL 位置说明**：`apprentice` 块位于 zone 文件 `data/world/wudang.ucl`（`room_characters` 实际加载源），字段为 `gate_order = "lpc_wudang"`、`recruit_profile = "guxu"`、`permit_recruit = true`、`min_shen = 0`；`clone_lib.ucl` 的角色模板不含该块（模板非加载源，不构成缺口）。

> 谷虚道长（`shen_type=1`，`combat_exp=500000`，age 40，class=taoist，gen 3，俞莲舟弟子，主管武当俗事）。`permit_recruit` + `shen>=0` 即可拜师，是武当七侠之外门槛最低的一位。UCL 无 `teach` 块，不开放 `teach_skills`。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不开放 `teach_skills`。

#### 谷虚道长 (wudang_guxu) 自身武功 (LPC `wudang/guxu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| wudang-xinfa (武当心法) | 120 |
| dodge (轻功) | 100 |
| tiyunzong (体云纵) | 100 |
| strike (掌法) | 120 |
| wudang-zhang (武当掌) | 120 |
| parry (招架) | 120 |
| sword (剑法) | 100 |
| wudang-jian (武当剑) | 100 |
| taoism (道学心法) | 120 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 100 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。

  1. `道德经` → 纯文本回答（UCL `inquiries` 为 `" inquire about me (unimplemented)"`，**未实现**）

---

### 2.180 武当派 (Wudang Sect) — 莫声谷 (Mo Shenggu)

**师父**：莫声谷
**位置**：武当山南岩峰（`wudang.ucl` room `nanyanfeng`）
**数据文件**：`data/world/wudang.ucl` (characters "wudang_mo"，room `nanyanfeng`)、`data/world/clone_lib.ucl` (模板库同 id)
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudang/mo.c`

#### 加入条件 (`apprentice` 块)

- LPC `wudang/mo.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：`shen >= 5000` → `wudang-xinfa >= 50` → `taoism >= 50`；
  满足后 `command("say 好吧，我就收下你了。")` + `command("say 希望你能好好用功，发扬我武当精神！")` + `command("recruit ...")`，并 `set("class", "taoist")`。
  UCL `apprentice` 块对齐：`gate_order = "lpc_wudang"`、`recruit_profile = "standard"`、`permit_recruit = true`、`min_shen = 5000`、`min_skills = { wudang_xinfa = 50, taoism = 50 }`、`class = "taoist"`。
  逐字文案保留源数据笔误：`taoism_deny` 作「一味的练武是不可取的**做**！」（较其它武当 NPC 多一「做」字）。
  **落位与门禁**：LPC `d/wudang/nanyanfeng.c`（南岩峰）`set("objects", ([ CLASS_D("wudang")+"/mo": 1 ]))`；ex `data/world/wudang.ucl` 的 `room_characters "nanyanfeng"` 已含 `{ id = characters.wudang_mo.id }`，同房间 `valid_leave` 已承载逐字门禁「莫声谷拦住你说：此处乃本派禁地，请止步。」（条件：非武当派 + 方向 `southdown` + 莫声谷在场）。

> 莫声谷（武当七侠之七，`shen_type=1`，`combat_exp=850000`，age 40，class=taoist，gen 2）。收徒门槛 shen>=5000、武当心法>=50、道学>=50，收徒后职业转 `taoist`。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 19 门（`gongxian` 多为 8，`literate` 为 5）：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| force (内功) | 180 | 8 |
| wudang_xinfa (武当心法) | 180 | 8 |
| taiji_shengong (太极神功) | 160 | 8 |
| dodge (轻功) | 180 | 8 |
| tiyunzong (体云纵) | 180 | 8 |
| unarmed (拳脚) | 160 | 8 |
| taiji_quan (太极拳) | 160 | 8 |
| strike (掌法) | 160 | 8 |
| zhenshan_zhang (震山掌) | 160 | 8 |
| hand (手法) | 160 | 8 |
| paiyun_shou (排云推手) | 160 | 8 |
| wudang_zhang (武当掌) | 160 | 8 |
| parry (招架) | 180 | 8 |
| sword (剑法) | 180 | 8 |
| wudang_jian (武当剑) | 180 | 8 |
| taiji_jian (太极剑) | 160 | 8 |
| taoism (道学心法) | 160 | 8 |
| literate (读书写字) | 150 | 5 |
| martial_cognize (武学修养) | 160 | 8 |

#### 莫声谷 (wudang_mo) 自身武功 (LPC `wudang/mo.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| wudang-xinfa (武当心法) | 180 |
| taiji-shengong (太极神功) | 160 |
| dodge (轻功) | 180 |
| tiyunzong (体云纵) | 180 |
| unarmed (拳脚) | 160 |
| taiji-quan (太极拳) | 160 |
| strike (掌法) | 160 |
| zhenshan-zhang (震山掌) | 160 |
| hand (手法) | 160 |
| paiyun-shou (排云推手) | 160 |
| wudang-zhang (武当掌) | 160 |
| parry (招架) | 180 |
| sword (剑法) | 180 |
| wudang-jian (武当剑) | 180 |
| taiji-jian (太极剑) | 160 |
| taoism (道学心法) | 160 |
| literate (读书写字) | 150 |
| martial-cognize (武学修养) | 160 |

#### 不可学习 (no_teach)

- `taiji-shengong (太极神功)` — 要想学习太极神功请向张真人请教。
- `taiji-jian (太极剑)` — 太极剑必须张真人亲传。
- `taiji-quan (太极拳)` — 太极拳必须张真人亲传。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。

  1. `太极初升` → `sect_master_grant`（`wudang-jian/sheng`、`force>=80`、`wudang_jian>=60`、`min_gongxian=80`、`min_shen=2000`、`min_max_neili=300`、`family="武当派"`）
  2. `隔山打牛` → `sect_master_grant`（`zhenshan-zhang/da`、`zhenshan_zhang>=40`、`min_gongxian=50`、`min_shen=6000`、`min_max_neili=200`、`family="武当派"`）

---

### 2.181 武当派 (Wudang Sect) — 张翠山 (Zhang Cuishan)

**师父**：张翠山
**位置**：武当山解剑岩（`wudang.ucl` room `jiejianyan`）
**数据文件**：`data/world/wudang.ucl` (characters "wudang_shan"，room `jiejianyan`)、`data/world/clone_lib.ucl` (模板库同 id)、`data/world/tulong.ucl` (characters "zhang"，少年张翠山，无 `apprentice`)
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudang/shan.c`

#### 加入条件 (`apprentice` 块)

- LPC `wudang/shan.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：`int >= 30`（「你的资质还没到铁划银钩的境界，收你也是白搭。」）→ `shen >= 8000` → `wudang-xinfa >= 70` → `taoism >= 70`；
  满足后 `command("say 好吧，我就收下你了。")` + `command("recruit ...")` 收徒（**不改 class**）。
  **UCL 位置说明**：`apprentice` 块位于 zone 文件 `data/world/wudang.ucl`，字段为 `gate_order = "lpc_wudang"`、`recruit_profile = "shan"`、`hard_min_int = 30`、`min_shen = 8000`、`min_skills = { wudang_xinfa = 70, taoism = 70 }`。**数据差异**：`wudang.ucl` 另写了 `class = "taoist"`，而 LPC `shan.c` 收徒后不 `set("class")` —— 属既有数据多余应用，已记录未擅改（避免影响既有存档职业）。

> 张翠山（武当五侠，`shen_type=1`，`combat_exp=1400000`，age 31，class 未设，gen 2）。收徒门槛 int>=30、shen>=8000、武当心法>=70、道学>=70，是武当七侠中**唯一带悟性（int）门槛**的一位。UCL 无 `teach` 块。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不开放 `teach_skills`。

#### 张翠山 (wudang_shan) 自身武功 (LPC `wudang/shan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| wudang-xinfa (武当心法) | 220 |
| taiji-shengong (太极神功) | 200 |
| dodge (轻功) | 220 |
| tiyunzong (体云纵) | 220 |
| unarmed (拳脚) | 200 |
| taiji-quan (太极拳) | 180 |
| strike (掌法) | 220 |
| yitian-zhang (倚天屠龙掌) | 220 |
| wudang-zhang (武当掌) | 200 |
| hand (手法) | 200 |
| paiyun-shou (排云推手) | 200 |
| parry (招架) | 200 |
| sword (剑法) | 220 |
| wudang-jian (武当剑) | 220 |
| taiji-jian (太极剑) | 200 |
| taoism (道学心法) | 200 |
| literate (读书写字) | 180 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- `taiji-shengong (太极神功)` — 要想学习太极神功请向张真人请教。
- `taiji-jian (太极剑)` — 太极剑必须张真人亲传。
- `taiji-quan (太极拳)` — 太极拳必须张真人亲传。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。

  1. `谁与争锋` → `sect_master_grant`（`yitian-zhang/zheng`、`yitian_zhang>=120`、`min_gongxian=200`、`min_shen=12000`、`min_max_neili=800`、`family="武当派"`）

---

### 2.182 武当派 (Wudang Sect) — 宋远桥 (Song Yuanqiao)

**师父**：宋远桥
**位置**：武当山三清殿（`wudang.ucl` room `sanqingdian`）
**数据文件**：`data/world/wudang.ucl` (characters "wudang_song"，room `sanqingdian`)、`data/world/clone_lib.ucl` (模板库同 id)
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudang/song.c`

#### 加入条件 (`apprentice` 块)

- LPC `wudang/song.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：`shen >= 25000` → `combat_exp >= 300000` → `wudang-xinfa >= 100` → `taoism >= 100`；
  满足后 `command("say 好吧，我就收下你了。希望你能全心修炼道家心法，领悟道家真髓！")` + `command("recruit ...")`，并 `set("class", "taoist")`。
  UCL `apprentice` 块对齐：`gate_order = "lpc_wudang"`、`permit_recruit = true`、`min_shen = 25000`、`min_exp = 300000`、`min_skills = { wudang_xinfa = 100, taoism = 100 }`、`class = "taoist"`。

> 宋远桥（武当首侠，`shen_type=1`，`combat_exp=2000000`，age 61，class=taoist，gen 2）。武当七侠中收徒门槛最高（shen>=25000、exp>=300000、武当心法>=100、道学>=100），收徒后职业转 `taoist`。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 19 门（`gongxian` 多为 4–5）：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| force (内功) | 260 | 5 |
| wudang_xinfa (武当心法) | 260 | 5 |
| taiji_shengong (太极神功) | 240 | 5 |
| dodge (轻功) | 240 | 4 |
| tiyunzong (体云纵) | 240 | 4 |
| unarmed (拳脚) | 240 | 4 |
| taiji_quan (太极拳) | 220 | 4 |
| strike (掌法) | 240 | 4 |
| wudang_zhang (武当掌) | 240 | 4 |
| parry (招架) | 240 | 4 |
| sword (剑法) | 260 | 5 |
| wudang_jian (武当剑) | 260 | 5 |
| shenmen_jian (神门刺) | 260 | 5 |
| taiji_jian (太极剑) | 240 | 4 |
| taoism (道学心法) | 240 | 4 |
| literate (读书写字) | 220 | 4 |
| martial_cognize (武学修养) | 240 | 4 |
| medical (医术) | 200 | 4 |
| wudang_yaoli (武当药理) | 200 | 4 |

#### 宋远桥 (wudang_song) 自身武功 (LPC `wudang/song.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| wudang-xinfa (武当心法) | 260 |
| taiji-shengong (太极神功) | 240 |
| dodge (轻功) | 240 |
| tiyunzong (体云纵) | 240 |
| unarmed (拳脚) | 240 |
| taiji-quan (太极拳) | 220 |
| strike (掌法) | 240 |
| wudang-zhang (武当掌) | 240 |
| zhenshan-zhang (震山掌) | 240 |
| hand (手法) | 240 |
| paiyun-shou (排云推手) | 240 |
| parry (招架) | 240 |
| sword (剑法) | 260 |
| wudang-jian (武当剑) | 260 |
| shenmen-jian (神门刺) | 260 |
| taiji-jian (太极剑) | 240 |
| taoism (道学心法) | 240 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 240 |
| medical (医术) | 200 |
| wudang-yaoli (武当药理) | 200 |

#### 不可学习 (no_teach)

- `taiji-shengong (太极神功)` — 要想学习太极神功请向张真人请教。
- `taiji-jian (太极剑)` — 太极剑必须张真人亲传。
- `taiji-quan (太极拳)` — 太极拳必须张真人亲传。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。

  1. `武当药理` → `give_item`（`clone_lib:wudang`，`unique=true`、`singleton=true`、`owner_check`、`family="武当派"`、`min_shen=10000`、`wudang_yaoli>=50`）
  2. `太极十三式` → `give_item`（`clone_lib:force_book`，`count=book_count`（仅 1 部）、`family="武当派"`）
  3. `神门刺` → `sect_master_grant`（`shenmen-jian/ci`、`force>=160`、`shenmen_jian>=120`、`min_gongxian=200`、`min_shen=30000`、`family="武当派"`）

---

### 2.183 武当派 (Wudang Sect) — 张松溪 (Zhang Songxi)

**师父**：张松溪
**位置**：武当山东厢走廊（`wudang.ucl` room `donglang1`）
**数据文件**：`data/world/wudang.ucl` (characters "wudang_xi"，room `donglang1`)、`data/world/clone_lib.ucl` (模板库同 id)
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudang/xi.c`

#### 加入条件 (`apprentice` 块)

- LPC `wudang/xi.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：`shen >= 8000` → `wudang-xinfa >= 60` → `taoism >= 60`；
  满足后 `command("say 好吧，我就收下你了。")` + `command("say 希望你能好好用功，消灭邪魔外道！")` + `command("recruit ...")`，并 `set("class", "taoist")`。
  **UCL 位置说明**：`apprentice` 块位于 zone 文件 `data/world/wudang.ucl`，字段为 `gate_order = "lpc_wudang"`、`recruit_profile = "standard"`、`min_shen = 8000`、`min_skills = { wudang_xinfa = 60, taoism = 60 }`、`class = "taoist"`。

> 张松溪（武当四侠，`shen_type=1`，`combat_exp=1400000`，age 40，class=taoist，gen 2）。收徒门槛 shen>=8000、武当心法>=60、道学>=60，收徒后职业转 `taoist`。UCL 无 `teach` 块。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不开放 `teach_skills`。

#### 张松溪 (wudang_xi) 自身武功 (LPC `wudang/xi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| wudang-xinfa (武当心法) | 220 |
| taiji-shengong (太极神功) | 200 |
| dodge (轻功) | 220 |
| tiyunzong (体云纵) | 220 |
| unarmed (拳脚) | 200 |
| taiji-quan (太极拳) | 180 |
| strike (掌法) | 200 |
| wudang-zhang (武当掌) | 200 |
| hand (手法) | 200 |
| paiyun-shou (排云推手) | 200 |
| parry (招架) | 200 |
| sword (剑法) | 200 |
| wudang-jian (武当剑) | 200 |
| blade (刀法) | 220 |
| xuanxu-dao (玄虚刀法) | 220 |
| taiji-jian (太极剑) | 180 |
| taoism (道学心法) | 220 |
| literate (读书写字) | 160 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- `taiji-shengong (太极神功)` — 要想学习太极神功请向张真人请教。
- `taiji-jian (太极剑)` — 太极剑必须张真人亲传。
- `taiji-quan (太极拳)` — 太极拳必须张真人亲传。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。

  1. `乱环诀` → `sect_master_grant`（`xuanxu-dao/huan`、`xuanxu_dao>=100`、`min_gongxian=150`、`min_shen=10000`、`family="武当派"`）

---

### 2.184 武当派 (Wudang Sect) — 俞岱岩 (Yu Daiyan)

**师父**：俞岱岩
**位置**：武当山南岩宫高台（`wudang.ucl` room `gaotai`）
**数据文件**：`data/world/wudang.ucl` (characters "wudang_yan"，room `gaotai`)、`data/world/clone_lib.ucl` (模板库同 id)
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudang/yan.c`

#### 加入条件 (`apprentice` 块)

- LPC `wudang/yan.c` 自定义 `attempt_apprentice(object me)`（**形参名为 `me`，非 `ob`**，故 `tools/master_skills_raw.json` 误记为 `attempt_apprentice: null`；LPC 与 UCL 实际均有完整门控）；
  **先调用 `permit_recruit(me)`**，失败即返回；
  门序：`wudang-xinfa >= 30`（此段文案用「太极神功」而非「武当心法」）→ `shen >= 10000` → `wudang-xinfa >= 70` → `taoism >= 70`；
  满足后 `command("say 好吧，我就收下你了。")` + `command("recruit ...")` 收徒（**不改 class**）。
  UCL `apprentice` 块对齐：`gate_order = "lpc_wudang"`、`recruit_profile = "yan"`、`permit_recruit = true`、`min_shen = 10000`、`pre_min_skills = { wudang_xinfa = 30 }`、`min_skills = { wudang_xinfa = 70, taoism = 70 }`、`class = "taoist"`、`pre_xinfa_deny` 单独保留「太极神功」文案。

> 俞岱岩（武当三侠，`shen_type=1`，`combat_exp=1500000`，age 43，class 未设，gen 2）。门控为**两段式武当心法**：先 `>=30`（太极神功文案），再 `>=70`；另有 shen>=10000、道学>=70。UCL `recruit_profile = "yan"` 专为此两段式门序而设。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 共 18 门（`gongxian` 多为 8，`literate` 为 5）：

| 武功 | 上限 (max) | 贡献 (gongxian) |
|------|-----------|-----------------|
| force (内功) | 240 | 8 |
| wudang_xinfa (武当心法) | 240 | 8 |
| taiji_shengong (太极神功) | 220 | 8 |
| dodge (轻功) | 240 | 8 |
| tiyunzong (体云纵) | 240 | 8 |
| unarmed (拳脚) | 240 | 8 |
| taiji_quan (太极拳) | 220 | 8 |
| strike (掌法) | 240 | 8 |
| wudang_zhang (武当掌) | 240 | 8 |
| hand (手法) | 240 | 8 |
| paiyun_shou (排云推手) | 240 | 8 |
| parry (招架) | 240 | 8 |
| sword (剑法) | 240 | 8 |
| wudang_jian (武当剑) | 240 | 8 |
| taiji_jian (太极剑) | 240 | 8 |
| taoism (道学心法) | 220 | 8 |
| literate (读书写字) | 200 | 5 |
| martial_cognize (武学修养) | 200 | 8 |

#### 俞岱岩 (wudang_yan) 自身武功 (LPC `wudang/yan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 240 |
| wudang-xinfa (武当心法) | 240 |
| taiji-shengong (太极神功) | 220 |
| dodge (轻功) | 240 |
| tiyunzong (体云纵) | 240 |
| unarmed (拳脚) | 240 |
| taiji-quan (太极拳) | 220 |
| strike (掌法) | 240 |
| wudang-zhang (武当掌) | 240 |
| hand (手法) | 240 |
| paiyun-shou (排云推手) | 240 |
| parry (招架) | 240 |
| sword (剑法) | 240 |
| wudang-jian (武当剑) | 240 |
| taiji-jian (太极剑) | 240 |
| taoism (道学心法) | 220 |
| literate (读书写字) | 200 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- `taiji-shengong (太极神功)` — 要想学习太极神功请向张真人请教。
- `taiji-jian (太极剑)` — 太极剑必须张真人亲传。
- `taiji-quan (太极拳)` — 太极拳必须张真人亲传。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。

- 无 `inquiry` 绝招授予，无特殊问询。

---

### 2.185 武当派 (Wudang Sect) — 殷梨亭 (Yin Liting)

**师父**：殷梨亭
**位置**：武当山操练房（`wudang.ucl` room `caolianfang`）
**数据文件**：`data/world/wudang.ucl` (characters "wudang_yin"，room `caolianfang`)、`data/world/clone_lib.ucl` (模板库同 id)
**LPC 源码**：`/c/files/git/mud/kungfu/class/wudang/yin.c`

#### 加入条件 (`apprentice` 块)

- LPC `wudang/yin.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  门序：`shen >= 8000` → `wudang-xinfa >= 70` → `taoism >= 70`；
  满足后 `command("say 好吧，我就收下你了。")` + `command("say 希望你能好好用功，消灭邪魔外道！")` + `command("recruit ...")`，并 `set("class", "taoist")`。
  **UCL 位置说明**：`apprentice` 块位于 zone 文件 `data/world/wudang.ucl`，字段为 `gate_order = "lpc_wudang"`、`recruit_profile = "standard"`、`min_shen = 8000`、`min_skills = { wudang_xinfa = 70, taoism = 70 }`、`class = "taoist"`。

> 殷梨亭（武当六侠，`shen_type=1`，`combat_exp=1000000`，age 30，class=taoist，gen 2）。收徒门槛 shen>=8000、武当心法>=70、道学>=70，收徒后职业转 `taoist`。UCL 无 `teach` 块。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不开放 `teach_skills`。

#### 殷梨亭 (wudang_yin) 自身武功 (LPC `wudang/yin.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| wudang-xinfa (武当心法) | 180 |
| taiji-shengong (太极神功) | 160 |
| dodge (轻功) | 180 |
| tiyunzong (体云纵) | 180 |
| unarmed (拳脚) | 180 |
| taiji-quan (太极拳) | 160 |
| strike (掌法) | 180 |
| wudang-zhang (武当掌) | 180 |
| hand (手法) | 180 |
| paiyun-shou (排云推手) | 180 |
| parry (招架) | 180 |
| sword (剑法) | 180 |
| wudang-jian (武当剑) | 180 |
| raozhi-roujian (绕指柔剑) | 180 |
| taiji-jian (太极剑) | 180 |
| taoism (道学心法) | 180 |
| literate (读书写字) | 160 |
| martial-cognize (武学修养) | 180 |

#### 不可学习 (no_teach)

- `taiji-shengong (太极神功)` — 要想学习太极神功请向张真人请教。
- `taiji-jian (太极剑)` — 太极剑必须张真人亲传。
- `taiji-quan (太极拳)` — 太极拳必须张真人亲传。

#### 绝招授予 / `inquiry`

- `teach_pfm` 为 []，绝招均走 UCL `inquiries`（`sect_master_grant`）或 LPC `ask_*`。

  1. `柔月穿空` → `sect_master_grant`（`raozhi-roujian/chuankong`、`force>=150`、`raozhi_roujian>=100`、`min_gongxian=250`、`min_shen=15000`、`family="武当派"`）

---
