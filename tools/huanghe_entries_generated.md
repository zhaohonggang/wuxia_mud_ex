### 2.149 黄河帮 (Huanghe Bang) — 黄伯流 (Huang Boliu)

**师父**：黄伯流
**位置**：黄河帮（room ID 待 clone_lib.ucl 与 room 文件核对）
**数据文件**：`data/world/clone_lib.ucl`（无独立 `characters` 块）
**LPC 源码**：`/c/files/git/mud/kungfu/class/riyue/huang.c`

#### 加入条件 (`apprentice` 块)

- LPC `riyue/huang.c` `attempt_apprentice` 直接 `command("say 我不收徒。")`，拒收所有弟子，无 permit_recruit 调用，无 min_exp/min_skills/shen/gender 门控。
  UCL: 无独立 `characters` 块（`data/world/clone_lib.ucl` 中 `riyue/huang.c` 无对应 characters 段），无 `teach`、`apprentice`、`inquiries` 块。
  门神：无 `apprentice` 块，无正式收徒门控；黄伯流不收任何徒弟，亦不授武功。

> 黄伯流为黄河帮帮主（gen 7，scholar，男性，绰号「银髯蛟」）。**不收徒**（LPC `attempt_apprentice` 直接 say 拒绝，UCL 无 `apprentice` 块，无正式拜师流程）。UCL 无 `teach` 块，不授武功；无 `no_teach`，无 `ask_*`/`inquiry` 绝招授予。自身武功 14 项（见下表）。

#### 可学习武功 (`teach_skills`)

- 无 `teach` 块，不授武功。

#### 黄伯流 (无独立 UCL ID) 自身武功 (LPC `riyue/huang.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 180 |
| tianhuan-shenjue (天幻神诀) | 180 |
| riyue-xinfa (日月心法) | 180 |
| dodge (轻功) | 180 |
| juechen-shenfa (绝尘神法) | 180 |
| cuff (拳法) | 180 |
| zhenyu-quan (振玉拳) | 180 |
| claw (爪法) | 180 |
| poyue-zhao (破岳抓) | 180 |
| parry (招架) | 180 |
| blade (刀法) | 180 |
| danding-dao (丹碇刀法) | 180 |
| strike (掌法) | 180 |
| qingmang-zhang (青芒掌) | 180 |
| martial-cognize (武学修养) | 180 |
| literate (读书写字) | 140 |

#### 不可学习 (no_teach)

- 无 `no_teach`。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---
