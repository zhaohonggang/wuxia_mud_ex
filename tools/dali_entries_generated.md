### 2.76 段氏皇族 (Dali Royal Family) — 褚万里

**师父**：褚万里 (Chu Wanli)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_chu")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/chu.c`

#### 加入条件 (`apprentice` 块)

- LPC `chu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后直接拒绝：`command("shake")` + `command("say 世子殿下何需如此，只要有事吩咐在下一声便是。")`；不收任何徒弟。

> 褚万里为段氏皇族家臣（gen=15），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 80–140）。

#### 褚万里 (duan_chu) 自身武功 (LPC `chu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| duanshi-xinfa (段氏心法) | 120 |
| dodge (轻功) | 120 |
| tiannan-bu (天南步) | 120 |
| cuff (拳法) | 120 |
| jinyu-quan (金玉拳) | 120 |
| strike (掌法) | 120 |
| wuluo-zhang (五罗掌) | 120 |
| whip (鞭法) | 140 |
| feifeng-bian (飞凤鞭法) | 140 |
| parry (招架) | 120 |
| literate (读书写字) | 80 |
| martial-cognize (武学修养) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`)

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.77 段氏皇族 (Dali Royal Family) — 刀白凤

**师父**：刀白凤 (Dao Baifeng)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_daobf")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/daobf.c`

#### 加入条件 (`apprentice` 块)

- LPC `daobf.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command("sigh")` + `command("say 我早已看破红尘，你又来烦我做甚？")`；若弟子为女性，进一步说 `command("say 待他日你功力深厚，我倒是可以传你一套鞭法。")`；不收任何徒弟。

> 刀白凤为段氏皇族王妃（gen=15，女性），不收徒弟，但对女性弟子敞开鞭法传授之门。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，19 项，等级 100–240）。

#### 刀白凤 (duan_daobf) 自身武功 (LPC `daobf.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 160 |
| duanshi-xinfa (段氏心法) | 100 |
| kurong-changong (枯荣禅功) | 160 |
| dodge (轻功) | 160 |
| tiannan-bu (天南步) | 160 |
| cuff (拳法) | 140 |
| jinyu-quan (金玉拳) | 140 |
| strike (掌法) | 140 |
| wuluo-zhang (五罗掌) | 140 |
| sword (剑法) | 120 |
| duanjia-jian (段家剑) | 120 |
| whip (鞭法) | 160 |
| feifeng-bian (飞凤鞭法) | 160 |
| finger (指法) | 120 |
| qiantian-zhi (乾天指法) | 120 |
| parry (招架) | 240 |
| buddhism (佛学) | 200 |
| literate (读书写字) | 200 |
| martial-cognize (武学修养) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`) / `recognize_apprentice`

- `recognize_apprentice` 单独开放 `whip`/`feifeng-bian` 学习权限，要求 段氏皇族 家族且女性，`combat_exp>=30000`。

  1. `凤栖于梧` → `ask_skill1()`（`feifeng-bian/xi`）

---

### 2.78 段氏皇族 (Dali Royal Family) — 段正淳

**师父**：段正淳 (Duan Zhengchun)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_duanzc")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/duanzc.c`

#### 加入条件 (`apprentice` 块)

- LPC `duanzc.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；满足后 `command("nod")` + `command("say 我就收下你，望你好好学习我段家武技，将来有所作为。")` + `command("recruit " + ob->query("id"))` 收徒。

> 段正淳为段氏皇族传人（gen=15），`attempt_apprentice` 直接 `recruit` 收徒，无额外门槛（除先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，18 项，等级 180–240）。

#### 段正淳 (duan_duanzc) 自身武功 (LPC `duanzc.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| duanshi-xinfa (段氏心法) | 220 |
| dodge (轻功) | 200 |
| tiannan-bu (天南步) | 200 |
| cuff (拳法) | 220 |
| jinyu-quan (金玉拳) | 220 |
| strike (掌法) | 220 |
| wuluo-zhang (五罗掌) | 220 |
| sword (剑法) | 220 |
| staff (杖法) | 220 |
| duanjia-jian (段家剑) | 220 |
| finger (指法) | 200 |
| qiantian-zhi (乾天指法) | 200 |
| yiyang-zhi (一阳指诀) | 200 |
| parry (招架) | 220 |
| jingluo-xue (经络学) | 180 |
| literate (读书写字) | 240 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`)

  1. `乾阳神指` → `ask_skill1()`（`qiantian-zhi/zhi`）
  2. `风云变幻` → `ask_skill2()`（`wuluo-zhang/bian`）
  3. `金玉满堂` → `ask_skill3()`（`jinyu-quan/man`）
  4. `惊天一剑` → `ask_skill4()`（`duanjia-jian/jing`）

---

### 2.79 段氏皇族 (Dali Royal Family) — 段正明

**师父**：段正明 (Duan Zhengming)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_duanzm")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/duanzm.c`

