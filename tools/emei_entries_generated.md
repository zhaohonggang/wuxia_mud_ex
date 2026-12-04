### 2.56 峨嵋派 (Emei Sect) — 风陵师太

**师父**：风陵师太 (Fengling Shitai)
**位置**：峨嵋派金顶（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "emei_fengling")
**LPC 源码**：`/c/files/git/mud/kungfu/class/emei/fengling.c`

#### 加入条件 (`apprentice` 块)

- LPC `fengling.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`shen>=30000`、`combat_exp>=500000`、`mahayana>=150`、`linji-zhuang>=150`；
  满足后改法名 `灭`+`name[1..1]`，`NAME_D` 映射后 `command("recruit ...")`。

> LPC `fengling.c:105-125`。风陵为峨嵋派第二代掌门人，收徒门槛为峨嵋派 NPC 中最高（shen>=30000，exp>=500000），且要求 `mahayana` 和 `linji-zhuang` 均 >=150。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块：LPC `fengling.c` 不开放 `teach_skills` 教学表，玩家只能向其学习自身已有武功（见下表），绝招另走 `ask_*` 管道。

#### 风陵师太 (emei_fengling) 自身武功 (LPC `fengling.c:28-70`)

| 武功 | 等级 |
|------|------|
| force (内功) | 320 |
| emei-xinfa (峨嵋心法) | 300 |
| emei-jiuyang (峨嵋九阳功) | 320 |
| linji-zhuang (临济十二庄) | 320 |
| dodge (轻功) | 300 |
| zhutian-bu (柱天步) | 300 |
| finger (指法) | 300 |
| tiangang-zhi (天罡指) | 300 |
| hand (手法) | 300 |
| jieshou-jiushi (接手九式) | 300 |
| strike (掌法) | 320 |
| jinding-zhang (金顶绵掌) | 300 |
| piaoxue-zhang (飘雪掌) | 320 |
| sixiang-zhang (四象掌) | 300 |
| sword (剑法) | 320 |
| huifeng-jian (回风剑) | 320 |
| emei-jian (峨嵋剑) | 300 |
| blade (刀法) | 300 |
| yanxing-dao (雁行刀) | 300 |
| parry (招架) | 300 |
| martial-cognize (武学修养) | 300 |
| literate (读书写字) | 280 |
| mahayana (大乘涅磐功) | 300 |
| buddhism (佛学) | 300 |

#### 不可学习 (no_teach)

- `emei-jiuyang (峨嵋九阳功)`（“这峨嵋九阳功乃残缺不全的九阳神功，临济十二庄胜之千倍，你还是学它好了。」）。

#### 绝招授予 (`ask_skill1` / `ask_skill2`)

- 风陵师太开放 2 项绝招授予，均要求 `family/master_id` 等于本 NPC id（仅其直属弟子可学）：

  1. `云海明灯` → `ask_skill1()`：同门弟子且 `master_id` 匹配、`piaoxue-zhang>=1`、`gongxian>=1800`、`force>=200`、`max_neili>=2000`、`piaoxue-zhang>=150`、`shen>=40000`；授 `can_perform/piaoxue-zhang/yun`，消耗 `gongxian=1800`。
  2. `佛光普照` → `ask_skill2()`：同门弟子且 `master_id` 匹配、`piaoxue-zhang>=1`、`gongxian>=2200`、`force>=300`、`max_neili>=3500`、`piaoxue-zhang>=180`、`shen>=40000`；授 `can_perform/piaoxue-zhang/zhao`，消耗 `gongxian=2200`。

> 2 项绝招均基于 `piaoxue-zhang`（飘雪穿云掌），`gongxian` 消耗 1800–2200，`shen>=40000`，`max_neili>=2000/3500`。UCL `inquiries` 中如有对应条目，需核对 `perform_id` 与技能名是否交叉。

---

### 2.57 峨嵋派 (Emei Sect) — 郭襄

**师父**：郭襄 (Guo Xiang)
**位置**：峨嵋派金顶（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "emei_guoxiang")
**LPC 源码**：`/c/files/git/mud/kungfu/class/emei/guoxiang.c`

#### 加入条件 (`apprentice` 块)

- LPC `guoxiang.c` 自定义 `attempt_apprentice(object ob)`，**不调用 `permit_recruit`，直接拒绝**：
  `command("say 我不收徒，你还是找别人吧。")`；`return;`。

> LPC `guoxiang.c:110-114`。郭襄为峨嵋派开山祖师（gen=0），属于「名义上的 F_MASTER」但不实际收徒。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 280–320）。

#### 郭襄 (emei_guoxiang) 自身武功 (LPC `guoxiang.c:28-70`)

| 武功 | 等级 |
|------|------|
| force (内功) | 320 |
| emei-xinfa (峨嵋心法) | 300 |
| emei-jiuyang (峨嵋九阳功) | 320 |
| linji-zhuang (临济十二庄) | 320 |
| dodge (轻功) | 300 |
| zhutian-bu (柱天步) | 300 |
| finger (指法) | 300 |
| tiangang-zhi (天罡指) | 300 |
| hand (手法) | 300 |
| jieshou-jiushi (接手九式) | 300 |
| strike (掌法) | 320 |
| jinding-zhang (金顶绵掌) | 300 |
| piaoxue-zhang (飘雪掌) | 320 |
| sixiang-zhang (四象掌) | 300 |
| sword (剑法) | 320 |
| huifeng-jian (回风剑) | 320 |
| emei-jian (峨嵋剑) | 300 |
| blade (刀法) | 300 |
| yanxing-dao (雁行刀) | 300 |
| parry (招架) | 300 |
| martial-cognize (武学修养) | 300 |
| literate (读书写字) | 280 |
| mahayana (大乘涅磐功) | 300 |
| buddhism (佛学) | 300 |

#### 不可学习 (no_teach)

- 无 `no_teach`。

#### 绝招授予 / 杂项问询 (`inquiry`)

- 郭襄：无 `ask_*` 函数，无绝招授予。`inquiry` 中包含 `剃度`/`出家`（均指向「要剃度找静玄。」）、`云海明灯`/`佛光普照` 等话题，但对应函数由风陵师太实现，非郭襄自身。

---

### 2.58 峨嵋派 (Emei Sect) — 峨嵋第四代十位师太 (静和、静慧、静迦、静空、静闲、静心、静虚、静玄、静照、静真)

**师父**：静和师太 (Jing He)、静慧师太 (Jing Hui)、静迦师太 (Jing Jia)、静空师太 (Jing Kong)、静闲师太 (Jing Xian)、静心师太 (Jing Xin)、静虚师太 (Jing Xu)、静玄师太 (Jing Xuan)、静照师太 (Jing Zhao)、静真师太 (Jing Zhen)
**位置**：峨嵋派内部场景（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "emei_he" … "emei_zhen")
**LPC 源码**：`/c/files/git/mud/kungfu/class/emei/he.c`、`hui.c`、`jia.c`、`kong.c`、`xian.c`、`xin.c`、`xu.c`、`xuan.c`、`zhao.c`、`zhen.c`

#### 加入条件 (`apprentice` 块)

- 十位均**先调用 `permit_recruit(ob)`**，失败即返回；`create_family("峨嵋派", 4, "弟子")`，gen=4 峨嵋第四代。
  进一步要求：`shen>=1000`、`mahayana>=50`（二者缺一不可）；满足后 `command("recruit ...")` 收徒。

#### 可学习武功 (`teach_skills`)

- 十位均无 `teach` 块，仅自身 `set_skill` 武功（见下表，等级 70–160）。

#### 静和师太 (Jing He) 自身武功 (LPC `emei/he.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| emei-xinfa (峨嵋心法) | 180 |
| linji-zhuang (临济十二庄) | 150 |
| dodge (轻功) | 160 |
| zhutian-bu (柱天步) | 160 |
| strike (掌法) | 160 |
| sixiang-zhang (四象掌) | 160 |
| jinding-zhang (金顶绵掌) | 160 |
| finger (指法) | 160 |
| tiangang-zhi (天罡指) | 160 |
| hand (手法) | 160 |
| jieshou-jiushi (接手九式) | 160 |
| parry (招架) | 160 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 200 |
| buddhism (佛学) | 200 |
| martial-cognize (武学修养) | 100 |

