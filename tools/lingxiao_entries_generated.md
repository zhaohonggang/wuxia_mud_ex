### 2.161 凌霄城 (Lingxiao City) — 白自在 (Bai Zizai)

**师父**：白自在
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_baizizai")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/baizizai.c`

#### 加入条件 (`apprentice` 块)

- LPC `baizizai.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师，无 min_exp/min_skills/shen/gender 数值门控。
  门神：`deny_all` 无条件拒绝，白自在不收任何徒弟。

> 白自在为凌霄城城主、雪山剑派掌门（gen 5，男性，shen_type=1 正派，绰号「威德先生」，title「掌门」，`create_family("凌霄城", 5, "掌门")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（19 项武功，gongxian=0），但受门控不生效；`no_teach` 屏蔽 上清剑法（shangqing_jian，不外传，由石清亲传）；通过 `inquiry` 授予 3 项绝招（三连环/剑气封喉/神倒鬼跌三连环）及 2 项纯文本问询（雪花六出/风回雪舞，均指向其子教学）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 300 | 0 |
| xueshan_neigong (雪山内功) | 280 | 0 |
| wuwang_shengong (无妄神功) | 300 | 0 |
| dodge (轻功) | 260 | 0 |
| taxue_wuhen (踏雪无痕) | 260 | 0 |
| cuff (拳法) | 260 | 0 |
| lingxiao_quan (凌霄拳法) | 260 | 0 |
| strike (掌法) | 260 | 0 |
| piaoxu_zhang (飘絮掌法) | 260 | 0 |
| sword (剑法) | 280 | 0 |
| hanmei_jian (寒梅剑法) | 280 | 0 |
| yunhe_jian (云鹤七剑) | 280 | 0 |
| xueshan_jian (雪山剑法) | 280 | 0 |
| shangqing_jian (上清剑法) | 280 | 0 |
| parry (招架) | 260 | 0 |
| literate (读书写字) | 250 | 0 |
| martial_cognize (武学修养) | 250 | 0 |

#### 白自在 (lingxiao_baizizai) 自身武功 (LPC `lingxiao/baizizai.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 300 |
| xueshan-neigong (雪山内功) | 280 |
| wuwang-shengong (无妄神功) | 300 |
| dodge (轻功) | 260 |
| taxue-wuhen (踏雪无痕) | 260 |
| cuff (拳法) | 260 |
| lingxiao-quan (凌霄拳法) | 260 |
| strike (掌法) | 260 |
| piaoxu-zhang (飘絮掌法) | 260 |
| sword (剑法) | 280 |
| hanmei-jian (寒梅剑法) | 280 |
| yunhe-jian (云鹤七剑) | 280 |
| xueshan-jian (雪山剑法) | 280 |
| shangqing-jian (上清剑法) | 280 |
| parry (招架) | 260 |
| literate (读书写字) | 250 |
| martial-cognize (武学修养) | 250 |

#### 不可学习 (no_teach)

- `shangqing_jian (上清剑法)` — UCL `no_teach`：上清剑法乃是得上清观上代掌门天虚道长所授，并不外传。白自在又道：这剑法虽不及我雪山剑法精妙，但也颇具威力，玄素庄庄主石清与我交好，他可传你此剑法。
- `shangqing-jian (上清剑法)` — JSON `no_teach` 数组项，逐字拒绝。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

  1. `三连环` → UCL `inquiries` `sect_master_grant` 授予 `lingxiao-quan/san`（招式 cuff），`gate_order = "lpc_kunlun"`，`family = "凌霄城"`，`min_gongxian = 1500`，`cost_gongxian = 1500`，`min_levels force = 250 / lingxiao_quan = 180`，`level_order = ["force", "lingxiao-quan"]`，`improve_skills = [cuff, lingxiao-quan, martial-cognize]`。LPC `ask_skill2`：凌霄城门徒、gongxian≥1500、force≥250、lingxiao-quan≥180 → 绝招授予，学会「神倒鬼跌三连环」。
  2. `剑气封喉` → UCL `inquiries` `sect_master_grant` 授予 `xueshan-jian/feng`（招式 sword），`gate_order = "lpc_kunlun"`，`family = "凌霄城"`，`min_gongxian = 2000`，`cost_gongxian = 2000`，`min_levels force = 250 / xueshan_jian = 160`，`level_order = ["force", "xueshan-jian"]`，`improve_skills = [sword, xueshan-jian, martial-cognize]`。LPC `ask_skill1`：凌霄城门徒、gongxian≥2000、force≥250、xueshan-jian≥160 → 绝招授予，学会「剑气封喉」。
  3. `神倒鬼跌三连环` → UCL `inquiries` `sect_master_grant` 授予 `lingxiao-quan/san`（招式 cuff），与「三连环」同一 perform_id，`min_gongxian = 1500`，`cost_gongxian = 1500`，`min_levels force = 250 / lingxiao_quan = 180`，`improve_skills = [cuff, lingxiao-quan, martial-cognize]`。LPC `ask_skill2`：凌霄城门徒、gongxian≥1500、force≥250、lingxiao-quan≥180 → 绝招授予，学会「神倒鬼跌三连环」。
  4. `雪花六出` → 纯文本回答："这招你让吾儿教你便成，用不着来麻烦老夫。"（白自在将雪花六出让给其子张万风/白万剑等亲授）。
  5. `风回雪舞` → 纯文本回答："这招你让吾儿教你便成，用不着来麻烦老夫。"