#### 加入条件 (`apprentice` 块)

- LPC `duanzm.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，失败即返回；进一步要求：`shen>=50000`；`duanshi-xinfa>=100`；`combat_exp>=400000`；满足后 `command("recruit " + ob->query("id"))` 收徒。

> 段正明为段氏皇族传人（gen=15），收徒门槛较高（shen>=50000，duanshi-xinfa>=100，exp>=400000，需先通过 `permit_recruit`）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，20 项，等级 240–280）。

#### 段正明 (duan_duanzm) 自身武功 (LPC `duanzm.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 280 |
| duanshi-xinfa (段氏心法) | 280 |
| kurong-changong (枯荣禅功) | 240 |
| dodge (轻功) | 240 |
| tiannan-bu (天南步) | 240 |
| cuff (拳法) | 240 |
| jinyu-quan (金玉拳) | 240 |
| strike (掌法) | 240 |
| wuluo-zhang (五罗掌) | 240 |
| sword (剑法) | 240 |
| staff (杖法) | 240 |
| duanjia-jian (段家剑) | 240 |
| finger (指法) | 280 |
| qiantian-zhi (乾天指法) | 260 |
| yiyang-zhi (一阳指诀) | 280 |
| parry (招架) | 240 |
| jingluo-xue (经络学) | 280 |
| buddhism (佛学) | 260 |
| literate (读书写字) | 260 |
| martial-cognize (武学修养) | 260 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) + 问询 (`maijing1`/`maijing2`)

  1. `五绝连环` → `ask_skill1()`（`duanjia-jian/lian`）
  2. `起死回生` → `ask_skill2()`（`yiyang-zhi/heal`）
  3. `神指点穴` → `ask_skill3()`（`yiyang-zhi/dian`）
  4. `一指乾坤` → `ask_skill4()`（`yiyang-zhi/qian`）
  5. `王叔和脉经` → `ask_maijing1()`（`— (maijing 问询，非武功授予)`）
  6. `玉颧神脉经` → `ask_maijing2()`（`— (majing 问询，非武功授予)`）

---

### 2.80 段氏皇族 (Dali Royal Family) — 范骅

**师父**：范骅 (Fan Hua)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_fan")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/fan.c`

#### 加入条件 (`apprentice` 块)

- LPC `fan.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command("smile")` + `command("say 世子殿下何需如此，只要有事吩咐在下一声便是。")`；不收任何徒弟。

> 范骅为段氏皇族司马（gen=15），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 120–180）。

#### 范骅 (duan_fan) 自身武功 (LPC `fan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| duanshi-xinfa (段氏心法) | 180 |
| dodge (轻功) | 180 |
| tiannan-bu (天南步) | 180 |
| cuff (拳法) | 180 |
| jinyu-quan (金玉拳) | 180 |
| strike (掌法) | 180 |
| wuluo-zhang (五罗掌) | 180 |
| sword (剑法) | 160 |
| duanjia-jian (段家剑) | 160 |
| parry (招架) | 160 |
| literate (读书写字) | 120 |
| martial-cognize (武学修养) | 160 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`)

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.81 段氏皇族 (Dali Royal Family) — 傅思归

**师父**：傅思归 (Fu Sigui)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_fu")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/fu.c`

#### 加入条件 (`apprentice` 块)

- LPC `fu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command("ah")` + `command("say 世子殿下何需如此，只要有事吩咐在下一声便是。")`；不收任何徒弟。

> 傅思归为段氏皇族家臣（gen=15），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 80–140）。

