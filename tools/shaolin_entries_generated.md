### 2.44 少林派 (Shaolin Sect) — 达摩老祖

**师父**：达摩老祖 (Da Mo)
**位置**：达摩院（dmyuan，room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "shaolin_da_mo")
**LPC 源码**：`/c/files/git/mud/kungfu/class/shaolin/da-mo.c`

#### 加入条件 (`apprentice` 块)

- LPC `da-mo.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`ob` 门派为「少林派」、`class="bonze"`（出家人，俗家弟子不可在寺内学艺）、辈分 `generation==36`（玄辈）、`int>=35`、`WPK<=3`；
  基本功门槛：`buddhism>=180`、`dodge>=180`、`force>=180`、`parry>=180`，`combat_exp>=1000000`；
  满足后改法名 `渡`+`name[1..1]`，`NAME_D` 映射后 `command("recruit ...")`。

> LPC `da-mo.c:160-255`。达摩只收玄辈(gen=36)出家弟子；澄辈(gen=37)及以下需先拜玄辈长老，方有机会拜达摩。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块：LPC `da-mo.c` 不开放 `teach_skills` 教学表，玩家只能向其学习自身已有武功（见下表），绝招另走 `ask_*`/`accept_ask` 管道。

#### 达摩老祖 (shaolin_da_mo) 自身武功 (LPC `da-mo.c:48-111`)

| 武功 | 等级 |
|------|------|
| buddhism (佛学) | 600 |
| literate (读书写字) | 350 |
| sanscrit (梵文) | 300 |
| medical (医术) | 300 |
| jingluo-xue (经络学) | 300 |
| unarmed (拳脚) | 320 |
| blade (刀法) | 320 |
| claw (爪法) | 320 |
| club (基本棍法) | 320 |
| cuff (拳法) | 320 |
| dodge (轻功) | 320 |
| finger (指法) | 320 |
| force (内功) | 400 |
| hand (手法) | 320 |
| parry (招架) | 320 |
| staff (杖法) | 320 |
| strike (掌法) | 320 |
| sword (剑法) | 320 |
| whip (鞭法) | 320 |
| shaolin-yishu (少林异术) | 300 |
| banruo-zhang (般若掌) | 320 |
| cibei-dao (慈悲刀) | 320 |
| damo-jian (达摩剑) | 320 |
| fengyun-shou (风云手) | 320 |
| fumo-jian (伏魔剑) | 320 |
| hunyuan-yiqi (混元一气功) | 320 |
| shaolin-xinfa (少林心法) | 320 |
| jingang-quan (大金刚拳) | 320 |
| longzhua-gong (龙爪功) | 320 |
| luohan-quan (罗汉拳) | 320 |
| nianhua-zhi (拈花指) | 320 |
| pudu-zhang (普渡杖) | 320 |
| weituo-chu (韦陀杵) | 320 |
| qianye-shou (千叶掌) | 320 |
| sanhua-zhang (散花掌) | 320 |
| riyue-bian (日月鞭法) | 320 |
| shaolin-shenfa (少林身法) | 320 |
| weituo-gun (韦陀棍) | 320 |
| wuchang-zhang (无常杖) | 320 |
| xiuluo-dao (修罗刀) | 320 |
| yingzhua-gong (鹰爪功) | 320 |
| yijinjing (易筋经神功) | 400 |
| yizhi-chan (一指禅) | 320 |
| zui-gun (少林醉棍) | 320 |
| jiasha-fumogong (袈裟伏魔功) | 320 |
| xumishan-zhang (须弥山掌) | 320 |
| dacidabei-shou (大慈大悲手) | 320 |
| yintuoluo-zhua (阎罗钩爪) | 280 |
| jimie-zhua (寂灭爪) | 280 |
| ranmu-daofa (燃木刀法) | 290 |
| longxing-jian (龙形剑法) | 290 |
| qujing-gunfa (取经棍法) | 290 |
| qixing-gun (七星罗刹棍) | 290 |
| shenfeng-bian (神风鞭法) | 280 |
| qingyun-bian (青云鞭法) | 300 |
| yiwei-dujiang (一苇渡江) | 300 |

#### 不可学习 (no_teach)

- `shaolin-jiuyang (少林九阳功)`（“还是安心学习少林基础功夫吧。」）。源码中 `yijinjing`、`luohan-fumogong` 两行被 `//` 注释，**不生效**，与文档 §2.33 渡厄条目的三项屏蔽不一致，已列为对齐待查项。

#### 绝招授予 (`accept_ask` / `MASTER_D->teach_pfm`)

| 绝招 | perform_id | skill | min_levels | min_shen | min_gongxian | cost_gongxian | gate_order |
|------|------------|-------|------------|----------|--------------|---------------|------------|
| 即世即空 | can_perform/weituo-chu/jishi | weituo-chu | weituo-chu=120 | 5000 | 300 | 500 | — |
| 金龙疾空 | can_perform/longxing-jian/kong | longxing-jian | longxing-jian=160 | 10000 | 600 | 1500 | — |
| 火麒蚀月 | can_perform/ranmu-daofa/huo | ranmu-daofa | ranmu-daofa=180 | 50000 | 2500 | 3000 | — |
| 震雷乾坤 | can_perform/qujing-gunfa/zhen | qujing-gunfa | qujing-gunfa=200 | 50000 | 2000 | 3000 | — |
| 大金刚神通 | can_perform/jingang-quan/jingang | jingang-quan | jingang-quan=100 | 10000 | 200 | 500 | — |
| 易筋通脉 | can_perform/yijinjing/tong | yijinjing | yijinjing=100 | 10000 | 500 | 1000 | — |

