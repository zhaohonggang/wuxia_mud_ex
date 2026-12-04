### 2.150 慕容世家 (Murong Sect) — 慕容博 (Murong Bo)

**师父**：慕容博
**位置**：燕子坞（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）
**LPC 源码**：`/c/files/git/mud/kungfu/class/murong/murongbo.c`

#### 加入条件 (`apprentice` 块)

- LPC `murong/murongbo.c` 自定义 `attempt_apprentice`（非 null），`permit_recruit_first=true`：先 `permit_recruit(ob)`，失败直接 return；再按顺序检查：shen > -36000 拒绝（「我慕容博向来不与你们这些所谓正道人士交往。」）、combat_exp < 500000 拒绝、douzhuan-xingyi < 130 拒绝、murong-xinfa < 120 拒绝、dodge < 200 拒绝，达标后 `haha`、`pat`、`recruit` 并广播「慕容博大喜：我们慕容家真是英才迭出，复国有望啊！」
  UCL: 无独立 `characters` 块，无 `teach`、`apprentice`、`inquiries` 块。
  门神：阴面门派（shen <= -36000 方可），江湖经验 >= 500,000，斗转星移 >= 130，慕容心法 >= 120，躲闪 >= 200。收徒后无 class 强制。

> 慕容博为慕容世家 gen=15 庄主（男性）。**收徒**（阴面：shen <= -36000，exp >= 500000，douzhuan-xingyi >= 130，murong-xinfa >= 120，dodge >= 200）。UCL 无 `teach` 块，不授常规武功；无 `no_teach`。绝招通过 LPC accept_ask / `teach_pfm` 授予：斗转星移/七星指穴/幽冥剑气/金刚剑气/参合剑气（各需 gongxian + shen 门控）；另给「琥珀神环」（give_item，master_id）+ 开放「历练/历炼/锻炼」任务。自身武功 52 项（见下表）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块（UCL 无独立 `characters` 块），不授常规武功。

#### 慕容博 (UCL 无独立 ID) 自身武功 (LPC `murong/murongbo.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 280 |
| literate (读书写字) | 220 |
| jingluo-xue (经络学) | 220 |
| unarmed (拳脚) | 260 |
| cuff (拳法) | 280 |
| finger (指法) | 280 |
| strike (掌法) | 260 |
| hand (手法) | 260 |
| claw (爪法) | 260 |
| club (基本棍法) | 260 |
| sword (剑法) | 280 |
| blade (刀法) | 260 |
| staff (杖法) | 260 |
| dodge (轻功) | 260 |
| parry (招架) | 300 |
| banruo-zhang (般若掌) | 240 |
| cibei-dao (慈悲刀) | 240 |
| damo-jian (达摩剑) | 240 |
| fengyun-shou (风云手) | 240 |
| fumo-jian (伏魔剑) | 240 |
| hunyuan-yiqi (混元一气功) | 240 |
| shaolin-xinfa (少林心法) | 240 |
| jingang-quan (大金刚拳) | 240 |
| longzhua-gong (龙爪功) | 240 |
| luohan-quan (罗汉拳) | 240 |
| nianhua-zhi (拈花指) | 240 |
| pudu-zhang (普渡杖) | 240 |
| qianye-shou (千叶掌) | 240 |
| sanhua-zhang (散花掌) | 240 |
| riyue-bian (日月鞭法) | 240 |
| shaolin-shenfa (少林身法) | 240 |
| weituo-gun (韦陀棍) | 240 |
| wuchang-zhang (无常杖) | 240 |
| xiuluo-dao (修罗刀) | 240 |
| yingzhua-gong (鹰爪功) | 240 |
| yizhi-chan (一指禅) | 240 |
| zui-gun (少林醉棍) | 240 |
| wudang-jian (武当剑) | 240 |
| xunlei-jian (迅雷剑) | 240 |
| quanzhen-jian (全真剑) | 260 |
| jidian-jian (疾电剑法) | 260 |
| hanmei-jian (寒梅剑法) | 260 |
| baxian-jian (八仙剑) | 260 |
| emei-jian (峨嵋剑) | 260 |
| kunlun-jian (昆仑剑) | 260 |
| songfeng-jian (松风剑法) | 260 |
| huashan-jian (华山剑法) | 260 |
| yunhe-jian (云鹤七剑) | 260 |
| zihui-xinfa (紫会心法) | 280 |
| murong-xinfa (慕容心法) | 280 |
| douzhuan-xingyi (斗转星移) | 300 |
| beidou-xianzong (北斗纵宗) | 280 |
| canhe-zhi (参合指) | 280 |
| qixing-quan (七星拳) | 280 |
| murong-jian (慕容剑法) | 280 |
| longcheng-shendao (龙城神刀) | 260 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