#### 傅思归 (duan_fu) 自身武功 (LPC `fu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| duanshi-xinfa (段氏心法) | 120 |
| dodge (轻功) | 120 |
| tiannan-bu (天南步) | 120 |
| cuff (拳法) | 120 |
| jinyu-quan (金玉拳) | 120 |
| strike (掌法) | 120 |
| wuluo-zhang (五罗掌) | 120 |
| club (基本棍法) | 140 |
| jinyuan-gun (金猿棍法) | 140 |
| parry (招架) | 120 |
| literate (读书写字) | 80 |
| martial-cognize (武学修养) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`)

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.82 段氏皇族 (Dali Royal Family) — 高升泰

**师父**：高升泰 (Gao Shengtai)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_gao")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/gao.c`

#### 加入条件 (`apprentice` 块)

- LPC `gao.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command("haha")` + `command("say 世子殿下何需如此，有事吩咐在下一声便是。")`；不收任何徒弟。

> 高升泰为段氏皇族善阐侯（gen=15），不收徒弟。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 200–220）。

#### 高升泰 (duan_gao) 自身武功 (LPC `gao.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 200 |
| duanshi-xinfa (段氏心法) | 200 |
| dodge (轻功) | 200 |
| tiannan-bu (天南步) | 200 |
| cuff (拳法) | 200 |
| jinyu-quan (金玉拳) | 200 |
| strike (掌法) | 200 |
| wuluo-zhang (五罗掌) | 200 |
| sword (剑法) | 220 |
| duanjia-jian (段家剑) | 220 |
| parry (招架) | 200 |
| literate (读书写字) | 220 |
| martial-cognize (武学修养) | 200 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`)

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.83 段氏皇族 (Dali Royal Family) — 古笃诚

**师父**：古笃诚 (Gu Ducheng)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_gu")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/gu.c`

#### 加入条件 (`apprentice` 块)

- LPC `gu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command("ah")` + `command("say 世子殿下何需如此，只要有事吩咐在下一声便是。")` + `command("say 若世子不嫌弃，我这里倒是有一套斧法可以传授予你。")`；不收任何徒弟。

> 古笃诚为段氏皇族家臣（gen=15），不收徒弟，但对世子敞开斧法传授之门。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 80–140）。

#### 古笃诚 (duan_gu) 自身武功 (LPC `gu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| duanshi-xinfa (段氏心法) | 120 |
| dodge (轻功) | 120 |
| tiannan-bu (天南步) | 120 |
| cuff (拳法) | 120 |
| jinyu-quan (金玉拳) | 120 |
| strike (掌法) | 120 |
| wuluo-zhang (五罗掌) | 120 |
| hammer (锤法) | 140 |
| pangen-cuojiefu (盘根错节斧) | 140 |
| parry (招架) | 120 |
| literate (读书写字) | 80 |
| martial-cognize (武学修养) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`) / `recognize_apprentice`

- `recognize_apprentice` 单独开放 `hammer`/`pangen-cuojiefu` 学习权限，要求 段氏皇族 家族。

  1. `错字诀` → `ask_skill1()`（`pangen-cuojiefu/cuo`）

---

### 2.84 段氏皇族 (Dali Royal Family) — 华赫艮

**师父**：华赫艮 (Hua Hegeng)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_hua")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/hua.c`

#### 加入条件 (`apprentice` 块)

- LPC `hua.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command("smile")` + `command("say 世子殿下何需如此，只要有事吩咐在下一声便是。")` + `command("say 若世子不嫌弃，我这里倒是有一套爪法可以传授予你。")`；不收任何徒弟。

> 华赫艮为段氏皇族司徒（gen=15），不收徒弟，但对世子敞开爪法传授之门。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 120–180）。

#### 华赫艮 (duan_hua) 自身武功 (LPC `hua.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| duanshi-xinfa (段氏心法) | 180 |
| dodge (轻功) | 180 |
| tiannan-bu (天南步) | 180 |
| cuff (拳法) | 160 |
| jinyu-quan (金玉拳) | 160 |
| strike (掌法) | 160 |
| wuluo-zhang (五罗掌) | 160 |
| claw (爪法) | 180 |
| yuezhao-gong (越爪功) | 180 |
| parry (招架) | 180 |
| literate (读书写字) | 120 |
| martial-cognize (武学修养) | 160 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`) / `recognize_apprentice`

- `recognize_apprentice` 单独开放 `claw`/`yuezhao-gong` 学习权限，要求 段氏皇族 家族。

  1. `弑元诀` → `ask_skill1()`（`yuezhao-gong/shi`）

---

### 2.85 段氏皇族 (Dali Royal Family) — 一灯大师

**师父**：一灯大师 (Yi Deng Dashi)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_yideng")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/yideng.c`