#### 杂项问询 (`inquiry`)

- `达摩清心剑` / `清心剑` → `ask_qingxin()`：同门弟子、师徒关系、shen>=120000、`damo-jian>=200`（“达摩乱气剑”；**函数名与招名交叉**；UCL `perform_id=damo-jian/qingxin`）
- `达摩乱气剑` / `乱气剑` → `ask_luan()`：同条件 → 设置 `can_perform/damo-jian/qingxin`（“达摩清心剑」；函数名与招名交叉）。
- `达摩伤神剑` / `伤神剑` → `ask_shang()`：同条件 → `can_perform/damo-jian/shang`。
- `达摩折元剑` / `折元剑` → `ask_zhe()`：同条件 → `can_perform/damo-jian/zhe`。

> 六门绝招的 `min_shen=120000~50000`、`gongxian=200~2500`、`neili=500~3000` 与 `shen=5000~50000` 分布于 `da-mo.c:398-473` `accept_ask`。UCL `inquiries` 中 `乱气剑`/`清心剑` 两键的 `perform_id` 与教出招名相反（qingxin 键教「乱气剑」、luan 键教「清心剑」），与 LPC 函数同名交叉，建议 ex 端统一后再落地 UCL。

---

### 2.45 少林派 (Shaolin Sect) — 渡元禅师、渡劫、渡难

**师父**：渡元禅师 (Du Yuan)、渡劫 (Du Jie)、渡难 (Du Nan)
**位置**：金刚伏魔圈（fumoquan，room ID 待 clone_lib.ucl 与 room 文件核对；三人 `ask_me` 均以 `query_temp("valid_in_fumoquan")` 为前置门槛）
**数据文件**：`data/world/clone_lib.ucl` (characters "shaolin_du_yuan" / "shaolin_du_jie" / "shaolin_du_nan")
**LPC 源码**：`/c/files/git/mud/kungfu/class/shaolin/du-yuan.c`、`du-jie.c`、`du-nan.c`

#### 加入条件 (`apprentice` 块)

- 三位均**无自定义 `attempt_apprentice`**，走 `F_MASTER` 默认 `permit_recruit`；`du-jie.c`/`du-nan.c` 另有 `assign_apprentice("弟子", 0)`。
  `du-yuan.c`/`du-jie.c`/`du-nan.c` `create_family("少林派", 35, "长老")`，gen=35 长老。

#### 可学习武功 (`teach_skills`)

- 三位均无 `teach` 块，仅自身 `set_skill` 武功（见下表）。

#### 渡元禅师 (shaolin_du_yuan) 自身武功 (LPC `du-yuan.c:35-56`)

| 武功 | 等级 |
|------|------|
| force (内功) | 280 |
| sword (剑法) | 280 |
| parry (招架) | 280 |
| dodge (轻功) | 280 |
| unarmed (拳脚) | 280 |
| strike (掌法) | 260 |
| claw (爪法) | 260 |
| hand (手法) | 260 |
| pixie-jian (辟邪剑法) | 280 |
| yijinjing (易筋经神功) | 280 |
| shaolin-xinfa (少林心法) | 260 |
| damo-jian (达摩剑) | 260 |
| fumo-jian (伏魔剑) | 260 |
| shaolin-shenfa (少林身法) | 260 |
| xumishan-zhang (须弥山掌) | 260 |
| longzhua-gong (龙爪功) | 260 |
| qianye-shou (千叶掌) | 260 |
| literate (读书写字) | 260 |
| buddhism (佛学) | 300 |
| martial-cognize (武学修养) | 260 |
| medical (医术) | 240 |
| shaolin-yishu (少林异术) | 240 |

#### 渡劫 (shaolin_du_jie) 自身武功 (LPC `du-jie.c:40-80`)

| 武功 | 等级 |
|------|------|
| force (内功) | 340 |
| shaolin-jiuyang (少林九阳功) | 340 |
| hunyuan-yiqi (混元一气功) | 340 |
| luohan-fumogong (罗汉伏魔神功) | 320 |
| shaolin-xinfa (少林心法) | 320 |
| ruying-suixingtui (如影随行腿) | 320 |
| dodge (轻功) | 320 |
| shaolin-shenfa (少林身法) | 320 |
| whip (鞭法) | 340 |
| riyue-bian (日月鞭法) | 340 |
| parry (招架) | 340 |
| finger (指法) | 320 |
| nianhua-zhi (拈花指) | 320 |
| strike (掌法) | 320 |
| sanhua-zhang (散花掌) | 320 |
| medical (医术) | 280 |
| shaolin-yishu (少林异术) | 280 |
| buddhism (佛学) | 400 |
| literate (读书写字) | 300 |
| martial-cognize (武学修养) | 340 |
| unarmed (拳脚) | 320 |
| jiasha-fumogong (袈裟伏魔功) | 320 |
| claw (爪法) | 320 |
| strike (掌法) | 320 |
| hand (手法) | 320 |
| sword (剑法) | 320 |
| xumishan-zhang (须弥山掌) | 320 |
| dacidabei-shou (大慈大悲手) | 320 |
| yintuoluo-zhua (阎罗钩爪) | 280 |
| blade (刀法) | 320 |
| ranmu-daofa (燃木刀法) | 290 |
| longxing-jian (龙形剑法) | 290 |
| club (基本棍法) | 290 |
| qujing-gunfa (取经棍法) | 290 |
| qixing-gun (七星罗刹棍) | 290 |
| shenfeng-bian (神风鞭法) | 280 |
| qingyun-bian (青云鞭法) | 300 |
| yiwei-dujiang (一苇渡江) | 300 |

