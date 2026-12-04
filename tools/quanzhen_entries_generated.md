### 2.51 全真教 (Quanzhen Sect) — 王重阳

**师父**：王重阳 (Wang Chongyang)
**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_wang")
**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/wang.c`

#### 加入条件 (`apprentice` 块)

- LPC `wang.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`int>=35`（悟性门槛，全真教最高）；
  基本功门槛：`xuanmen-neigong>=120` 或 `quanzhen-xinfa>=120`（二者任一达标即可）；
  `combat_exp>=450000`；`shen>=80000`；
  满足后 `command("recruit ...")` 收徒。

> LPC `wang.c:188-225`。王重阳为全真教开山祖师、首代掌教，收徒门槛为全真教 NPC 中最高（int>=35，shen>=80000）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块：LPC `wang.c` 不开放 `teach_skills` 教学表，玩家只能向其学习自身已有武功（见下表），绝招另走 `ask_*`/`accept_ask` 管道。

#### 王重阳 (quanzhen_wang) 自身武功 (LPC `wang.c:44-101`)

| 武功 | 等级 |
|------|------|
| force | 400 |
| quanzhen-xinfa | 380 |
| xuanmen-neigong | 380 |
| unarmed | 380 |
| xiantian-gong | 400 |
| dodge | 380 |
| tianshan-feidu | 360 |
| jinyan-gong | 380 |
| parry | 380 |
| jinguan-yusuo | 380 |
| strike | 380 |
| chongyang-shenzhang | 360 |
| haotian-zhang | 380 |
| finger | 380 |
| zhongnan-zhi | 360 |
| yiyang-zhi | 380 |
| hand | 380 |
| qixing-shou | 380 |
| sword | 380 |
| qixing-jian | 360 |
| tonggui-jian | 360 |
| quanzhen-jian | 380 |
| whip | 340 |
| tiangang-chenfa | 340 |
| jingluo-xue | 300 |
| taoism | 400 |
| literate | 340 |
| martial-cognize | 400 |

#### 不可学习 (no_teach)

- `yiyang-zhi`（“一阳指乃是段家秘传，我不能教你。」；源码中 `sun-finger` 一行被 `//` 注释，不生效）。

#### 绝招授予 (`ask_*` / `MASTER_D->teach_pfm`)

- 王重阳开放 5 项绝招授予，均通过 `ask_skill1`–`ask_skill5` 函数实现，**无 `MASTER_D->teach_pfm` 管道**：

  1. `五气朝元` → `ask_skill1()`：同门弟子、`xiantian-gong>=1`、`gongxian>=500`、`shen>=100000`、`xiantian-gong>=200`、`max_neili>=2000`；授 `can_perform/xiantian-gong/hup`，消耗 `gongxian=500`。
  2. `一气化三清` / `化三清` → `ask_skill2()`：同门弟子、`quanzhen-jian>=1`、`gongxian>=1600`、`shen>=100000`、`quanzhen-jian>=200`、`xiantian-gong>=100`、`max_neili>=4500`；授 `can_perform/quanzhen-jian/hua`，消耗 `gongxian=1600`。
  3. `天地混元` → `ask_skill3()`：同门弟子、`xiantian-gong>=1`、`gongxian>=1800`、`shen>=120000`、`xiantian-gong>=200`、`max_neili>=4000`；授 `can_perform/xiantian-gong/hun`，消耗 `gongxian=1800`。
  4. `五阴焚灭` → `ask_skill4()`：同门弟子、`xiantian-gong>=1`、`gongxian>=2000`、`shen>=130000`、`xiantian-gong>=240`、`max_neili>=4000`；授 `can_perform/xiantian-gong/fen`，消耗 `gongxian=2000`。
  5. `神威浩荡` → `ask_skill5()`：同门弟子、`xiantian-gong>=1`、`gongxian>=2500`、`shen>=150000`、`xiantian-gong>=240`、`max_neili>=5000`、**需先学会「五阴焚灭」**；授 `can_perform/xiantian-gong/dang`，消耗 `gongxian=2500`。

> 5 项绝招全部基于 `xiantian-gong`（先天功）或 `quanzhen-jian`（全真剑法），`gongxian` 消耗 500–2500，`shen` 门槛 100000–150000，`max_neili` 门槛 2000–5000。UCL `inquiries` 中如有对应条目，需核对 `perform_id` 与技能名是否交叉（参考少林 达摩老祖条目 §2.44 的 UCL/LPC 交叉问题）。