#### 加入条件 (`apprentice` 块)

- LPC `yideng.c` **无 `attempt_apprentice`**（`attempt_apprentice: null`），没有 `recruit` 收徒块；`recognize_apprentice` 单独开放 `sanscrit`/`buddhism` 学习权限，要求 `shen>=0`。

> 一灯大师为段氏皇族传人（gen=11），无 `attempt_apprentice` 收徒逻辑；ex 端 `apprentice` 块应标记为不可收徒，仅通过 `recognize_apprentice` 开放经文/佛学类武功学习。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，23 项，等级 240–340）。

#### 一灯大师 (duan_yideng) 自身武功 (LPC `yideng.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 340 |
| xiantian-gong (先天功) | 240 |
| duanshi-xinfa (段氏心法) | 320 |
| kurong-changong (枯荣禅功) | 320 |
| dodge (轻功) | 320 |
| tiannan-bu (天南步) | 320 |
| cuff (拳法) | 300 |
| jinyu-quan (金玉拳) | 300 |
| strike (掌法) | 300 |
| wuluo-zhang (五罗掌) | 300 |
| sword (剑法) | 300 |
| staff (杖法) | 300 |
| duanjia-jian (段家剑) | 300 |
| finger (指法) | 340 |
| qiantian-zhi (乾天指法) | 340 |
| yiyang-zhi (一阳指诀) | 340 |
| parry (招架) | 300 |
| jingluo-xue (经络学) | 300 |
| buddhism (佛学) | 340 |
| literate (读书写字) | 300 |
| sanscrit (梵文) | 300 |
| martial-cognize (武学修养) | 320 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill2`) / `inquiry`

  1. `阳关三叠` → `ask_skill1()`（`yiyang-zhi/die`）
  2. `先天功乾阳剑气` → `ask_skill2()`（`xiantian-gong/jian`）

> `先天功乾阳剑气` 向 全真教 和 段氏皇族 双家族开放。
---

### 2.86 段氏皇族 (Dali Royal Family) — 朱丹臣

**师父**：朱丹臣 (Zhu Danchen)
**位置**：大理（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl` (characters "duan_zhu")
**LPC 源码**：`/c/files/git/mud/kungfu/class/duan/zhu.c`

#### 加入条件 (`apprentice` 块)

- LPC `zhu.c` 自定义 `attempt_apprentice(object ob)`，**先调用 `permit_recruit(ob)`**，随后拒绝：`command("smile")` + `command("say 世子殿下何需如此，只要有事吩咐在下一声便是。")` + `command("say 若世子不嫌弃，我这里倒是有一套笔法可以传授予你。")`；不收任何徒弟。

> 朱丹臣为段氏皇族家臣（gen=15），不收徒弟，但对世子敞开笔法传授之门。ex 端 `apprentice` 块应标记为不可收徒。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，仅自身 `set_skill` 武功（见下表，13 项，等级 120–280）。

#### 朱丹臣 (duan_zhu) 自身武功 (LPC `zhu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| duanshi-xinfa (段氏心法) | 120 |
| dodge (轻功) | 120 |
| tiannan-bu (天南步) | 120 |
| cuff (拳法) | 120 |
| jinyu-quan (金玉拳) | 120 |
| strike (掌法) | 120 |
| wuluo-zhang (五罗掌) | 120 |
| dagger (匕首) | 140 |
| qingliang-daxuefa (清凉打穴法) | 140 |
| parry (招架) | 120 |
| literate (读书写字) | 280 |
| martial-cognize (武学修养) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`) / `recognize_apprentice`

- `recognize_apprentice` 单独开放 `dagger`/`qingliang-daxuefa` 学习权限，要求 段氏皇族 家族。

  1. `透骨钉` → `ask_skill1()`（`qingliang-daxuefa/ding`）

---