#### 渡难 (shaolin_du_nan) 自身武功 (LPC `du-nan.c:40-80`)

| 武功 | 等级 |
|------|------|
| force (内功) | 340 |
| hunyuan-yiqi (混元一气功) | 340 |
| shaolin-jiuyang (少林九阳功) | 340 |
| luohan-fumogong (罗汉伏魔神功) | 320 |
| shaolin-xinfa (少林心法) | 320 |
| ruying-suixingtui (如影随行腿) | 320 |
| dodge (轻功) | 320 |
| shaolin-shenfa (少林身法) | 320 |
| whip (鞭法) | 340 |
| riyue-bian (日月鞭法) | 340 |
| parry (招架) | 340 |
| finger (指法) | 320 |
| nianhua-zhi (拈花指) | 320 |
| strike (掌法) | 320 |
| sanhua-zhang (散花掌) | 320 |
| medical (医术) | 280 |
| shaolin-yishu (少林异术) | 280 |
| buddhism (佛学) | 400 |
| literate (读书写字) | 300 |
| martial-cognize (武学修养) | 340 |
| unarmed (拳脚) | 320 |
| jiasha-fumogong (袈裟伏魔功) | 320 |
| claw (爪法) | 320 |
| strike (掌法) | 320 |
| hand (手法) | 320 |
| sword (剑法) | 320 |
| xumishan-zhang (须弥山掌) | 320 |
| dacidabei-shou (大慈大悲手) | 320 |
| yintuoluo-zhua (阎罗钩爪) | 280 |
| blade (刀法) | 320 |
| ranmu-daofa (燃木刀法) | 290 |
| longxing-jian (龙形剑法) | 290 |
| club (基本棍法) | 290 |
| qujing-gunfa (取经棍法) | 290 |
| qixing-gun (七星罗刹棍) | 290 |
| shenfeng-bian (神风鞭法) | 280 |
| qingyun-bian (青云鞭法) | 300 |
| yiwei-dujiang (一苇渡江) | 300 |

#### 不可学习 (no_teach)

- 渡元：无 `no_teach`。
- 渡劫、渡难：`shaolin-jiuyang`（“还是安心学习少林基础功夫吧。」；源码中 `yijinjing`、`luohan-fumogong` 被注释，不生效）。

#### 绝招授予 / 杂项问询 (`inquiry` `ask_me`)

- 渡元：`辟邪剑法`、`葵花宝典` 问询均触发 `ask_me()`，**无任何门槛直接 `kill_ob(this_player())` 反杀**（文案「你怎么知道？今日要怪就只能怪你多嘴了！」），不授武功；其身上携带 `/clone/lonely/book/kuihua2`（葵花宝典）。
- 渡劫：`锦襕袈裟` 问询 → `ask_me()`：先验 `valid_in_fumoquan==1`，无则 `kill_ob`；再验 `combat_exp>=1000000`；若条件满足，给予 `/clone/lonely/jinlan`（锦襕袈裟）物品，并处理若该物品已在他人处/玩家身上的情况。
- 渡难：`神草结` 问询 → `ask_me()`：结构与渡劫相同，给予 `/clone/lonely/caojie`（神草结）物品。

> `du-jie.c:150-210` / `du-nan.c:145-198` 为同一模板；`ask_me` 以 `give` 物品而非 `can_perform` 授招，ex 端应建 `kind="give_item"` 管道而非 `sect_master_grant`。

---

### 2.46 少林派 (Shaolin Sect) — 玄寂大师、玄苦大师、玄难大师、玄痛大师

**师父**：玄寂大师 (Xuan Ji)、玄苦大师 (Xuan Ku)、玄难大师 (Xuan Nan)、玄痛大师 (Xuan Tong)
**位置**：少林派内部场景（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "shaolin_xuan_ji" / "shaolin_xuan_ku" / "shaolin_xuan_nan" / "shaolin_xuan_tong")
**LPC 源码**：`/c/files/git/mud/kungfu/class/shaolin/xuan-ji.c`、`xuan-ku.c`、`xuan-nan.c`、`xuan-tong.c`

#### 加入条件 (`apprentice` 块)

- 四位均**无自定义 `attempt_apprentice`**，走 `F_MASTER` 默认 `permit_recruit`；`create_family("少林派", 36, "弟子")`，gen=36 玄辈。

#### 可学习武功 (`teach_skills`)

- 四位均无 `teach` 块，仅自身 `set_skill` 武功（见下表）。

#### 玄寂大师 (shaolin_xuan_ji) 自身武功 (LPC `shaolin/xuan-ji.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| hunyuan-yiqi (混元一气功) | 160 |
| strike (掌法) | 160 |
| yipai-liangsan (一拍两散) | 160 |
| shaolin-xinfa (少林心法) | 150 |
| dodge (轻功) | 150 |
| shaolin-shenfa (少林身法) | 150 |
| parry (招架) | 150 |
| claw (爪法) | 150 |
| longzhua-gong (龙爪功) | 160 |
| yipai-liangsan (一拍两散) | 160 |
| buddhism (佛学) | 180 |
| literate (读书写字) | 180 |
| medical (医术) | 180 |
| shaolin-yishu (少林异术) | 180 |

