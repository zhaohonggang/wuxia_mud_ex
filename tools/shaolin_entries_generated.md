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
| buddhism | 600 |
| literate | 350 |
| sanscrit | 300 |
| medical | 300 |
| jingluo-xue | 300 |
| unarmed | 320 |
| blade | 320 |
| claw | 320 |
| club | 320 |
| cuff | 320 |
| dodge | 320 |
| finger | 320 |
| force | 400 |
| hand | 320 |
| parry | 320 |
| staff | 320 |
| strike | 320 |
| sword | 320 |
| whip | 320 |
| shaolin-yishu | 300 |
| banruo-zhang | 320 |
| cibei-dao | 320 |
| damo-jian | 320 |
| fengyun-shou | 320 |
| fumo-jian | 320 |
| hunyuan-yiqi | 320 |
| shaolin-xinfa | 320 |
| jingang-quan | 320 |
| longzhua-gong | 320 |
| luohan-quan | 320 |
| nianhua-zhi | 320 |
| pudu-zhang | 320 |
| weituo-chu | 320 |
| qianye-shou | 320 |
| sanhua-zhang | 320 |
| riyue-bian | 320 |
| shaolin-shenfa | 320 |
| weituo-gun | 320 |
| wuchang-zhang | 320 |
| xiuluo-dao | 320 |
| yingzhua-gong | 320 |
| yijinjing | 400 |
| yizhi-chan | 320 |
| zui-gun | 320 |
| jiasha-fumogong | 320 |
| xumishan-zhang | 320 |
| dacidabei-shou | 320 |
| yintuoluo-zhua | 280 |
| jimie-zhua | 280 |
| ranmu-daofa | 290 |
| longxing-jian | 290 |
| qujing-gunfa | 290 |
| qixing-gun | 290 |
| shenfeng-bian | 280 |
| qingyun-bian | 300 |
| yiwei-dujiang | 300 |

#### 不可学习 (no_teach)

- `shaolin-jiuyang`（“还是安心学习少林基础功夫吧。」）。源码中 `yijinjing`、`luohan-fumogong` 两行被 `//` 注释，**不生效**，与文档 §2.33 渡厄条目的三项屏蔽不一致，已列为对齐待查项。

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
| force | 280 |
| sword | 280 |
| parry | 280 |
| dodge | 280 |
| unarmed | 280 |
| strike | 260 |
| claw | 260 |
| hand | 260 |
| pixie-jian | 280 |
| yijinjing | 280 |
| shaolin-xinfa | 260 |
| damo-jian | 260 |
| fumo-jian | 260 |
| shaolin-shenfa | 260 |
| xumishan-zhang | 260 |
| longzhua-gong | 260 |
| qianye-shou | 260 |
| literate | 260 |
| buddhism | 300 |
| martial-cognize | 260 |
| medical | 240 |
| shaolin-yishu | 240 |

#### 渡劫 (shaolin_du_jie) 自身武功 (LPC `du-jie.c:40-80`)

| 武功 | 等级 |
|------|------|
| force | 340 |
| shaolin-jiuyang | 340 |
| hunyuan-yiqi | 340 |
| luohan-fumogong | 320 |
| shaolin-xinfa | 320 |
| ruying-suixingtui | 320 |
| dodge | 320 |
| shaolin-shenfa | 320 |
| whip | 340 |
| riyue-bian | 340 |
| parry | 340 |
| finger | 320 |
| nianhua-zhi | 320 |
| strike | 320 |
| sanhua-zhang | 320 |
| medical | 280 |
| shaolin-yishu | 280 |
| buddhism | 400 |
| literate | 300 |
| martial-cognize | 340 |
| unarmed | 320 |
| jiasha-fumogong | 320 |
| claw | 320 |
| strike | 320 |
| hand | 320 |
| sword | 320 |
| xumishan-zhang | 320 |
| dacidabei-shou | 320 |
| yintuoluo-zhua | 280 |
| blade | 320 |
| ranmu-daofa | 290 |
| longxing-jian | 290 |
| club | 290 |
| qujing-gunfa | 290 |
| qixing-gun | 290 |
| shenfeng-bian | 280 |
| qingyun-bian | 300 |
| yiwei-dujiang | 300 |

#### 渡难 (shaolin_du_nan) 自身武功 (LPC `du-nan.c:40-80`)

