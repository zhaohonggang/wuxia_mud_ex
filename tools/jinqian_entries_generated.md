### 2.148 金钱帮 (Jinqian Bang) — 上官银票 (Shangguan Yinpiao)

**师父**：上官银票
**位置**：金钱帮（room ID 待 clone_lib.ucl 与 room 文件核对）
`**数据文件**：`data/world/clone_lib.ucl` (characters "misc_shangguan")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/misc/shangguan.c`

#### 加入条件 (`apprentice` 块)

- LPC `misc/shangguan.c` 继承 F_MASTER 但**未定义 `attempt_apprentice`**（`attempt_apprentice: null`），ask_me 为死声明；LPC 中无数值门控（无 min_exp/min_skills/shen/gender 门）。
  UCL `characters "misc_shangguan"` 块：仅包含 name/aliases/description/gender/age/shen_type/family/combat/carry，**无 `teach` 块、无 `apprentice` 块、无 `inquiries` 块**。
  门神：无 `apprentice` 块，无正式收徒门控；上官银票不收任何徒弟，亦不授武功。

> 上官银票为金钱帮帮主（gen 1，男性）。**不收徒**（UCL 无 `apprentice` 块，LPC 无 `attempt_apprentice`，无正式拜师流程）。UCL 无 `teach` 块，不授武功；无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。自身武功 1 项（idle-force，见下表）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授武功。

#### 上官银票 (misc_shangguan) 自身武功 (LPC `misc/shangguan.c`)

| 武功 | 等级 |
|------|------|
| idle-force (发呆神功) | 500 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