#### 静慧师太 (Jing Hui) 自身武功 (LPC `emei/hui.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| emei-xinfa (峨嵋心法) | 180 |
| linji-zhuang (临济十二庄) | 150 |
| dodge (轻功) | 160 |
| zhutian-bu (柱天步) | 160 |
| strike (掌法) | 160 |
| sixiang-zhang (四象掌) | 160 |
| jinding-zhang (金顶绵掌) | 160 |
| finger (指法) | 160 |
| tiangang-zhi (天罡指) | 160 |
| hand (手法) | 160 |
| jieshou-jiushi (接手九式) | 160 |
| parry (招架) | 160 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 200 |
| buddhism (佛学) | 200 |
| martial-cognize (武学修养) | 100 |

#### 静迦师太 (Jing Jia) 自身武功 (LPC `emei/jia.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| emei-xinfa (峨嵋心法) | 180 |
| linji-zhuang (临济十二庄) | 150 |
| dodge (轻功) | 160 |
| zhutian-bu (柱天步) | 160 |
| strike (掌法) | 160 |
| sixiang-zhang (四象掌) | 160 |
| jinding-zhang (金顶绵掌) | 160 |
| finger (指法) | 160 |
| tiangang-zhi (天罡指) | 160 |
| hand (手法) | 160 |
| jieshou-jiushi (接手九式) | 160 |
| parry (招架) | 160 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 200 |
| buddhism (佛学) | 200 |
| martial-cognize (武学修养) | 100 |