| 武功 | 等级 |
|------|------|
| force | 340 |
| hunyuan-yiqi | 340 |
| shaolin-jiuyang | 340 |
| luohan-fumogong | 320 |
| shaolin-xinfa | 320 |
| ruying-suixingtui | 320 |
| dodge | 320 |
| shaolin-shenfa | 320 |
| whip | 340 |
| riyue-bian | 340 |
| parry | 340 |
| finger | 320 |
| nianhua-zhi | 320 |
| strike | 320 |
| sanhua-zhang | 320 |
| medical | 280 |
| shaolin-yishu | 280 |
| buddhism | 400 |
| literate | 300 |
| martial-cognize | 340 |
| unarmed | 320 |
| jiasha-fumogong | 320 |
| claw | 320 |
| strike | 320 |
| hand | 320 |
| sword | 320 |
| xumishan-zhang | 320 |
| dacidabei-shou | 320 |
| yintuoluo-zhua | 280 |
| blade | 320 |
| ranmu-daofa | 290 |
| longxing-jian | 290 |
| club | 290 |
| qujing-gunfa | 290 |
| qixing-gun | 290 |
| shenfeng-bian | 280 |
| qingyun-bian | 300 |
| yiwei-dujiang | 300 |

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
| force | 160 |
| hunyuan-yiqi | 160 |
| strike | 160 |
| yipai-liangsan | 160 |
| shaolin-xinfa | 150 |
| dodge | 150 |
| shaolin-shenfa | 150 |
| parry | 150 |
| claw | 150 |
| longzhua-gong | 160 |
| yipai-liangsan | 160 |
| buddhism | 180 |
| literate | 180 |
| medical | 180 |
| shaolin-yishu | 180 |

#### 玄苦大师 (shaolin_xuan_ku) 自身武功 (LPC `shaolin/xuan-ku.c`)

| 武功 | 等级 |
|------|------|
| force | 180 |
| hunyuan-yiqi | 180 |
| shaolin-xinfa | 180 |
| dodge | 180 |
| shaolin-shenfa | 180 |
| parry | 180 |
| cuff | 180 |
| staff | 180 |
| blade | 180 |
| sword | 180 |
| luohan-quan | 180 |
| weituo-gun | 180 |
| xiuluo-dao | 180 |
| fumo-jian | 180 |
| buddhism | 200 |
| literate | 200 |
| medical | 200 |
| shaolin-yishu | 200 |
| hongye-daofa | 180 |
| tiezhu-juedao | 180 |
| jiechen-dao | 180 |
| huilong-zhang | 180 |
| weituo-chu | 180 |
| qingliang-jian | 180 |
| luohan-jian | 180 |
| club | 180 |
| yecha-gun | 180 |
| luohan-gun | 180 |
| zui-gun | 180 |
| whip | 180 |
| dacheng-fosuo | 180 |
| qingyun-bian | 180 |
| leiming-bian | 180 |
| liuhe-bian | 180 |

#### 玄难大师 (shaolin_xuan_nan) 自身武功 (LPC `shaolin/xuan-nan.c`)

| 武功 | 等级 |
|------|------|
| force | 125 |
| hunyuan-yiqi | 125 |
| shaolin-xinfa | 125 |
| dodge | 125 |
| shaolin-shenfa | 125 |
| parry | 125 |
| cuff | 125 |
| club | 125 |
| finger | 125 |
| strike | 125 |
| jingang-quan | 125 |
| wuchang-zhang | 125 |
| yizhi-chan | 125 |
| banruo-zhang | 125 |
| buddhism | 180 |
| literate | 180 |
| medical | 180 |
| shaolin-yishu | 180 |

#### 玄痛大师 (shaolin_xuan_tong) 自身武功 (LPC `shaolin/xuan-tong.c`)

| 武功 | 等级 |
|------|------|
| force | 140 |
| hunyuan-yiqi | 140 |
| shaolin-xinfa | 140 |
| dodge | 140 |
| shaolin-shenfa | 140 |
| parry | 140 |
| hand | 140 |
| claw | 140 |
| club | 140 |
| staff | 140 |
| zui-gun | 140 |
| pudu-zhang | 140 |
| qianye-shou | 140 |
| yingzhua-gong | 140 |
| buddhism | 180 |
| literate | 180 |
| medical | 180 |
| shaolin-yishu | 180 |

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
| force | 70 |
| hunyuan-yiqi | 70 |
| shaolin-xinfa | 70 |
| dodge | 70 |
| shaolin-shenfa | 70 |
| finger | 68 |
| nianhua-zhi | 68 |
| parry | 70 |
| sword | 80 |
| damo-jian | 80 |
| buddhism | 70 |
| literate | 70 |