---

### 2.52 全真教 (Quanzhen Sect) — 周伯通

**师父**：周伯通 (Zhou Botong)
**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对；身上携带 `/clone/lonely/book/zhenjing1`《九阴真经》）
**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_zhou")
**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/zhou.c`

#### 加入条件 (`apprentice` 块)

- LPC `zhou.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`combat_exp>=400000`、`shen>=50000`；
  满足后 `command("recruit ...")` 收徒。

- `zhou.c` 还定义 `recognize_apprentice(object ob, string skill)`：仅当 `ob` 已有 `can_learn/zuoyou-hubo/zhou` 且 `skill=="zuoyou-hubo"` 时才同意教授「左右互搏」，否则返回 -1 并拒绝。

> LPC `zhou.c:169-185`。周伯通称「老顽童」，全真教高手（gen=1），不设 int/内功门槛，仅看经验和人品（shen）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，30 项，等级 100–400，`zuoyou-hubo=400` 为最高）。

#### 周伯通 (quanzhen_zhou) 自身武功 (LPC `zhou.c:58-109`)

| 武功 | 等级 |
|------|------|
| force | 390 |
| quanzhen-xinfa | 390 |
| xuanmen-neigong | 390 |
| xiantian-gong | 390 |
| yijin-duangu | 390 |
| unarmed | 390 |
| dodge | 390 |
| tianshan-feidu | 390 |
| jinyan-gong | 390 |
| shexing-lifan | 390 |
| parry | 390 |
| jinguan-yusuo | 390 |
| unarmed | 390 |
| kongming-quan | 390 |
| strike | 390 |
| chongyang-shenzhang | 390 |
| haotian-zhang | 390 |
| finger | 390 |
| zhongnan-zhi | 390 |
| hand | 390 |
| qixing-shou | 390 |
| sword | 390 |
| qixing-jian | 390 |
| quanzhen-jian | 390 |
| whip | 390 |
| tiangang-chenfa | 390 |
| zuoyou-hubo | 400 |
| taoism | 200 |
| literate | 100 |
| martial-cognize | 340 |

#### 不可学习 (no_teach)

- `xiantian-gong`（“这个我也没弄清楚，你还是去找我师兄学吧。」）；
- `yijin-duangu`（“这玩意我还正在想法忘记，不能教你。」）；
- `shexing-lifan`（“这玩意我还正在想法忘记，不能教你。」）。

#### 绝招授予 (`ask_*` / `MASTER_D->teach_pfm`)

- 周伯通开放 2 项绝招授予，均通过 `ask_skill1`/`ask_skill2` 函数实现，**无 `MASTER_D->teach_pfm` 管道**：

  1. `空明若玄` → `ask_skill1()`：同门弟子、`kongming-quan>=1`、`gongxian>=200`、`shen>=50000`、`kongming-quan>=100`、`max_neili>=1000`；授 `can_perform/kongming-quan/ruo`，消耗 `gongxian=200`。
  2. `空空如也` → `ask_skill2()`：同门弟子、`kongming-quan>=1`、`gongxian>=500`、`shen>=60000`、`kongming-quan>=150`、`max_neili>=2000`；授 `can_perform/kongming-quan/kong`，消耗 `gongxian=500`。

- 此外，周伯通可通过 `accept_fight` 切磋获胜后传授「左右互搏」(zuoyou-hubo)：玩家需 `combat_exp>=500000` 方可发起切磋，周伯通输掉后设置 `can_learn/zuoyou-hubo/zhou=1`，并奖励经验/潜能/阅历/威望。此后玩家方可向其学习 `zuoyou-hubo`。

> `zuoyou-hubo`（左右互搏）并非 `ask_*` 绝招，而是通过 `accept_fight`/`win`/`lost` 流程授予；ex 端应建独立 `kind="fight_win_grant"` 管道。

---

### 2.53 全真教 (Quanzhen Sect) — 全真七子之 gen=2 六位弟子 (郝大通、马钰、丘处机、孙不二、谭处端、王处一)