---

### 2.162 凌霄城 (Lingxiao City) — 耿万钟 (Geng Wanzhong)

**师父**：耿万钟
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_gengwanzhong")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/gengwanzhong.c`

#### 加入条件 (`apprentice` 块)

- LPC `gengwanzhong.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，耿万钟不收任何徒弟。

> 耿万钟为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| xueshan_neigong (雪山内功) | 100 | 0 |
| dodge (轻功) | 100 | 0 |
| taxue_wuhen (踏雪无痕) | 100 | 0 |
| cuff (拳法) | 100 | 0 |
| lingxiao_quan (凌霄拳法) | 100 | 0 |
| strike (掌法) | 100 | 0 |
| piaoxu_zhang (飘絮掌法) | 100 | 0 |
| sword (剑法) | 120 | 0 |
| parry (招架) | 100 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |
| hanmei_jian (寒梅剑法) | 120 | 0 |

#### 耿万钟 (lingxiao_gengwanzhong) 自身武功 (LPC `lingxiao/gengwanzhong.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| xueshan-neigong (雪山内功) | 100 |
| dodge (轻功) | 100 |
| taxue-wuhen (踏雪无痕) | 100 |
| cuff (拳法) | 100 |
| lingxiao-quan (凌霄拳法) | 100 |
| strike (掌法) | 100 |
| piaoxu-zhang (飘絮掌法) | 100 |
| sword (剑法) | 120 |
| hanmei-jian (寒梅剑法) | 120 |
| parry (招架) | 100 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.163 凌霄城 (Lingxiao City) — 花万紫 (Hua Wanzi)

**师父**：花万紫
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_huawanzi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/huawanzi.c`

#### 加入条件 (`apprentice` 块)

- LPC `huawanzi.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，花万紫不收任何徒弟。

> 花万紫为凌霄城六代弟子（gen 6，女性，shen_type=1 正派，绰号「寒梅女侠」，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| xueshan_neigong (雪山内功) | 100 | 0 |
| dodge (轻功) | 100 | 0 |
| taxue_wuhen (踏雪无痕) | 100 | 0 |
| cuff (拳法) | 80 | 0 |
| lingxiao_quan (凌霄拳法) | 80 | 0 |
| strike (掌法) | 80 | 0 |
| piaoxu_zhang (飘絮掌法) | 80 | 0 |
| sword (剑法) | 140 | 0 |
| hanmei_jian (寒梅剑法) | 140 | 0 |
| parry (招架) | 100 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |

#### 花万紫 (lingxiao_huawanzi) 自身武功 (LPC `lingxiao/huawanzi.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| xueshan-neigong (雪山内功) | 100 |
| dodge (轻功) | 100 |
| taxue-wuhen (踏雪无痕) | 100 |
| cuff (拳法) | 80 |
| lingxiao-quan (凌霄拳法) | 80 |
| strike (掌法) | 80 |
| piaoxu-zhang (飘絮掌法) | 80 |
| sword (剑法) | 140 |
| hanmei-jian (寒梅剑法) | 140 |
| parry (招架) | 100 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.164 凌霄城 (Lingxiao City) — 呼延万善 (Huyan Wanshan)

**师父**：呼延万善
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_huyanwanshan")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/huyanwanshan.c`

#### 加入条件 (`apprentice` 块)