#### 静空师太 (Jing Kong) 自身武功 (LPC `emei/kong.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| emei-xinfa (峨嵋心法) | 180 |
| linji-zhuang (临济十二庄) | 150 |
| dodge (轻功) | 160 |
| zhutian-bu (柱天步) | 160 |
| strike (掌法) | 160 |
| sixiang-zhang (四象掌) | 160 |
| jinding-zhang (金顶绵掌) | 160 |
| finger (指法) | 160 |
| tiangang-zhi (天罡指) | 160 |
| hand (手法) | 160 |
| jieshou-jiushi (接手九式) | 160 |
| parry (招架) | 160 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 200 |
| buddhism (佛学) | 200 |
| martial-cognize (武学修养) | 100 |

#### 静闲师太 (Jing Xian) 自身武功 (LPC `emei/xian.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| emei-xinfa (峨嵋心法) | 180 |
| linji-zhuang (临济十二庄) | 150 |
| dodge (轻功) | 160 |
| zhutian-bu (柱天步) | 160 |
| strike (掌法) | 160 |
| sixiang-zhang (四象掌) | 160 |
| jinding-zhang (金顶绵掌) | 160 |
| finger (指法) | 160 |
| tiangang-zhi (天罡指) | 160 |
| hand (手法) | 160 |
| jieshou-jiushi (接手九式) | 160 |
| parry (招架) | 160 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 200 |
| buddhism (佛学) | 200 |
| martial-cognize (武学修养) | 100 |

#### 静心师太 (Jing Xin) 自身武功 (LPC `emei/xin.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| emei-xinfa (峨嵋心法) | 180 |
| linji-zhuang (临济十二庄) | 150 |
| dodge (轻功) | 160 |
| zhutian-bu (柱天步) | 160 |
| strike (掌法) | 160 |
| sixiang-zhang (四象掌) | 160 |
| jinding-zhang (金顶绵掌) | 160 |
| finger (指法) | 160 |
| tiangang-zhi (天罡指) | 160 |
| hand (手法) | 160 |
| jieshou-jiushi (接手九式) | 160 |
| parry (招架) | 160 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 200 |
| buddhism (佛学) | 200 |
| martial-cognize (武学修养) | 100 |