#### 玄苦大师 (shaolin_xuan_ku) 自身武功 (LPC `shaolin/xuan-ku.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| hunyuan-yiqi (混元一气功) | 180 |
| shaolin-xinfa (少林心法) | 180 |
| dodge (轻功) | 180 |
| shaolin-shenfa (少林身法) | 180 |
| parry (招架) | 180 |
| cuff (拳法) | 180 |
| staff (杖法) | 180 |
| blade (刀法) | 180 |
| sword (剑法) | 180 |
| luohan-quan (罗汉拳) | 180 |
| weituo-gun (韦陀棍) | 180 |
| xiuluo-dao (修罗刀) | 180 |
| fumo-jian (伏魔剑) | 180 |
| buddhism (佛学) | 200 |
| literate (读书写字) | 200 |
| medical (医术) | 200 |
| shaolin-yishu (少林异术) | 200 |
| hongye-daofa (红叶刀法) | 180 |
| jiechen-dao (戒尘刀法) | 180 |
| huilong-zhang (回龙杖法) | 180 |
| weituo-chu (韦陀杵) | 180 |
| qingliang-jian (清凉剑法) | 180 |
| luohan-jian (罗汉剑法) | 180 |
| club (基本棍法) | 180 |
| yecha-gun (夜叉棍法) | 180 |
| luohan-gun (十八罗汉棍) | 180 |
| zui-gun (少林醉棍) | 180 |
| whip (鞭法) | 180 |
| dacheng-fosuo (大乘佛索) | 180 |
| qingyun-bian (青云鞭法) | 180 |
| leiming-bian (雷鸣鞭法) | 180 |
| liuhe-bian (六合鞭法) | 180 |

#### 玄难大师 (shaolin_xuan_nan) 自身武功 (LPC `shaolin/xuan-nan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 125 |
| hunyuan-yiqi (混元一气功) | 125 |
| shaolin-xinfa (少林心法) | 125 |
| dodge (轻功) | 125 |
| shaolin-shenfa (少林身法) | 125 |
| parry (招架) | 125 |
| cuff (拳法) | 125 |
| club (基本棍法) | 125 |
| finger (指法) | 125 |
| strike (掌法) | 125 |
| jingang-quan (大金刚拳) | 125 |
| wuchang-zhang (无常杖) | 125 |
| yizhi-chan (一指禅) | 125 |
| banruo-zhang (般若掌) | 125 |
| buddhism (佛学) | 180 |
| literate (读书写字) | 180 |
| medical (医术) | 180 |
| shaolin-yishu (少林异术) | 180 |

#### 玄痛大师 (shaolin_xuan_tong) 自身武功 (LPC `shaolin/xuan-tong.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 140 |
| hunyuan-yiqi (混元一气功) | 140 |
| shaolin-xinfa (少林心法) | 140 |
| dodge (轻功) | 140 |
| shaolin-shenfa (少林身法) | 140 |
| parry (招架) | 140 |
| hand (手法) | 140 |
| claw (爪法) | 140 |
| club (基本棍法) | 140 |
| staff (杖法) | 140 |
| zui-gun (少林醉棍) | 140 |
| pudu-zhang (普渡杖) | 140 |
| qianye-shou (千叶掌) | 140 |
| yingzhua-gong (鹰爪功) | 140 |
| buddhism (佛学) | 180 |
| literate (读书写字) | 180 |
| medical (医术) | 180 |
| shaolin-yishu (少林异术) | 180 |

#### 不可学习 (no_teach)

- 四位均无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry`)

- 玄寂大师：`十八罗汉阵`、`罗汉大阵` 问询 → `ask_me`（`xuan-ji.c` 中**未找到 `ask_*` 函数定义**，可能为继承或缺失，ex 端对齐时需确认是否落地）。
- 玄难大师：`十八罗汉阵`、`罗汉大阵` 问询 → `ask_me`（同上，实现待核）。
- 玄苦大师、玄痛大师：无特殊问询。

> `shaolin/xuan-ji.c` 文件头注释写的是 `// Npc: /kungfu/class/shaolin/xuan-tong.c`，与实际文件名 `xuan-ji.c` 及内容（定义 玄寂大师）不符，已列为文件命名异常，不影响功能抽取。

---

### 2.47 少林派 (Shaolin Sect) — 慧合尊者、慧洁尊者、慧空尊者、慧名尊者、慧如尊者、慧色尊者、慧修尊者、慧虚尊者、慧真尊者

**师父**：慧合尊者 (Hui He)、慧洁尊者 (Hui Jie)、慧空尊者 (Hui Kong)、慧名尊者 (Hui Ming)、慧如尊者 (Hui Ru)、慧色尊者 (Hui Se)、慧修尊者 (Hui Xiu)、慧虚尊者 (Hui Xu)、慧真尊者 (Hui Zhen)
**位置**：少林派内部场景（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "shaolin_hui_he" … "shaolin_hui_zhen")
**LPC 源码**：`/c/files/git/mud/kungfu/class/shaolin/hui-*.c`

#### 加入条件 (`apprentice` 块)

- 九位均**无自定义 `attempt_apprentice`**，走 `F_MASTER` 默认 `permit_recruit`；`create_family("少林派", 38, "弟子")`，gen=38 慧辈。

#### 可学习武功 (`teach_skills`)

- 九位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，按 gen=38 等级分层，约 10-14 级）。

#### 慧合尊者 (shaolin_hui-he) 自身武功 (LPC `shaolin/hui-he.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 70 |
| hunyuan-yiqi (混元一气功) | 70 |
| shaolin-xinfa (少林心法) | 70 |
| dodge (轻功) | 70 |
| shaolin-shenfa (少林身法) | 70 |
| finger (指法) | 68 |
| nianhua-zhi (拈花指) | 68 |
| parry (招架) | 70 |
| sword (剑法) | 80 |
| damo-jian (达摩剑) | 80 |
| buddhism (佛学) | 70 |
| literate (读书写字) | 70 |