**师父**：郝大通 (Hao Datong)、马钰 (Ma Yu)、丘处机 (Qiu Chuji)、孙不二 (Sun Bu'er)、谭处端 (Tan Chuduan)、王处一 (Wang Chuyi)
**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_hao" … "quanzhen_wangchuyi")
**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/hao.c`、`ma.c`、`qiu.c`、`sun.c`、`tan.c`、`wangchuyi.c`

#### 加入条件 (`apprentice` 块)

- 六位均**先调用 `permit_recruit(ob)`**，失败即返回；`create_family("全真教", 2, "弟子")`，gen=2 全真七子。

  分项条件：

  - **郝大通**：`xuanmen-neigong>=60` 或 `quanzhen-xinfa>=60`（任一）；`taoism>=60`。
  - **马钰**：`xuanmen-neigong>=120` 或 `quanzhen-xinfa>=120`（任一）；`taoism>=120`。
  - **丘处机**：`xuanmen-neigong>=100` 或 `quanzhen-xinfa>=100`（任一）；`sword>=100`。
  - **孙不二**：**仅收女弟子**（`gender=="男性"` 直接拒绝，文案「我不收男徒，你还是去拜我几位师兄为师吧。」）；`xuanmen-neigong>=60` 或 `quanzhen-xinfa>=60`；`taoism>=60`；`shen>=8000`。
  - **谭处端**：`xuanmen-neigong>=100` 或 `quanzhen-xinfa>=100`（任一）；`taoism>=100`。
  - **王处一**：`xuanmen-neigong>=80` 或 `quanzhen-xinfa>=80`（任一）；`taoism>=80`。

#### 可学习武功 (`teach_skills`)

- 六位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 70–200）。

#### 郝大通 (Hao Datong) 自身武功 (LPC `quanzhen/hao.c`)

| 武功 | 等级 |
|------|------|
| force | 220 |
| quanzhen-xinfa | 220 |
| xuanmen-neigong | 220 |
| sword | 200 |
| qixing-jian | 200 |
| quanzhen-jian | 200 |
| dodge | 200 |
| tianshan-feidu | 200 |
| parry | 200 |
| strike | 200 |
| chongyang-shenzhang | 200 |
| finger | 200 |
| zhongnan-zhi | 200 |
| hand | 220 |
| qixing-shou | 220 |
| literate | 200 |
| taoism | 200 |
| martial-cognize | 180 |

#### 马钰 (Ma Yu) 自身武功 (LPC `quanzhen/ma.c`)

| 武功 | 等级 |
|------|------|
| force | 260 |
| quanzhen-xinfa | 260 |
| xuanmen-neigong | 260 |
| sword | 240 |
| qixing-jian | 240 |
| quanzhen-jian | 240 |
| whip | 220 |
| tiangang-chenfa | 220 |
| dodge | 240 |
| tianshan-feidu | 240 |
| jinyan-gong | 240 |
| parry | 240 |
| jinguan-yusuo | 240 |
| strike | 240 |
| chongyang-shenzhang | 240 |
| haotian-zhang | 240 |
| hand | 240 |
| qixing-shou | 240 |
| finger | 240 |
| zhongnan-zhi | 240 |
| literate | 240 |
| taoism | 240 |
| martial-cognize | 240 |

#### 丘处机 (Qiu Chuji) 自身武功 (LPC `quanzhen/qiu.c`)

| 武功 | 等级 |
|------|------|
| force | 240 |
| quanzhen-xinfa | 240 |
| xuanmen-neigong | 240 |
| sword | 260 |
| qixing-jian | 240 |
| tonggui-jian | 260 |
| quanzhen-jian | 260 |
| dodge | 240 |
| tianshan-feidu | 220 |
| jinyan-gong | 240 |
| parry | 240 |
| strike | 220 |
| chongyang-shenzhang | 220 |
| haotian-zhang | 220 |
| hand | 220 |
| qixing-shou | 220 |
| finger | 220 |
| zhongnan-zhi | 220 |
| literate | 240 |
| taoism | 200 |
| martial-cognize | 240 |

#### 孙不二 (Sun Bu'er) 自身武功 (LPC `quanzhen/sun.c`)

| 武功 | 等级 |
|------|------|
| force | 200 |
| quanzhen-xinfa | 200 |
| xuanmen-neigong | 200 |
| sword | 180 |
| qixing-jian | 180 |
| dodge | 200 |
| tianshan-feidu | 200 |
| parry | 200 |
| strike | 180 |
| chongyang-shenzhang | 180 |
| finger | 180 |
| zhongnan-zhi | 180 |
| whip | 200 |
| tiangang-chenfa | 200 |
| literate | 180 |
| taoism | 180 |
| martial-cognize | 160 |

#### 谭处端 (Tan Chuduan) 自身武功 (LPC `quanzhen/tan.c`)

| 武功 | 等级 |
|------|------|
| force | 240 |
| quanzhen-xinfa | 240 |
| xuanmen-neigong | 240 |
| sword | 240 |
| qixing-jian | 240 |
| quanzhen-jian | 240 |
| dodge | 220 |
| tianshan-feidu | 220 |
| jinyan-gong | 220 |
| parry | 220 |
| strike | 240 |
| chongyang-shenzhang | 240 |
| haotian-zhang | 240 |
| hand | 240 |
| qixing-shou | 240 |
| finger | 240 |
| zhongnan-zhi | 240 |
| literate | 240 |
| taoism | 240 |
| martial-cognize | 240 |

#### 王处一 (Wang Chuyi) 自身武功 (LPC `quanzhen/wangchuyi.c`)

| 武功 | 等级 |
|------|------|
| force | 240 |
| quanzhen-xinfa | 240 |
| xuanmen-neigong | 240 |
| sword | 240 |
| qixing-jian | 240 |
| quanzhen-jian | 240 |
| dodge | 220 |
| tianshan-feidu | 220 |
| parry | 220 |
| strike | 200 |
| chongyang-shenzhang | 200 |
| haotian-zhang | 200 |
| finger | 200 |
| zhongnan-zhi | 200 |
| literate | 220 |
| taoism | 220 |
| martial-cognize | 220 |

#### 不可学习 (no_teach)

- 六位均无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry` `ask_skill1` / `ask_skill2`)