- LPC `huyanwanshan.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，呼延万善不收任何徒弟。

> 呼延万善为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 120 | 0 |
| xueshan_neigong (雪山内功) | 120 | 0 |
| dodge (轻功) | 120 | 0 |
| taxue_wuhen (踏雪无痕) | 120 | 0 |
| cuff (拳法) | 120 | 0 |
| lingxiao_quan (凌霄拳法) | 120 | 0 |
| strike (掌法) | 120 | 0 |
| piaoxu_zhang (飘絮掌法) | 120 | 0 |
| sword (剑法) | 120 | 0 |
| yunhe_jian (云鹤七剑) | 120 | 0 |
| parry (招架) | 120 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |

#### 呼延万善 (lingxiao_huyanwanshan) 自身武功 (LPC `lingxiao/huyanwanshan.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 120 |
| xueshan-neigong (雪山内功) | 120 |
| dodge (轻功) | 120 |
| taxue-wuhen (踏雪无痕) | 120 |
| cuff (拳法) | 120 |
| lingxiao-quan (凌霄拳法) | 120 |
| strike (掌法) | 120 |
| piaoxu-zhang (飘絮掌法) | 120 |
| sword (剑法) | 120 |
| yunhe-jian (云鹤七剑) | 120 |
| parry (招架) | 120 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.165 凌霄城 (Lingxiao City) — 柯万钧 (Ke Wanjun)

**师父**：柯万钧
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_kewanjun")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/kewanjun.c`

#### 加入条件 (`apprentice` 块)

- LPC `kewanjun.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，柯万钧不收任何徒弟。

> 柯万钧为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| xueshan_neigong (雪山内功) | 100 | 0 |
| dodge (轻功) | 100 | 0 |
| taxue_wuhen (踏雪无痕) | 100 | 0 |
| cuff (拳法) | 100 | 0 |
| lingxiao_quan (凌霄拳法) | 100 | 0 |
| strike (掌法) | 100 | 0 |
| piaoxu_zhang (飘絮掌法) | 100 | 0 |
| sword (剑法) | 120 | 0 |
| parry (招架) | 100 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |
| yunhe_jian (云鹤七剑) | 120 | 0 |

#### 柯万钧 (lingxiao_kewanjun) 自身武功 (LPC `lingxiao/kewanjun.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| xueshan-neigong (雪山内功) | 100 |
| dodge (轻功) | 100 |
| taxue-wuhen (踏雪无痕) | 100 |
| cuff (拳法) | 100 |
| lingxiao-quan (凌霄拳法) | 100 |
| strike (掌法) | 100 |
| piaoxu-zhang (飘絮掌法) | 100 |
| sword (剑法) | 120 |
| yunhe-jian (云鹤七剑) | 120 |
| parry (招架) | 100 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.166 凌霄城 (Lingxiao City) — 陆万通 (Lu Wantong)

**师父**：陆万通
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_luwantong")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/luwantong.c`

#### 加入条件 (`apprentice` 块)

- LPC `luwantong.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控；LPC 注释：`attempt_apprentice → permit_recruit 恒 0（lingxiao.h）` → 不收徒。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，陆万通不收任何徒弟。

> 陆万通为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`，**继承 F_GUARDER**（守凌霄殿，拒擅闯/背负他人，`meta.guarder` 由 loader 转换），`meta.coagents` 被击杀时呼唤白万剑（startroom=lingxiao:qihan）。**不收徒**（UCL `apprentice { deny_all = true }`，LPC permit_recruit 恒 0）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| xueshan_neigong (雪山内功) | 100 | 0 |
| dodge (轻功) | 100 | 0 |
| taxue_wuhen (踏雪无痕) | 100 | 0 |
| cuff (拳法) | 100 | 0 |
| lingxiao_quan (凌霄拳法) | 100 | 0 |
| strike (掌法) | 100 | 0 |
| piaoxu_zhang (飘絮掌法) | 100 | 0 |
| sword (剑法) | 120 | 0 |
| parry (招架) | 100 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |
| yunhe_jian (云鹤七剑) | 120 | 0 |

#### 陆万通 (lingxiao_luwantong) 自身武功 (LPC `lingxiao/luwantong.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| xueshan-neigong (雪山内功) | 100 |
| dodge (轻功) | 100 |
| taxue-wuhen (踏雪无痕) | 100 |
| cuff (拳法) | 100 |
| lingxiao-quan (凌霄拳法) | 100 |
| strike (掌法) | 100 |
| piaoxu-zhang (飘絮掌法) | 100 |
| sword (剑法) | 120 |
| yunhe-jian (云鹤七剑) | 120 |
| parry (招架) | 100 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.167 凌霄城 (Lingxiao City) — 史婆婆 (Shi Popo)

**师父**：史婆婆
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_shipopo")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/shipopo.c`

#### 加入条件 (`apprentice` 块)

