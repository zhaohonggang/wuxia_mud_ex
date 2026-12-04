### 2.177 大理段家 (Dali Royal Family) — 枯荣大师 (Kurong Dashi)

**师父**：枯荣大师
**位置**：天龙寺牟尼堂（`tianlongsi.ucl` room `munitang`）
**数据文件**：`data/world/clone_lib.ucl` (characters "tianlongsi_kurong")；落位 `data/world/tianlongsi.ucl` room `munitang`
**LPC 源码**：`/c/files/git/mud/kungfu/class/tianlongsi/kurong.c`

#### 加入条件 (`apprentice` 块)

- LPC `tianlongsi/kurong.c` **无 `attempt_apprentice`**（`attempt_apprentice: null`），无自定义收徒逻辑，不调用 `permit_recruit`，无 `recruit` 收徒。
  UCL `characters "tianlongsi_kurong"` 块：包含 `teach` 块（teach_skills lamaism/buddhism、recognize、no_teach），但**无 `apprentice` 块**——无正式收徒门控（无 min_exp/min_skills/shen/gender 数值门）。
  `recognize` 块：`allowed_skills = ["lamaism", "buddhism"]`，`shen_warn_below = -5000`（侠义过低时劝善，非阻断拒绝），首次授艺置 `mark/枯荣`。
  门神：无 `apprentice` 块，LPC 无 `attempt_apprentice`；枯荣大师不收任何正式徒弟，仅通过 recognize_apprentice 开放佛学两门武功学习。

> 枯荣大师为天龙寺第十六代僧人（gen 14，男性，bonze，shen_type=1，combat_exp=2700000）。**不收正式徒弟**（UCL 无 `apprentice` 块，LPC 无 `attempt_apprentice`）。UCL `teach_skills` 仅开放 lamaism/佛学 两门（max=260，gongxian=0），其余 10 项自身武功列入 `no_teach`（逐字拒绝）。`inquiries` 为 3 条 `born_family_reply`（六脉神剑系列，required_born_family="段氏皇族"），纯文本回答，无绝招授予；teach_pfm 为 []，accept_ask_body 为 null。自身武功 12 项（见下表）。

#### 可学习武功 (`teach_skills`)

- UCL `teach_skills` 仅开放 2 门（gongxian = 0，family = "大理段家"）：

  1. `lamaism`（密宗，max = 260, gongxian = 0）
  2. `buddhism`（佛学，max = 260, gongxian = 0）

  `recognize` 块：`allowed_skills = ["lamaism", "buddhism"]`，`shen_warn_below = -5000`（侠义过低时劝善，非阻断）；首次授艺置 `mark/枯荣`。

#### 枯荣大师 (tianlongsi_kurong) 自身武功 (LPC `tianlongsi/kurong.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 300 |
| dodge (轻功) | 280 |
| parry (招架) | 280 |
| finger (指法) | 280 |
| tiannan-step (天南步法) | 280 |
| kurong-changong (枯荣禅功) | 280 |
| duanshi-xinfa (段氏心法) | 300 |
| sun-finger (一阳指) | 280 |
| literate (读书写字) | 260 |
| buddhism (佛学) | 260 |
| lamaism (密宗心法) | 260 |
| martial-cognize (武学修养) | 220 |

#### 不可学习 (no_teach)

- `literate (读书写字)` — UCL `no_teach` 块：抱歉，想学文化请去找教书先生。
- `force (内功)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。
- `dodge (轻功)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。
- `parry (招架)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。
- `finger (指法)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。
- `tiannan_step (天南步法)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。
- `kurong_changong (枯荣禅功)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。
- `duanshi_xinfa (段氏心法)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。
- `sun_finger (一阳指)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。
- `martial_cognize (武学修养)` — UCL `no_teach` 块：做人不要一味凶猛好杀，尽学一些杀伤人命的武技。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- `teach_pfm` 为 []，`accept_ask_body` 为 null，JSON `inquiry_topics` 均为 `kind = "me"`（纯文本），非绝招授予。

  1. `六脉神剑` → UCL `inquiries` kind = "born_family_reply"，required_born_family = "段氏皇族"；纯文本回答（msg_match/msg_other），非武功绝招授予。
  2. `六脉神剑谱` → UCL `inquiries` kind = "born_family_reply"，required_born_family = "段氏皇族"；纯文本回答，非武功绝招授予。
  3. `六脉神剑剑谱` → UCL `inquiries` kind = "born_family_reply"，required_born_family = "段氏皇族"；纯文本回答，非武功绝招授予。

---