- 郝大通：`破穹云蛟` 问询 → `ask_skill1()`（实现待核，`ask_functions` 抽取为 `skill1` 占位符，ex 端需核对 LPC `ask_skill1` 函数体）。
- 马钰：`玄门金锁` 问询 → `ask_skill1()`（同上）。
- 丘处机：`玉石俱焚` 问询 → `ask_skill1()`（同上）。
- 孙不二：`朝拜天罡` → `ask_skill1()`：同门弟子、`tiangang-chenfa>=1`、`gongxian>=150`、`shen>=10000`、`tiangang-chenfa>=120`、`max_neili>=1500`；授 `can_perform/tiangang-chenfa/bai`，消耗 `gongxian=150`（LPC `sun.c:146-199` 已核读）。
- 谭处端：`三花聚顶` 问询 → `ask_skill1()`（同上，实现待核）。
- 王处一：`缠字诀` → `ask_skill1()`、`定阳针` → `ask_skill2()`（同上，实现待核）。

> 郝大通/马钰/丘处机/谭处端/王处一的 `ask_*` 函数体未在此次核读范围内，`ask_functions` 抽取为 `skill1`/`skill2` 占位符，ex 端对齐时需逐一核对 LPC 文件中的 `ask_skill1`/`ask_skill2` 实现及对应 `can_perform` 键。

---

### 2.54 全真教 (Quanzhen Sect) — 全真七子之 gen=3 三位弟子 (李志常、祁志诚、尹志平)