#### 慧洁尊者 (shaolin_hui-jie) 自身武功 (LPC `shaolin/hui-jie.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 70 |
| hunyuan-yiqi (混元一气功) | 70 |
| shaolin-xinfa (少林心法) | 70 |
| dodge (轻功) | 70 |
| shaolin-shenfa (少林身法) | 70 |
| blade (刀法) | 75 |
| cibei-dao (慈悲刀) | 75 |
| club (基本棍法) | 77 |
| weituo-gun (韦陀棍) | 77 |
| parry (招架) | 70 |
| buddhism (佛学) | 70 |
| literate (读书写字) | 70 |

#### 慧空尊者 (shaolin_hui-kong) 自身武功 (LPC `shaolin/hui-kong.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 70 |
| hunyuan-yiqi (混元一气功) | 70 |
| shaolin-xinfa (少林心法) | 70 |
| dodge (轻功) | 70 |
| shaolin-shenfa (少林身法) | 70 |
| staff (杖法) | 70 |
| wuchang-zhang (无常杖) | 70 |
| parry (招架) | 70 |
| buddhism (佛学) | 70 |
| literate (读书写字) | 70 |

#### 慧名尊者 (shaolin_hui-ming) 自身武功 (LPC `shaolin/hui-ming.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 70 |
| hunyuan-yiqi (混元一气功) | 70 |
| shaolin-xinfa (少林心法) | 70 |
| dodge (轻功) | 70 |
| shaolin-shenfa (少林身法) | 70 |
| strike (掌法) | 74 |
| banruo-zhang (般若掌) | 74 |
| claw (爪法) | 70 |
| yingzhua-gong (鹰爪功) | 70 |
| parry (招架) | 70 |
| buddhism (佛学) | 70 |
| literate (读书写字) | 70 |

#### 慧如尊者 (shaolin_hui-ru) 自身武功 (LPC `shaolin/hui-ru.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 70 |
| hunyuan-yiqi (混元一气功) | 70 |
| shaolin-xinfa (少林心法) | 70 |
| dodge (轻功) | 70 |
| shaolin-shenfa (少林身法) | 70 |
| sword (剑法) | 70 |
| fumo-jian (伏魔剑) | 70 |
| parry (招架) | 70 |
| buddhism (佛学) | 70 |
| literate (读书写字) | 70 |

#### 慧色尊者 (shaolin_hui-se) 自身武功 (LPC `shaolin/hui-se.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 70 |
| hunyuan-yiqi (混元一气功) | 70 |
| shaolin-xinfa (少林心法) | 70 |
| dodge (轻功) | 70 |
| shaolin-shenfa (少林身法) | 70 |
| claw (爪法) | 74 |
| longzhua-gong (龙爪功) | 74 |
| strike (掌法) | 70 |
| sanhua-zhang (散花掌) | 70 |
| parry (招架) | 70 |
| buddhism (佛学) | 70 |
| literate (读书写字) | 70 |

#### 慧修尊者 (shaolin_hui-xiu) 自身武功 (LPC `shaolin/hui-xiu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 70 |
| hunyuan-yiqi (混元一气功) | 70 |
| shaolin-xinfa (少林心法) | 70 |
| dodge (轻功) | 70 |
| shaolin-shenfa (少林身法) | 70 |
| cuff (拳法) | 75 |
| jingang-quan (大金刚拳) | 75 |
| staff (杖法) | 76 |
| pudu-zhang (普渡杖) | 76 |
| parry (招架) | 70 |
| buddhism (佛学) | 70 |
| literate (读书写字) | 70 |

#### 慧虚尊者 (shaolin_hui-xu) 自身武功 (LPC `shaolin/hui-xu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 70 |
| hunyuan-yiqi (混元一气功) | 70 |
| shaolin-xinfa (少林心法) | 70 |
| dodge (轻功) | 70 |
| shaolin-shenfa (少林身法) | 70 |
| hand (手法) | 69 |
| fengyun-shou (风云手) | 69 |
| club (基本棍法) | 78 |
| zui-gun (少林醉棍) | 78 |
| parry (招架) | 70 |
| buddhism (佛学) | 70 |
| literate (读书写字) | 70 |

#### 慧真尊者 (shaolin_hui-zhen) 自身武功 (LPC `shaolin/hui-zhen.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| hunyuan-yiqi (混元一气功) | 100 |
| shaolin-xinfa (少林心法) | 100 |
| dodge (轻功) | 80 |
| shaolin-shenfa (少林身法) | 80 |
| finger (指法) | 90 |
| yizhi-chan (一指禅) | 90 |
| strike (掌法) | 70 |
| banruo-zhang (般若掌) | 70 |
| sword (剑法) | 80 |
| damo-jian (达摩剑) | 80 |
| parry (招架) | 80 |
| buddhism (佛学) | 100 |
| literate (读书写字) | 100 |

#### 不可学习 (no_teach)