#### 静虚师太 (Jing Xu) 自身武功 (LPC `emei/xu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| emei-xinfa (峨嵋心法) | 180 |
| linji-zhuang (临济十二庄) | 150 |
| dodge (轻功) | 160 |
| zhutian-bu (柱天步) | 160 |
| strike (掌法) | 160 |
| sixiang-zhang (四象掌) | 160 |
| jinding-zhang (金顶绵掌) | 160 |
| finger (指法) | 160 |
| tiangang-zhi (天罡指) | 160 |
| hand (手法) | 160 |
| jieshou-jiushi (接手九式) | 160 |
| parry (招架) | 160 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 200 |
| buddhism (佛学) | 200 |
| martial-cognize (武学修养) | 100 |

#### 静玄师太 (Jing Xuan) 自身武功 (LPC `emei/xuan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| emei-xinfa (峨嵋心法) | 180 |
| linji-zhuang (临济十二庄) | 150 |
| dodge (轻功) | 160 |
| zhutian-bu (柱天步) | 160 |
| strike (掌法) | 160 |
| sixiang-zhang (四象掌) | 160 |
| jinding-zhang (金顶绵掌) | 160 |
| finger (指法) | 160 |
| tiangang-zhi (天罡指) | 160 |
| hand (手法) | 160 |
| jieshou-jiushi (接手九式) | 160 |
| parry (招架) | 160 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 200 |
| buddhism (佛学) | 200 |
| martial-cognize (武学修养) | 100 |

#### 静照师太 (Jing Zhao) 自身武功 (LPC `emei/zhao.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| emei-xinfa (峨嵋心法) | 160 |
| linji-zhuang (临济十二庄) | 120 |
| dodge (轻功) | 140 |
| zhutian-bu (柱天步) | 140 |
| strike (掌法) | 140 |
| sixiang-zhang (四象掌) | 140 |
| jinding-zhang (金顶绵掌) | 140 |
| finger (指法) | 140 |
| tiangang-zhi (天罡指) | 140 |
| hand (手法) | 140 |
| jieshou-jiushi (接手九式) | 140 |
| parry (招架) | 140 |
| sword (剑法) | 160 |
| emei-jian (峨嵋剑) | 160 |
| blade (刀法) | 160 |
| yanxing-dao (雁行刀) | 160 |
| literate (读书写字) | 180 |
| mahayana (大乘涅磐功) | 180 |
| buddhism (佛学) | 180 |
| martial-cognize (武学修养) | 180 |

#### 静真师太 (Jing Zhen) 自身武功 (LPC `emei/zhen.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| emei-xinfa (峨嵋心法) | 160 |
| linji-zhuang (临济十二庄) | 120 |
| dodge (轻功) | 140 |
| zhutian-bu (柱天步) | 140 |
| strike (掌法) | 140 |
| sixiang-zhang (四象掌) | 140 |
| jinding-zhang (金顶绵掌) | 140 |
| finger (指法) | 140 |
| tiangang-zhi (天罡指) | 140 |
| hand (手法) | 140 |
| jieshou-jiushi (接手九式) | 140 |
| parry (招架) | 140 |
| sword (剑法) | 160 |
| emei-jian (峨嵋剑) | 160 |
| blade (刀法) | 160 |
| yanxing-dao (雁行刀) | 160 |
| literate (读书写字) | 180 |
| mahayana (大乘涅磐功) | 180 |
| buddhism (佛学) | 180 |
| martial-cognize (武学修养) | 180 |

#### 不可学习 (no_teach)

- 十位均 `no_teach` 仅 `linji-zhuang`（“想学临济十二庄找我师父去。」）。