（通过 LPC `accept_ask` / `MASTER_D->teach_pfm` 授予，非 UCL `inquiries` 块）

  1. `斗转星移` → `MASTER_D->teach_pfm` 授予 `can_perform/douzhuan-xingyi/yi`，「斗转星移」，douzhuan-xingyi>=160, zihui-xinfa>=180, force>=160, gongxian=900, shen<=-60000
  2. `七星指穴` → `MASTER_D->teach_pfm` 授予 `can_perform/canhe-zhi/zhi`，「七星指穴」，canhe-zhi>=140, dodge>=140, force>=140, gongxian=600, shen<=-75000
  3. `幽冥剑气` → `MASTER_D->teach_pfm` 授予 `can_perform/canhe-zhi/you`，「幽冥剑气」，canhe-zhi>=140, force>=150, gongxian=800, shen<=-80000
  4. `金刚剑气` → `MASTER_D->teach_pfm` 授予 `can_perform/canhe-zhi/jin`，「金刚剑气」，canhe-zhi>=160, force>=160, gongxian=1000, shen<=-95000
  5. `参合剑气` → `MASTER_D->teach_pfm` 授予 `can_perform/canhe-zhi/canhe`，「参合剑气」，canhe-zhi>=160, force>=180, gongxian=1200, shen<=-130000
  6. `琥珀神环` → `MASTER_D->give_item` 授予「琥珀神环」（HUPO，独占），master_id=1，zihui-xinfa>=180, shen<=-50000
  7. `历练/历炼/锻炼` → `QUEST_D->accept_ask` 开放历练任务，酌情奖励

---

### 2.151 慕容世家 (Murong Sect) — 慕容复 (Murong Fu)

**师父**：慕容复
**位置**：燕子坞（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）
**LPC 源码**：`/c/files/git/mud/kungfu/class/murong/murongfu.c`

#### 加入条件 (`apprentice` 块)

- LPC `murong/murongfu.c` 自定义 `attempt_apprentice`（非 null），`permit_recruit_first=true`：先 `permit_recruit(ob)`，失败直接 return；再检查 shen > 0 拒绝（「我慕容世家向来不和你们这些所谓正道人士交往。」），达标后 `nod`、`say` 同意、`recruit`。
  UCL: 无独立 `characters` 块，无 `teach`、`apprentice`、`inquiries` 块。
  门神：阴面门派（shen <= 0 方可），无 min_exp/技能额外门控（permit_recruit 通过即可）。收徒后无 class 强制。

> 慕容复为慕容世家 gen=16 传人（男性）。**收徒**（阴面：shen <= 0，permit_recruit 通过即可）。UCL 无 `teach` 块，不授常规武功；无 `no_teach`。绝招通过 LPC accept_ask / `teach_pfm` 授予：摘星式/剑转七星/风雨交加（各需 gongxian + shen 门控）。自身武功 14 项（见下表）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块（UCL 无独立 `characters` 块），不授常规武功。

#### 慕容复 (UCL 无独立 ID) 自身武功 (LPC `murong/murongfu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| literate (读书写字) | 140 |
| cuff (拳法) | 180 |
| sword (剑法) | 180 |
| blade (刀法) | 180 |
| dodge (轻功) | 180 |
| parry (招架) | 200 |
| murong-xinfa (慕容心法) | 180 |
| douzhuan-xingyi (斗转星移) | 200 |
| beidou-xianzong (北斗纵宗) | 180 |
| qixing-quan (七星拳) | 180 |
| murong-jian (慕容剑法) | 180 |
| martial-cognize (武学修养) | 140 |
| longcheng-shendao (龙城神刀) | 180 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

（通过 LPC `accept_ask` / `MASTER_D->teach_pfm` 授予，非 UCL `inquiries` 块）

  1. `摘星式` → `MASTER_D->teach_pfm` 授予 `can_perform/qixing-quan/zhai`，「摘星式」，qixing-quan>=40, gongxian=140, shen<=-4000
  2. `剑转七星` → `MASTER_D->teach_pfm` 授予 `can_perform/murong-jian/xing`，「剑转七星」，murong-jian>=40, gongxian=200, shen<=-6000
  3. `风雨交加` → `MASTER_D->teach_pfm` 授予 `can_perform/longcheng-shendao/feng`，「风雨交加」，longcheng-shendao>=80, force>=90, gongxian=320, shen<=-9000

---