**师父**：李志常 (Li Zhichang)、祁志诚 (Qi Zhicheng)、尹志平 (Yin Zhiping)
**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_li" / "quanzhen_qi" / "quanzhen_yin")
**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/li.c`、`qi.c`、`yin.c`

#### 加入条件 (`apprentice` 块)

- 三位均**先调用 `permit_recruit(ob)`**，失败即返回；`create_family("全真教", 3, "弟子")`，gen=3 全真七子师侄。

  分项条件：

  - **李志常**：`shen>=3000`，无内功/道学门槛。
  - **祁志诚**：`shen>=2000`，无内功/道学门槛。
  - **尹志平**：`xuanmen-neigong>=30` 或 `quanzhen-xinfa>=30`（任一）；`shen>=3000`。

#### 可学习武功 (`teach_skills`)

- 三位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 70–160）。

#### 李志常 (Li Zhichang) 自身武功 (LPC `quanzhen/li.c`)

| 武功 | 等级 |
|------|------|
| force | 160 |
| quanzhen-xinfa | 160 |
| dodge | 140 |
| tianshan-feidu | 140 |
| parry | 140 |
| sword | 140 |
| qixing-jian | 140 |
| quanzhen-jian | 140 |
| finger | 120 |
| zhongnan-zhi | 120 |
| strike | 120 |
| chongyang-shenzhang | 120 |
| literate | 150 |
| taoism | 150 |
| martial-cognize | 100 |

#### 祁志诚 (Qi Zhicheng) 自身武功 (LPC `quanzhen/qi.c`)

| 武功 | 等级 |
|------|------|
| force | 120 |
| quanzhen-xinfa | 120 |
| dodge | 100 |
| tianshan-feidu | 100 |
| parry | 100 |
| sword | 120 |
| qixing-jian | 120 |
| finger | 100 |
| zhongnan-zhi | 100 |
| strike | 100 |
| chongyang-shenzhang | 100 |
| literate | 100 |
| taoism | 100 |
| martial-cognize | 60 |

#### 尹志平 (Yin Zhiping) 自身武功 (LPC `quanzhen/yin.c`)

| 武功 | 等级 |
|------|------|
| force | 160 |
| quanzhen-xinfa | 160 |
| xuanmen-neigong | 160 |
| sword | 160 |
| qixing-jian | 160 |
| quanzhen-jian | 160 |
| dodge | 140 |
| tianshan-feidu | 140 |
| parry | 140 |
| strike | 140 |
| chongyang-shenzhang | 140 |
| finger | 160 |
| zhongnan-zhi | 160 |
| literate | 140 |
| taoism | 140 |
| martial-cognize | 140 |

#### 不可学习 (no_teach)

- 三位均无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry` `ask_skill1` / `ask_skill2` / `ask_skill3`)

- 李志常、祁志诚：无特殊问询，无绝招授予。
- 尹志平：`剑指南山` → `ask_skill1()`、`群星璀璨` → `ask_skill2()`、`三连环` → `ask_skill3()`（`ask_functions` 抽取为 `skill1`/`skill2`/`skill3` 占位符，ex 端需核对 LPC 实现）。

---

### 2.55 全真教 (Quanzhen Sect) — 全真七子之 gen=4 两位弟子 (姬清虚、皮清玄)

**师父**：姬清虚 (Ji Qingxu)、皮清玄 (Pi Qingxuan)
**位置**：全真教重阳宫（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "quanzhen_ji" / "quanzhen_pi")
**LPC 源码**：`/c/files/git/mud/kungfu/class/quanzhen/ji.c`、`pi.c`

#### 加入条件 (`apprentice` 块)

- 两位均**无自定义 `attempt_apprentice` 中的 `permit_recruit` 调用**：`attempt_apprentice` 直接输出拒绝文案并 `return`，**不收任何徒弟**：

  - 姬清虚：`command("shy")`；`command("say 对…对不起。我也是刚入门不久。")`；`return;`。
  - 皮清玄：`command("ah")`；`command("say 我…我也才刚拜师不久，怎能收徒。")`；`return;`。

> 两位为 gen=4 新入门弟子，`create_family("全真教", 4, "弟子")`，属于「名义上的 F_MASTER」但不实际收徒。ex 端 `apprentice` 块应标记为不可收徒（或走 `permit_recruit` 默认门控后被拒）。

#### 可学习武功 (`teach_skills`)

- 两位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 20–60）。

#### 姬清虚 (Ji Qingxu) 自身武功 (LPC `quanzhen/ji.c`)

| 武功 | 等级 |
|------|------|
| force | 60 |
| quanzhen-xinfa | 60 |
| dodge | 50 |
| tianshan-feidu | 50 |
| parry | 50 |
| sword | 50 |
| qixing-jian | 50 |
| finger | 40 |
| zhongnan-zhi | 40 |
| literate | 50 |
| taoism | 50 |
| martial-cognize | 20 |

#### 皮清玄 (Pi Qingxuan) 自身武功 (LPC `quanzhen/pi.c`)

| 武功 | 等级 |
|------|------|
| force | 60 |
| quanzhen-xinfa | 60 |
| dodge | 50 |
| tianshan-feidu | 50 |
| parry | 50 |
| sword | 50 |
| qixing-jian | 50 |
| finger | 40 |
| zhongnan-zhi | 40 |
| literate | 50 |
| taoism | 50 |
| martial-cognize | 20 |

#### 不可学习 (no_teach)

- 两位均无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry`)

- 姬清虚、皮清玄：`ask_functions` 抽取为 `skill1` 占位符（`inquiry_topics` 分别为 `破穹云蛟`、`玄门金锁`），但 `attempt_apprentice` 不收徒，ex 端对齐时需确认是否应开放问询绝招。

---