- LPC `shipopo.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，史婆婆不收任何徒弟。

> 史婆婆为凌霄城掌门夫人（gen 5，女性，shen_type=1 正派，title「掌门夫人」，`create_family("凌霄城", 5, "掌门夫人")`，白自在之妻，LPC/UCL 均位于 `kungfu/class/lingxiao/`。（注：UCL `title` 字段为「金乌派开山祖师」，与 LPC/JSON `create_family.title="掌门夫人"` 不一致，文档以 LPC/JSON 为准。）**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（18 项武功，gongxian=0），但受门控不生效；无 `no_teach`；通过 `inquiry` 授予 1 项绝招（赤焰暴长）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 220 | 0 |
| xueshan_neigong (雪山内功) | 220 | 0 |
| wuwang_shengong (无妄神功) | 180 | 0 |
| dodge (轻功) | 220 | 0 |
| taxue_wuhen (踏雪无痕) | 220 | 0 |
| cuff (拳法) | 220 | 0 |
| lingxiao_quan (凌霄拳法) | 220 | 0 |
| strike (掌法) | 220 | 0 |
| piaoxu_zhang (飘絮掌法) | 220 | 0 |
| sword (剑法) | 200 | 0 |
| hanmei_jian (寒梅剑法) | 200 | 0 |
| yunhe_jian (云鹤七剑) | 200 | 0 |
| xueshan_jian (雪山剑法) | 200 | 0 |
| blade (刀法) | 240 | 0 |
| jinwu_daofa (金乌刀法) | 240 | 0 |
| parry (招架) | 200 | 0 |
| literate (读书写字) | 200 | 0 |
| martial_cognize (武学修养) | 180 | 0 |

#### 史婆婆 (lingxiao_shipopo) 自身武功 (LPC `lingxiao/shipopo.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 220 |
| xueshan-neigong (雪山内功) | 220 |
| wuwang-shengong (无妄神功) | 180 |
| dodge (轻功) | 220 |
| taxue-wuhen (踏雪无痕) | 220 |
| cuff (拳法) | 220 |
| lingxiao-quan (凌霄拳法) | 220 |
| strike (掌法) | 220 |
| piaoxu-zhang (飘絮掌法) | 220 |
| sword (剑法) | 200 |
| hanmei-jian (寒梅剑法) | 200 |
| yunhe-jian (云鹤七剑) | 200 |
| xueshan-jian (雪山剑法) | 200 |
| blade (刀法) | 240 |
| jinwu-daofa (金乌刀法) | 240 |
| parry (招架) | 200 |
| literate (读书写字) | 200 |
| martial-cognize (武学修养) | 180 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

  1. `赤焰暴长` → UCL `inquiries` `sect_master_grant` 授予 `jinwu-daofa/chi`（招式 blade），`gate_order = "lpc_kunlun"`，`family = "凌霄城"`，`min_gongxian = 800`，`cost_gongxian = 800`，`min_levels force = 150 / jinwu_daofa = 120`，`level_order = ["force", "jinwu-daofa"]`，`improve_skills = [blade, jinwu-daofa, martial-cognize]`。LPC `ask_skill1`：凌霄城门徒、gongxian≥800、force≥150、jinwu-daofa≥120 → 绝招授予，学会「赤焰暴长」。

---

### 2.168 凌霄城 (Lingxiao City) — 王万仞 (Wang Wanren)

**师父**：王万仞
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_wangwanren")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/wangwanren.c`

#### 加入条件 (`apprentice` 块)

- LPC `wangwanren.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，王万仞不收任何徒弟。

> 王万仞为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，专门负责接送新入门弟子上山，因好酒贪杯被罚守卫，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| xueshan_neigong (雪山内功) | 100 | 0 |
| dodge (轻功) | 100 | 0 |
| taxue_wuhen (踏雪无痕) | 100 | 0 |
| cuff (拳法) | 100 | 0 |
| lingxiao_quan (凌霄拳法) | 100 | 0 |
| strike (掌法) | 100 | 0 |
| piaoxu_zhang (飘絮掌法) | 100 | 0 |
| sword (剑法) | 120 | 0 |
| parry (招架) | 100 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |
| hanmei_jian (寒梅剑法) | 120 | 0 |

#### 王万仞 (lingxiao_wangwanren) 自身武功 (LPC `lingxiao/wangwanren.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| xueshan-neigong (雪山内功) | 100 |
| dodge (轻功) | 100 |
| taxue-wuhen (踏雪无痕) | 100 |
| cuff (拳法) | 100 |
| lingxiao-quan (凌霄拳法) | 100 |
| strike (掌法) | 100 |
| piaoxu-zhang (飘絮掌法) | 100 |
| sword (剑法) | 120 |
| hanmei-jian (寒梅剑法) | 120 |
| parry (招架) | 100 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.169 凌霄城 (Lingxiao City) — 闻万夫 (Wen Wanfu)