#### 慧洁尊者 (shaolin_hui-jie) 自身武功 (LPC `shaolin/hui-jie.c`)

| 武功 | 等级 |
|------|------|
| force | 70 |
| hunyuan-yiqi | 70 |
| shaolin-xinfa | 70 |
| dodge | 70 |
| shaolin-shenfa | 70 |
| blade | 75 |
| cibei-dao | 75 |
| club | 77 |
| weituo-gun | 77 |
| parry | 70 |
| buddhism | 70 |
| literate | 70 |

#### 慧空尊者 (shaolin_hui-kong) 自身武功 (LPC `shaolin/hui-kong.c`)

| 武功 | 等级 |
|------|------|
| force | 70 |
| hunyuan-yiqi | 70 |
| shaolin-xinfa | 70 |
| dodge | 70 |
| shaolin-shenfa | 70 |
| staff | 70 |
| wuchang-zhang | 70 |
| parry | 70 |
| buddhism | 70 |
| literate | 70 |

#### 慧名尊者 (shaolin_hui-ming) 自身武功 (LPC `shaolin/hui-ming.c`)

| 武功 | 等级 |
|------|------|
| force | 70 |
| hunyuan-yiqi | 70 |
| shaolin-xinfa | 70 |
| dodge | 70 |
| shaolin-shenfa | 70 |
| strike | 74 |
| banruo-zhang | 74 |
| claw | 70 |
| yingzhua-gong | 70 |
| parry | 70 |
| buddhism | 70 |
| literate | 70 |

#### 慧如尊者 (shaolin_hui-ru) 自身武功 (LPC `shaolin/hui-ru.c`)

| 武功 | 等级 |
|------|------|
| force | 70 |
| hunyuan-yiqi | 70 |
| shaolin-xinfa | 70 |
| dodge | 70 |
| shaolin-shenfa | 70 |
| sword | 70 |
| fumo-jian | 70 |
| parry | 70 |
| buddhism | 70 |
| literate | 70 |

#### 慧色尊者 (shaolin_hui-se) 自身武功 (LPC `shaolin/hui-se.c`)

| 武功 | 等级 |
|------|------|
| force | 70 |
| hunyuan-yiqi | 70 |
| shaolin-xinfa | 70 |
| dodge | 70 |
| shaolin-shenfa | 70 |
| claw | 74 |
| longzhua-gong | 74 |
| strike | 70 |
| sanhua-zhang | 70 |
| parry | 70 |
| buddhism | 70 |
| literate | 70 |

#### 慧修尊者 (shaolin_hui-xiu) 自身武功 (LPC `shaolin/hui-xiu.c`)

| 武功 | 等级 |
|------|------|
| force | 70 |
| hunyuan-yiqi | 70 |
| shaolin-xinfa | 70 |
| dodge | 70 |
| shaolin-shenfa | 70 |
| cuff | 75 |
| jingang-quan | 75 |
| staff | 76 |
| pudu-zhang | 76 |
| parry | 70 |
| buddhism | 70 |
| literate | 70 |

#### 慧虚尊者 (shaolin_hui-xu) 自身武功 (LPC `shaolin/hui-xu.c`)

| 武功 | 等级 |
|------|------|
| force | 70 |
| hunyuan-yiqi | 70 |
| shaolin-xinfa | 70 |
| dodge | 70 |
| shaolin-shenfa | 70 |
| hand | 69 |
| fengyun-shou | 69 |
| club | 78 |
| zui-gun | 78 |
| parry | 70 |
| buddhism | 70 |
| literate | 70 |

#### 慧真尊者 (shaolin_hui-zhen) 自身武功 (LPC `shaolin/hui-zhen.c`)