- 九位均无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry`)

- 慧合尊者：`买铁` 问询 → `ask_me()` 返回纯文回答（“买铁？他现在又不缺铁！前天老乔不是刚送来一堆铁块……”），**不授武功、不设任何门槛**。
- 余八位：无特殊问询。

---

### 2.48 少林派 (Shaolin Sect) — 澄辈十八弟子 (澄观、澄和、澄寂、澄坚、澄净、澄灵、澄灭、澄明、澄尚、澄识、澄思、澄心、澄信、澄行、澄意、澄欲、澄知、澄志)

**师父**：澄观 (Cheng Guan)、澄和 (Cheng He)、澄寂 (Cheng Ji)、澄坚 (Cheng Jian)、澄净 (Cheng Jing)、澄灵 (Cheng Ling)、澄灭 (Cheng Mie)、澄明 (Cheng Ming)、澄尚 (Cheng Shang)、澄识 (Cheng Shi)、澄思 (Cheng Si)、澄心 (Cheng Xin)、澄信 (Cheng Xin2)、澄行 (Cheng Xing)、澄意 (Cheng Yi)、澄欲 (Cheng Yu)、澄知 (Cheng Zhi)、澄志 (Cheng Zhi2)
**位置**：少林派内部场景（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "shaolin_cheng_guan" … "shaolin_cheng_zhi2")
**LPC 源码**：`/c/files/git/mud/kungfu/class/shaolin/cheng-*.c`

#### 加入条件 (`apprentice` 块)

- 十八位均**无自定义 `attempt_apprentice`**，走 `F_MASTER` 默认 `permit_recruit`；`create_family("少林派", 37, "弟子")`，gen=37 澄辈。

#### 可学习武功 (`teach_skills`)

- 十八位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 8-15）。

#### 澄观 (shaolin_cheng-guan) 自身武功 (LPC `shaolin/cheng-guan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| hand (手法) | 90 |
| fengyun-shou (风云手) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄和 (shaolin_cheng-he) 自身武功 (LPC `shaolin/cheng-he.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| sword (剑法) | 95 |
| fumo-jian (伏魔剑) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| qingliang-jian (清凉剑法) | 80 |
| luohan-jian (罗汉剑法) | 80 |

#### 澄寂 (shaolin_cheng-ji) 自身武功 (LPC `shaolin/cheng-ji.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| club (基本棍法) | 95 |
| staff (杖法) | 95 |
| weituo-gun (韦陀棍) | 95 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| weituo-chu (韦陀杵) | 80 |
| yecha-gun (夜叉棍法) | 80 |
| luohan-gun (十八罗汉棍) | 80 |

#### 澄坚 (shaolin_cheng-jian) 自身武功 (LPC `shaolin/cheng-jian.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| finger (指法) | 90 |
| nianhua-zhi (拈花指) | 90 |
| qufannao-zhi (曲烦恼指) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄净 (shaolin_cheng-jing) 自身武功 (LPC `shaolin/cheng-jing.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| claw (爪法) | 90 |
| longzhua-gong (龙爪功) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| jimie-zhua (寂灭爪) | 85 |

#### 澄灵 (shaolin_cheng-ling) 自身武功 (LPC `shaolin/cheng-ling.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| club (基本棍法) | 90 |
| zui-gun (少林醉棍) | 95 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄灭 (shaolin_cheng-mie) 自身武功 (LPC `shaolin/cheng-mie.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| staff (杖法) | 90 |
| wuchang-zhang (无常杖) | 95 |
| weituo-chu (韦陀杵) | 80 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄明 (shaolin_cheng-ming) 自身武功 (LPC `shaolin/cheng-ming.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| strike (掌法) | 90 |
| woshi-zhang (握石掌) | 90 |
| banruo-zhang (般若掌) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄尚 (shaolin_cheng-shang) 自身武功 (LPC `shaolin/cheng-shang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| sword (剑法) | 90 |
| damo-jian (达摩剑) | 95 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄识 (shaolin_cheng-shi) 自身武功 (LPC `shaolin/cheng-shi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| claw (爪法) | 90 |
| yingzhua-gong (鹰爪功) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄思 (shaolin_cheng-si) 自身武功 (LPC `shaolin/cheng-si.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| strike (掌法) | 90 |
| sanhua-zhang (散花掌) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| staff (杖法) | 85 |
| huilong-zhang (回龙杖法) | 80 |
| weituo-chu (韦陀杵) | 80 |

#### 澄心 (shaolin_cheng-xin) 自身武功 (LPC `shaolin/cheng-xin.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| hand (手法) | 90 |
| qianye-shou (千叶掌) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄信 (shaolin_cheng-xin2) 自身武功 (LPC `shaolin/cheng-xin2.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| blade (刀法) | 95 |
| xiuluo-dao (修罗刀) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| hongye-daofa (红叶刀法) | 80 |
| jiechen-dao (戒尘刀法) | 80 |

#### 澄行 (shaolin_cheng-xing) 自身武功 (LPC `shaolin/cheng-xing.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| blade (刀法) | 90 |
| cibei-dao (慈悲刀) | 95 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| hongye-daofa (红叶刀法) | 80 |
| jiechen-dao (戒尘刀法) | 80 |

#### 澄意 (shaolin_cheng-yi) 自身武功 (LPC `shaolin/cheng-yi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| cuff (拳法) | 95 |
| luohan-quan (罗汉拳) | 95 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| fuhu-quan (伏虎拳) | 80 |
| zuiquan-sanda (醉拳三打) | 80 |

#### 澄欲 (shaolin_cheng-yu) 自身武功 (LPC `shaolin/cheng-yu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| staff (杖法) | 90 |
| pudu-zhang (普渡杖) | 95 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |

#### 澄知 (shaolin_cheng-zhi) 自身武功 (LPC `shaolin/cheng-zhi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| cuff (拳法) | 95 |
| jingang-quan (大金刚拳) | 95 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| unarmed (拳脚) | 85 |
| shaolin-tantui (少林弹腿) | 80 |
| qinna-shibada (擒拿十八打) | 80 |
| pona-gong (破拿功) | 80 |

#### 澄志 (shaolin_cheng-zhi2) 自身武功 (LPC `shaolin/cheng-zhi2.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 85 |
| hunyuan-yiqi (混元一气功) | 85 |
| shaolin-xinfa (少林心法) | 85 |
| dodge (轻功) | 85 |
| shaolin-shenfa (少林身法) | 85 |
| finger (指法) | 90 |
| yizhi-chan (一指禅) | 90 |
| parry (招架) | 85 |
| buddhism (佛学) | 85 |
| literate (读书写字) | 85 |
| dacheng-fosuo (大乘佛索) | 80 |
| qingyun-bian (青云鞭法) | 80 |
| leiming-bian (雷鸣鞭法) | 80 |
| liuhe-bian (六合鞭法) | 80 |
| whip (鞭法) | 85 |

#### 不可学习 (no_teach)

- 十八位均无 `no_teach`。

#### 绝招授予 (`inquiries` / `accept_ask`)

- 十八位均无 `ask_*` / `accept_ask` 绝招授予，无 `no_teach`。

> 澄辈(gen=37)为玄辈(gen=36)之师弟子；达摩老祖收徒要求 `generation==36`，故澄辈弟子不可直接拜达摩，需先拜玄辈长老。

---

### 2.49 少林派 (Shaolin Sect) — 道尘禅师、道成禅师、道果禅师、道觉禅师、道品禅师、道相禅师、道象禅师、道正禅师

**师父**：道尘禅师 (Dao Chen)、道成禅师 (Dao Cheng)、道果禅师 (Dao Guo)、道觉禅师 (Dao Jue)、道品禅师 (Dao Pin)、道相禅师 (Dao Xiang)、道象禅师 (Dao Xiang2)、道正禅师 (Dao Zheng)
**位置**：少林派内部场景（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "shaolin_dao_chen" … "shaolin_dao_zheng")
**LPC 源码**：`/c/files/git/mud/kungfu/class/shaolin/dao-*.c`

#### 加入条件 (`apprentice` 块)

- 八位均**无自定义 `attempt_apprentice`**，走 `F_MASTER` 默认 `permit_recruit`；`create_family("少林派", 39, "弟子")`，gen=39 道辈。

#### 可学习武功 (`teach_skills`)

- 八位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 10-15）。

#### 道尘禅师 (shaolin_dao-chen) 自身武功 (LPC `shaolin/dao-chen.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 50 |
| hunyuan-yiqi (混元一气功) | 50 |
| shaolin-xinfa (少林心法) | 50 |
| dodge (轻功) | 50 |
| shaolin-shenfa (少林身法) | 50 |
| strike (掌法) | 50 |
| banruo-zhang (般若掌) | 50 |
| parry (招架) | 50 |
| damo-jian (达摩剑) | 50 |
| buddhism (佛学) | 50 |
| literate (读书写字) | 50 |

#### 道成禅师 (shaolin_dao-cheng) 自身武功 (LPC `shaolin/dao-cheng.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 50 |
| hunyuan-yiqi (混元一气功) | 50 |
| shaolin-xinfa (少林心法) | 50 |
| dodge (轻功) | 50 |
| shaolin-shenfa (少林身法) | 50 |
| strike (掌法) | 50 |
| banruo-zhang (般若掌) | 50 |
| claw (爪法) | 52 |
| longzhua-gong (龙爪功) | 52 |
| parry (招架) | 50 |
| buddhism (佛学) | 50 |
| literate (读书写字) | 50 |

#### 道果禅师 (shaolin_dao-guo) 自身武功 (LPC `shaolin/dao-guo.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 50 |
| hunyuan-yiqi (混元一气功) | 50 |
| shaolin-xinfa (少林心法) | 50 |
| dodge (轻功) | 50 |
| shaolin-shenfa (少林身法) | 50 |
| strike (掌法) | 50 |
| banruo-zhang (般若掌) | 50 |
| parry (招架) | 50 |
| sword (剑法) | 50 |
| damo-jian (达摩剑) | 50 |
| buddhism (佛学) | 50 |
| literate (读书写字) | 50 |

#### 道觉禅师 (shaolin_dao-jue) 自身武功 (LPC `shaolin/dao-jue.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 50 |
| hunyuan-yiqi (混元一气功) | 50 |
| shaolin-xinfa (少林心法) | 50 |
| dodge (轻功) | 50 |
| shaolin-shenfa (少林身法) | 50 |
| hand (手法) | 53 |
| fengyun-shou (风云手) | 53 |
| cuff (拳法) | 55 |
| jingang-quan (大金刚拳) | 55 |
| parry (招架) | 50 |
| buddhism (佛学) | 50 |
| literate (读书写字) | 50 |

#### 道品禅师 (shaolin_dao-pin) 自身武功 (LPC `shaolin/dao-pin.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 50 |
| hunyuan-yiqi (混元一气功) | 50 |
| shaolin-xinfa (少林心法) | 50 |
| dodge (轻功) | 50 |
| shaolin-shenfa (少林身法) | 50 |
| finger (指法) | 51 |
| nianhua-zhi (拈花指) | 51 |
| blade (刀法) | 54 |
| cibei-dao (慈悲刀) | 54 |
| parry (招架) | 50 |
| buddhism (佛学) | 50 |
| literate (读书写字) | 50 |

#### 道相禅师 (shaolin_dao-xiang) 自身武功 (LPC `shaolin/dao-xiang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 50 |
| hunyuan-yiqi (混元一气功) | 50 |
| shaolin-xinfa (少林心法) | 50 |
| dodge (轻功) | 50 |
| shaolin-shenfa (少林身法) | 50 |
| strike (掌法) | 50 |
| banruo-zhang (般若掌) | 50 |
| parry (招架) | 50 |
| sword (剑法) | 50 |
| damo-jian (达摩剑) | 50 |
| buddhism (佛学) | 50 |
| literate (读书写字) | 50 |

#### 道象禅师 (shaolin_dao-xiang2) 自身武功 (LPC `shaolin/dao-xiang2.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 50 |
| hunyuan-yiqi (混元一气功) | 50 |
| shaolin-xinfa (少林心法) | 50 |
| dodge (轻功) | 50 |
| shaolin-shenfa (少林身法) | 50 |
| strike (掌法) | 50 |
| banruo-zhang (般若掌) | 50 |
| damo-jian (达摩剑) | 50 |
| buddhism (佛学) | 50 |
| literate (读书写字) | 50 |

#### 道正禅师 (shaolin_dao-zheng) 自身武功 (LPC `shaolin/dao-zheng.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 50 |
| hunyuan-yiqi (混元一气功) | 50 |
| shaolin-xinfa (少林心法) | 50 |
| dodge (轻功) | 50 |
| shaolin-shenfa (少林身法) | 50 |
| strike (掌法) | 50 |
| sanhua-zhang (散花掌) | 50 |
| parry (招架) | 50 |
| sword (剑法) | 50 |
| damo-jian (达摩剑) | 50 |
| buddhism (佛学) | 50 |
| literate (读书写字) | 50 |

#### 不可学习 (no_teach)

- 八位均无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry` `ask_me`)

- 道果禅师：`木人`、`修理`、`修木人` 问询 → `ask_me()`（`dao-guo.c` 中 `ask_me` 函数体未在此次核读范围内，判为纯文或物品给予，ex 端待核）。
- 道象禅师：`金创药` 问询 → `ask_me_1()`：仅少林派弟子、无 `bonze_drug` 状态、身上无 `jinchuang-yao`、且 `jin_count>0`（初始 20，每次减 1）→ 给予一包 `/d/shaolin/obj/jinchuang-yao`；否则返回拒绝文案。
- 道尘、道成、道觉、道品、道相、道正：无特殊问询。

---

### 2.50 少林派 (Shaolin Sect) — 无名老僧

**师父**：无名老僧 (Wuming Laoseng)
**位置**：少林派内部场景（扫地僧，room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "shaolin_wuming")
**LPC 源码**：`/c/files/git/mud/kungfu/class/shaolin/wuming.c`

#### 加入条件 (`apprentice` 块)

- LPC `wuming.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`，也不检查 shen/exp/技能/姓名**：
  若 `ob->query("family/family_name")` 与本 NPC 同为「少林派」：同意并传授「如影随行腿」(ruying-suixingtui) 与「千手如来掌」(rulai-zhang) 文案；
  否则：拒绝（「我只是少林的一名扫地僧，哪里懂什么武功。」）。

> `wuming.c:114-130`（抽取正文已保存于 `tools/master_skills_raw.json`）。此 NPC 不走 `permit_first` 默认门控，ex 端 `apprentice` 块需单独对齐。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块；自身武功 44 项（见下表），其中 `force=350`、`buddhism=450` 为全少林 NPC 中最高。

#### 无名老僧 (shaolin_wuming) 自身武功 (LPC `wuming.c`)

| 武功 | 等级 |
|------|------|
| buddhism (佛学) | 450 |
| literate (读书写字) | 300 |
| blade (刀法) | 300 |
| claw (爪法) | 300 |
| club (基本棍法) | 300 |
| unarmed (拳脚) | 300 |
| jiasha-fumogong (袈裟伏魔功) | 300 |
| cuff (拳法) | 300 |
| dodge (轻功) | 300 |
| finger (指法) | 300 |
| force (内功) | 350 |
| hand (手法) | 300 |
| parry (招架) | 300 |
| staff (杖法) | 300 |
| strike (掌法) | 300 |
| sword (剑法) | 300 |
| whip (鞭法) | 300 |
| banruo-zhang (般若掌) | 300 |
| cibei-dao (慈悲刀) | 300 |
| damo-jian (达摩剑) | 300 |
| luohan-fumogong (罗汉伏魔神功) | 300 |
| fengyun-shou (风云手) | 300 |
| fumo-jian (伏魔剑) | 300 |
| hunyuan-yiqi (混元一气功) | 300 |
| ruying-suixingtui (如影随行腿) | 300 |
| shaolin-xinfa (少林心法) | 300 |
| jingang-quan (大金刚拳) | 300 |
| longzhua-gong (龙爪功) | 300 |
| luohan-quan (罗汉拳) | 300 |
| nianhua-zhi (拈花指) | 300 |
| pudu-zhang (普渡杖) | 300 |
| qianye-shou (千叶掌) | 300 |
| rulai-zhang (千手如来掌) | 300 |
| sanhua-zhang (散花掌) | 300 |
| riyue-bian (日月鞭法) | 300 |
| shaolin-shenfa (少林身法) | 300 |
| weituo-gun (韦陀棍) | 300 |
| wuchang-zhang (无常杖) | 300 |
| xiuluo-dao (修罗刀) | 300 |
| yingzhua-gong (鹰爪功) | 300 |
| yijinjing (易筋经神功) | 350 |
| yizhi-chan (一指禅) | 300 |
| zui-gun (少林醉棍) | 300 |
| jingang-buhuaiti (金刚不坏体) | 300 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 (`accept_ask` / `MASTER_D->teach_pfm`)

| 绝招 | perform_id | skill | min_levels | min_shen | min_gongxian | cost_gongxian | gate_order |
|------|------------|-------|------------|----------|--------------|---------------|------------|
| 如影随形 | can_perform/ruying-suixingtui/ruying | ruying-suixingtui | ruying-suixingtui=160 | 30000 | 800 | 2000 | — |
| 避云遮日 | can_perform/jiasha-fumogong/zhe | jiasha-fumogong | jiasha-fumogong=180 | 70000 | 1000 | 3500 | — |

#### 杂项问询 (`inquiry`)

- `万佛朝宗` → `ask_me`（实现待核）。

---