**师父**：闻万夫
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_wenwanfu")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/wenwanfu.c`

#### 加入条件 (`apprentice` 块)

- LPC `wenwanfu.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑）；LPC 注释：`attempt_apprentice → permit_recruit 恒 0（lingxiao.h）` → 不收徒。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，闻万夫不收任何徒弟。

> 闻万夫为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`，`meta.rescue`：遇敌时救助 lingxiao dizi 并联合作战。**不收徒**（UCL `apprentice { deny_all = true }`，LPC permit_recruit 恒 0）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| xueshan_neigong (雪山内功) | 100 | 0 |
| dodge (轻功) | 100 | 0 |
| taxue_wuhen (踏雪无痕) | 100 | 0 |
| cuff (拳法) | 100 | 0 |
| lingxiao_quan (凌霄拳法) | 100 | 0 |
| strike (掌法) | 100 | 0 |
| piaoxu_zhang (飘絮掌法) | 100 | 0 |
| sword (剑法) | 120 | 0 |
| parry (招架) | 100 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |
| yunhe_jian (云鹤七剑) | 120 | 0 |

#### 闻万夫 (lingxiao_wenwanfu) 自身武功 (LPC `lingxiao/wenwanfu.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| xueshan-neigong (雪山内功) | 100 |
| dodge (轻功) | 100 |
| taxue-wuhen (踏雪无痕) | 100 |
| cuff (拳法) | 100 |
| lingxiao-quan (凌霄拳法) | 100 |
| strike (掌法) | 100 |
| piaoxu-zhang (飘絮掌法) | 100 |
| sword (剑法) | 120 |
| yunhe-jian (云鹤七剑) | 120 |
| parry (招架) | 100 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.170 凌霄城 (Lingxiao City) — 张万风 (Zhang Wanfeng)

**师父**：张万风
**位置**：凌霄城/雪山剑派（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/lingxiao/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "lingxiao_zhangwanfeng")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/lingxiao/zhangwanfeng.c`

#### 加入条件 (`apprentice` 块)

- LPC `zhangwanfeng.c` `attempt_apprentice` 为 null（LPC 无自定义收徒逻辑），走 UCL `apprentice` 默认门控。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我雪山剑派不对外收徒。"` —— 无条件回绝所有玩家拜师。
  门神：`deny_all` 无条件拒绝，张万风不收任何徒弟。

> 张万风为凌霄城六代弟子（gen 6，男性，shen_type=1 正派，title「弟子」，`create_family("凌霄城", 6, "弟子")`，LPC/UCL 均位于 `kungfu/class/lingxiao/`）。**不收徒**（UCL `apprentice { deny_all = true }`）。UCL 有 `teach` 块（14 项武功，gongxian=0），但受门控不生效；无 `no_teach`，无 `inquiry` 绝招授予。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 100 | 0 |
| xueshan_neigong (雪山内功) | 100 | 0 |
| dodge (轻功) | 100 | 0 |
| taxue_wuhen (踏雪无痕) | 100 | 0 |
| cuff (拳法) | 100 | 0 |
| lingxiao_quan (凌霄拳法) | 100 | 0 |
| strike (掌法) | 100 | 0 |
| piaoxu_zhang (飘絮掌法) | 100 | 0 |
| sword (剑法) | 120 | 0 |
| parry (招架) | 100 | 0 |
| literate (读书写字) | 100 | 0 |
| martial_cognize (武学修养) | 80 | 0 |
| yunhe_jian (云鹤七剑) | 120 | 0 |

#### 张万风 (lingxiao_zhangwanfeng) 自身武功 (LPC `lingxiao/zhangwanfeng.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 100 |
| xueshan-neigong (雪山内功) | 100 |
| dodge (轻功) | 100 |
| taxue-wuhen (踏雪无痕) | 100 |
| cuff (拳法) | 100 |
| lingxiao-quan (凌霄拳法) | 100 |
| strike (掌法) | 100 |
| piaoxu-zhang (飘絮掌法) | 100 |
| sword (剑法) | 120 |
| yunhe-jian (云鹤七剑) | 120 |
| parry (招架) | 100 |
| literate (读书写字) | 100 |
| martial-cognize (武学修养) | 80 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null。

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