#### 绝招授予 / 杂项问询 (`inquiry` `ask_me`)

- 十位均开放 `剃度`、`出家` 两项问询（`for_join` 类型，用于新手入门流程），无绝招授予，无 `ask_*` 函数。

> 十位师太的 `attempt_apprentice` 完全相同，差异仅在各自 `set_skill` 等级上。`linji-zhuang` 被统一屏蔽，指引玩家向掌门人（风陵师太或郭襄）学习。

---

### 2.59 峨嵋派 (Emei Sect) — 周芷若

**师父**：周芷若 (Zhou Zhiruo)
**位置**：峨嵋派内部场景（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "emei_zhou")
**LPC 源码**：`/c/files/git/mud/kungfu/class/emei/zhou.c`

#### 加入条件 (`apprentice` 块)

- LPC `zhou.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；
  进一步要求：`int>=45`（峨嵋派 NPC 中最高悟性门槛，与 王重阳/int>=35 相比更高）；
  满足后 `command("recruit ...")` 收徒，无 shen/exp/内功门槛。

> LPC `zhou.c:169-182`。周芷若为峨嵋派第四代掌门弟子（gen=4），收徒仅看悟性 int>=45，不设 shen/exp 门槛。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，29 项，等级 100–260）。

#### 周芷若 (emei_zhou) 自身武功 (LPC `zhou.c:42-101`)

| 武功 | 等级 |
|------|------|
| force (内功) | 260 |
| emei-xinfa (峨嵋心法) | 180 |
| yijin-duangu (易筋锻骨) | 260 |
| linji-zhuang (临济十二庄) | 200 |
| dodge (轻功) | 260 |
| shexing-lifan (蛇行狸翻) | 260 |
| zhutian-bu (柱天步) | 180 |
| finger (指法) | 180 |
| tiangang-zhi (天罡指) | 180 |
| hand (手法) | 180 |
| jieshou-jiushi (接手九式) | 180 |
| strike (掌法) | 260 |
| jinding-zhang (金顶绵掌) | 180 |
| sixiang-zhang (四象掌) | 180 |
| cuixin-zhang (催心掌) | 260 |
| claw (爪法) | 260 |
| jiuyin-baiguzhao (九阴白骨爪) | 260 |
| whip (鞭法) | 260 |
| yinlong-bian (银龙鞭法) | 260 |
| sword (剑法) | 180 |
| emei-jian (峨嵋剑) | 180 |
| yitian-jian (倚天剑) | 180 |
| blade (刀法) | 180 |
| yanxing-dao (雁行刀) | 180 |
| parry (招架) | 260 |
| martial-cognize (武学修养) | 200 |
| literate (读书写字) | 200 |
| mahayana (大乘涅磐功) | 100 |
| buddhism (佛学) | 100 |

#### 不可学习 (no_teach)

- 周芷若 `no_teach` 共 6 项：
  - `linji-zhuang`（“想学临济十二庄找我师父去。」）
  - `shexing-lifan`（“蛇行狸翻？这也是种武功吗？」）
  - `yijin-duangu`（“你说的那是什么啊？」）
  - `cuixin-zhang`（“催心掌？听名字怪吓人的，这样的武功我可不会。」）
  - `jiuyin-baiguzhao`（“九阴白骨爪？这是什么武功啊？」）
  - `yinlong-bian`（“我只会剑法和刀法，鞭法师父从来没教过我。」）

> 6 项 `no_teach` 均源自 LPC `no_teach` 映射中的幽默文案，ex 端应如实保留这些文案而非简化。

#### 绝招授予 / 杂项问询 (`inquiry`)

- 周芷若：无 `ask_*` 函数，无绝招授予。`inquiry` 中包含 `剃度`/`出家`/`还俗`/`张无忌`/`赵敏`/`倚天剑`/`屠龙刀`/`灭绝师太`/`九阴真经` 等多项纯文回答，均不授武功。

---