| 武功 | 等级 |
|------|------|
| force | 100 |
| hunyuan-yiqi | 100 |
| shaolin-xinfa | 100 |
| dodge | 80 |
| shaolin-shenfa | 80 |
| finger | 90 |
| yizhi-chan | 90 |
| strike | 70 |
| banruo-zhang | 70 |
| sword | 80 |
| damo-jian | 80 |
| parry | 80 |
| buddhism | 100 |
| literate | 100 |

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
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| hand | 90 |
| fengyun-shou | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄和 (shaolin_cheng-he) 自身武功 (LPC `shaolin/cheng-he.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| sword | 95 |
| fumo-jian | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| qingliang-jian | 80 |
| luohan-jian | 80 |

#### 澄寂 (shaolin_cheng-ji) 自身武功 (LPC `shaolin/cheng-ji.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| club | 95 |
| staff | 95 |
| weituo-gun | 95 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| weituo-chu | 80 |
| yecha-gun | 80 |
| luohan-gun | 80 |

#### 澄坚 (shaolin_cheng-jian) 自身武功 (LPC `shaolin/cheng-jian.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| finger | 90 |
| nianhua-zhi | 90 |
| qufannao-zhi | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄净 (shaolin_cheng-jing) 自身武功 (LPC `shaolin/cheng-jing.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| claw | 90 |
| longzhua-gong | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| jimie-zhua | 85 |

#### 澄灵 (shaolin_cheng-ling) 自身武功 (LPC `shaolin/cheng-ling.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| club | 90 |
| zui-gun | 95 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄灭 (shaolin_cheng-mie) 自身武功 (LPC `shaolin/cheng-mie.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| staff | 90 |
| wuchang-zhang | 95 |
| weituo-chu | 80 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄明 (shaolin_cheng-ming) 自身武功 (LPC `shaolin/cheng-ming.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| strike | 90 |
| woshi-zhang | 90 |
| banruo-zhang | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄尚 (shaolin_cheng-shang) 自身武功 (LPC `shaolin/cheng-shang.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| sword | 90 |
| damo-jian | 95 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄识 (shaolin_cheng-shi) 自身武功 (LPC `shaolin/cheng-shi.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| claw | 90 |
| yingzhua-gong | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄思 (shaolin_cheng-si) 自身武功 (LPC `shaolin/cheng-si.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| strike | 90 |
| sanhua-zhang | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| staff | 85 |
| huilong-zhang | 80 |
| weituo-chu | 80 |

#### 澄心 (shaolin_cheng-xin) 自身武功 (LPC `shaolin/cheng-xin.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| hand | 90 |
| qianye-shou | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄信 (shaolin_cheng-xin2) 自身武功 (LPC `shaolin/cheng-xin2.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| blade | 95 |
| xiuluo-dao | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| hongye-daofa | 80 |
| tiezhu-juedao | 80 |
| jiechen-dao | 80 |

#### 澄行 (shaolin_cheng-xing) 自身武功 (LPC `shaolin/cheng-xing.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| blade | 90 |
| cibei-dao | 95 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| hongye-daofa | 80 |
| tiezhu-juedao | 80 |
| jiechen-dao | 80 |

#### 澄意 (shaolin_cheng-yi) 自身武功 (LPC `shaolin/cheng-yi.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| cuff | 95 |
| luohan-quan | 95 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| fuhu-quan | 80 |
| zuiquan-sanda | 80 |

#### 澄欲 (shaolin_cheng-yu) 自身武功 (LPC `shaolin/cheng-yu.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| staff | 90 |
| pudu-zhang | 95 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |

#### 澄知 (shaolin_cheng-zhi) 自身武功 (LPC `shaolin/cheng-zhi.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| cuff | 95 |
| jingang-quan | 95 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| unarmed | 85 |
| shaolin-tantui | 80 |
| qinna-shibada | 80 |
| pona-gong | 80 |

#### 澄志 (shaolin_cheng-zhi2) 自身武功 (LPC `shaolin/cheng-zhi2.c`)

| 武功 | 等级 |
|------|------|
| force | 85 |
| hunyuan-yiqi | 85 |
| shaolin-xinfa | 85 |
| dodge | 85 |
| shaolin-shenfa | 85 |
| finger | 90 |
| yizhi-chan | 90 |
| parry | 85 |
| buddhism | 85 |
| literate | 85 |
| dacheng-fosuo | 80 |
| qingyun-bian | 80 |
| leiming-bian | 80 |
| liuhe-bian | 80 |
| whip | 85 |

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
| force | 50 |
| hunyuan-yiqi | 50 |
| shaolin-xinfa | 50 |
| dodge | 50 |
| shaolin-shenfa | 50 |
| strike | 50 |
| banruo-zhang | 50 |
| parry | 50 |
| damo-jian | 50 |
| buddhism | 50 |
| literate | 50 |

#### 道成禅师 (shaolin_dao-cheng) 自身武功 (LPC `shaolin/dao-cheng.c`)

| 武功 | 等级 |
|------|------|
| force | 50 |
| hunyuan-yiqi | 50 |
| shaolin-xinfa | 50 |
| dodge | 50 |
| shaolin-shenfa | 50 |
| strike | 50 |
| banruo-zhang | 50 |
| claw | 52 |
| longzhua-gong | 52 |
| parry | 50 |
| buddhism | 50 |
| literate | 50 |

#### 道果禅师 (shaolin_dao-guo) 自身武功 (LPC `shaolin/dao-guo.c`)

| 武功 | 等级 |
|------|------|
| force | 50 |
| hunyuan-yiqi | 50 |
| shaolin-xinfa | 50 |
| dodge | 50 |
| shaolin-shenfa | 50 |
| strike | 50 |
| banruo-zhang | 50 |
| parry | 50 |
| sword | 50 |
| damo-jian | 50 |
| buddhism | 50 |
| literate | 50 |

#### 道觉禅师 (shaolin_dao-jue) 自身武功 (LPC `shaolin/dao-jue.c`)

| 武功 | 等级 |
|------|------|
| force | 50 |
| hunyuan-yiqi | 50 |
| shaolin-xinfa | 50 |
| dodge | 50 |
| shaolin-shenfa | 50 |
| hand | 53 |
| fengyun-shou | 53 |
| cuff | 55 |
| jingang-quan | 55 |
| parry | 50 |
| buddhism | 50 |
| literate | 50 |

#### 道品禅师 (shaolin_dao-pin) 自身武功 (LPC `shaolin/dao-pin.c`)

| 武功 | 等级 |
|------|------|
| force | 50 |
| hunyuan-yiqi | 50 |
| shaolin-xinfa | 50 |
| dodge | 50 |
| shaolin-shenfa | 50 |
| finger | 51 |
| nianhua-zhi | 51 |
| blade | 54 |
| cibei-dao | 54 |
| parry | 50 |
| buddhism | 50 |
| literate | 50 |

#### 道相禅师 (shaolin_dao-xiang) 自身武功 (LPC `shaolin/dao-xiang.c`)

| 武功 | 等级 |
|------|------|
| force | 50 |
| hunyuan-yiqi | 50 |
| shaolin-xinfa | 50 |
| dodge | 50 |
| shaolin-shenfa | 50 |
| strike | 50 |
| banruo-zhang | 50 |
| parry | 50 |
| sword | 50 |
| damo-jian | 50 |
| buddhism | 50 |
| literate | 50 |

#### 道象禅师 (shaolin_dao-xiang2) 自身武功 (LPC `shaolin/dao-xiang2.c`)

| 武功 | 等级 |
|------|------|
| force | 50 |
| hunyuan-yiqi | 50 |
| shaolin-xinfa | 50 |
| dodge | 50 |
| shaolin-shenfa | 50 |
| strike | 50 |
| banruo-zhang | 50 |
| damo-jian | 50 |
| buddhism | 50 |
| literate | 50 |

#### 道正禅师 (shaolin_dao-zheng) 自身武功 (LPC `shaolin/dao-zheng.c`)

| 武功 | 等级 |
|------|------|
| force | 50 |
| hunyuan-yiqi | 50 |
| shaolin-xinfa | 50 |
| dodge | 50 |
| shaolin-shenfa | 50 |
| strike | 50 |
| sanhua-zhang | 50 |
| parry | 50 |
| sword | 50 |
| damo-jian | 50 |
| buddhism | 50 |
| literate | 50 |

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
| buddhism | 450 |
| literate | 300 |
| blade | 300 |
| claw | 300 |
| club | 300 |
| unarmed | 300 |
| jiasha-fumogong | 300 |
| cuff | 300 |
| dodge | 300 |
| finger | 300 |
| force | 350 |
| hand | 300 |
| parry | 300 |
| staff | 300 |
| strike | 300 |
| sword | 300 |
| whip | 300 |
| banruo-zhang | 300 |
| cibei-dao | 300 |
| damo-jian | 300 |
| luohan-fumogong | 300 |
| fengyun-shou | 300 |
| fumo-jian | 300 |
| hunyuan-yiqi | 300 |
| ruying-suixingtui | 300 |
| shaolin-xinfa | 300 |
| jingang-quan | 300 |
| longzhua-gong | 300 |
| luohan-quan | 300 |
| nianhua-zhi | 300 |
| pudu-zhang | 300 |
| qianye-shou | 300 |
| rulai-zhang | 300 |
| sanhua-zhang | 300 |
| riyue-bian | 300 |
| shaolin-shenfa | 300 |
| weituo-gun | 300 |
| wuchang-zhang | 300 |
| xiuluo-dao | 300 |
| yingzhua-gong | 300 |
| yijinjing | 350 |
| yizhi-chan | 300 |
| zui-gun | 300 |
| jingang-buhuaiti | 300 |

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
