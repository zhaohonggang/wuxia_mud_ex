### 2.139 云龙门 (Yunlong) — 马超兴 (Ma Chaoxing)

**师父**：马超兴
**位置**：云龙门（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "yunlong_ma")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/yunlong/ma.c`

#### 加入条件 (`apprentice` 块)

- LPC `ma.c` `attempt_apprentice` 为 None（LPC `permit_recruit` 直接 return 0「不对外收徒」，无自定义收徒逻辑）。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我云龙门不对外收徒。"` —— 无条件回绝所有玩家拜师，无 min_exp/min_skills/shen 门控。
  门神：`deny_all` 无条件拒绝，马超兴不收任何徒弟。

> 马超兴为天地会家后堂香主（gen 2，shen_type=1 正派，cloud dragon 2 代）。**不收徒**（`deny_all=true`，`deny_msg="对不起，我云龙门不对外收徒。"`）。UCL 有 `teach` 块（12 项武功，gongxian=0，family="云龙门"）；问询「入会/反清复明/天地会/陈近南」→ 纯文本回答（无 `sect_master_grant`，无绝招授予）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force | 80 | 0 |
| unarmed | 80 | 0 |
| parry | 80 | 0 |
| dodge | 80 | 0 |
| sword | 70 | 0 |
| blade | 100 | 0 |
| whip | 70 | 0 |
| yunlong_shengong | 70 | 0 |
| yunlong_shenfa | 70 | 0 |
| wuhu_duanmendao | 80 | 0 |
| houquan | 50 | 0 |
| yunlong_jian | 50 | 0 |
| yunlong_bian | 50 | 0 |

#### 马超兴 (yunlong_ma) 自身武功 (LPC `yunlong/ma.c`)

| 武功 | 等级 |
|------|------|
| force | 80 |
| unarmed | 80 |
| parry | 80 |
| dodge | 80 |
| sword | 70 |
| blade | 100 |
| whip | 70 |
| yunlong-shengong | 70 |
| yunlong-shenfa | 70 |
| wuhu-duanmendao | 80 |
| houquan | 50 |
| yunlong-jian | 50 |
| yunlong-bian | 50 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `入会` → 纯文本回答："加入天地会，一同反清复明！"
  2. `反清复明` → 纯文本回答："去药铺和棺材店仔细瞧瞧吧！"
  3. `天地会` → 纯文本回答："只要是英雄好汉，都可以入我天地会(join tiandihui)。"
  4. `陈近南` → 纯文本回答："这是我们的总舵主！"

---

### 2.140 云龙门 (Yunlong) — 玄贞道长 (Xuanzhen Daochang)

**师父**：玄贞道长
**位置**：云龙门（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "yunlong_xuanzhen")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/yunlong/xuanzhen.c`

#### 加入条件 (`apprentice` 块)

- LPC `xuanzhen.c` `attempt_apprentice` 为 None（LPC `permit_recruit` 直接 return 0「不对外收徒」，无自定义收徒逻辑）。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "对不起，我云龙门不对外收徒。"` —— 无条件拒绝所有玩家拜师，无 min_exp/min_skills/shen 门控。
  门神：`deny_all` 无条件拒绝，玄贞道长不收任何徒弟。

> 玄贞道长为天地会青木堂会众（gen 2，shen_type=1 正派，cloud dragon 2 代）。**不收徒**（`deny_all=true`，`deny_msg="对不起，我云龙门不对外收徒。"`）。UCL 有 `teach` 块（14 项武功，gongxian=0，family="云龙门"）；问询「切口/反清复明/天地会/暗号/陈近南」→ 纯文本回答（无 `sect_master_grant`，无绝招授予）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force | 80 | 0 |
| unarmed | 80 | 0 |
| parry | 80 | 0 |
| dodge | 80 | 0 |
| sword | 100 | 0 |
| whip | 80 | 0 |
| hand | 70 | 0 |
| claw | 70 | 0 |
| yunlong_shengong | 70 | 0 |
| yunlong_shenfa | 70 | 0 |
| yunlong_xinfa | 70 | 0 |
| yunlong_bian | 70 | 0 |
| yunlong_jian | 80 | 0 |
| yunlong_shou | 50 | 0 |

#### 玄贞道长 (yunlong_xuanzhen) 自身武功 (LPC `yunlong/xuanzhen.c`)

| 武功 | 等级 |
|------|------|
| force | 80 |
| unarmed | 80 |
| parry | 80 |
| dodge | 80 |
| sword | 100 |
| whip | 80 |
| hand | 70 |
| claw | 70 |
| yunlong-shengong | 70 |
| yunlong-shenfa | 70 |
| yunlong-xinfa | 70 |
| yunlong-bian | 70 |
| yunlong-jian | 80 |
| yunlong-shou | 50 |
| yunlong-zhua | 50 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `切口` → 纯文本回答："敲三下！"
  2. `反清复明` → 纯文本回答："去棺材店和回春堂仔细瞧瞧吧！"
  3. `天地会` → 纯文本回答："只要是英雄好汉，都可以入我天地会。"
  4. `暗号` → 纯文本回答："敲三下！"
  5. `陈近南` → 纯文本回答："想见总舵主可不容易啊。"

---
