### 2.156 欧阳世家 (Ouyang Sect) — 欧阳克 (Ouyang Ke)

**师父**：欧阳克
**位置**：白驼山/欧阳世家（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/ouyang/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "ouyang_ouyangke")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/ouyang/ouyangke.c`

#### 加入条件 (`apprentice` 块)

- LPC `ouyangke.c` `attempt_apprentice(object ob)`：
  1. 若玩家 `gender == "女性"` 且 `born_family != "欧阳世家"` →
     `message_vision(... "这位真乃我的红颜知己，可惜家规所限，不能传你武功，你还还是做我的小妾吧。");` + `return;`（拒收，改做小妾）；
  2. `if (! permit_recruit(ob)) return;`（LPC 无自定义 `permit_recruit`，走 UCL `gate_order = "lpc_ouyang"` 门控）；
  3. 通过后 `command("recruit " + ob->query("id"))`，
     若未持 `special/shenshe` → `say` + `whisper` 引路神蛇口诀，`set("special/shenshe", 1)`。
  JSON `permit_recruit_first=false`, `permit_recruit_called=true`（解析标记；实际门控由 UCL `apprentice` + LPC default permit_recruit 执行）。
  UCL `apprentice` 块：`gate_order = "lpc_ouyang"`，`required_born_family = "欧阳世家"`（born_family_deny），`reject_student_names = ["欧阳锋","欧阳克"]`，`female_born_family_deny`（小妾拒绝），`betray_sect_deny`/`betray_times_deny`/`other_family_deny`，`accept_msg = "好... 很好！"`，
     收徒后 `post_recruit_say/whisper` 送引路神蛇口诀并设 `special/shenshe`。
  门神：仅收 欧阳世家 出生弟子；拒收「欧阳锋/欧阳克」重名；女性非本家出生→小妾拒绝；叛教/多次叛教/入他派均拒。

> 欧阳克为白驼山少庄主（gen 6，shen_type=-1 阴面，职业 null，男性，绰号「玉面蛇心」，`create_family("欧阳世家", 6, "传人")`，LPC/UCL 均位于 `kungfu/class/ouyang/`）。**极窄门槛收徒**：仅收 欧阳世家 出生弟子，拒收「欧阳锋/欧阳克」重名，女性非本家出生→「做我的小妾吧」拒绝，叛教/入他派均拒（UCL `apprentice { gate_order="lpc_ouyang", required_born_family="欧阳世家", ... }`）。LPC `attempt_apprentice` 先按女性非本家→小妾拒绝，再 `permit_recruit`，通过后 `recruit` 并送「引路神蛇」口诀。UCL `teach_skills` 仅 `lingshe_quan`（max=130, gongxian=0），但 `no_teach` 锁在 mark `can_learn/lingshe-quan/ke` 后，其余 17 项字符串拒绝 → 实质对外不教武功；问询「引路神蛇/神蛇」→ 给物品 `baituo:shenshe`（family 欧阳世家，900s 冷却）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| lingshe_quan | 130 | 0 |

#### 欧阳克 (ouyang_ouyangke) 自身武功 (LPC `ouyang/ouyangke.c`)

| 武功 | 等级 |
|------|------|
| cuff | 130 |
| dodge | 120 |
| parry | 140 |
| force | 130 |
| staff | 100 |
| training | 80 |
| hamagong | 130 |
| baituo-xinfa | 140 |
| chanchu-bufa | 120 |
| lingshe-quan | 130 |
| baibian-daxue | 120 |
| poison | 120 |
| finger | 100 |
| shedu-qiqiao | 120 |
| medical | 150 |
| baituo-michuan | 150 |
| literate | 100 |

#### 不可学习 (no_teach)

- `lingshe_quan` — UCL `no_teach` 闭包 unlock（mark=`can_learn/lingshe-quan/ke`，require_mark_only=true，locked="干嘛？没拜师就想向本少爷学东西？"`）：仅已获 mark 的欧阳世家弟子方可学蛇拳。
- `cuff` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `dodge` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `parry` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `force` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `staff` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `training` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `hamagong` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `baituo_xinfa` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `chanchu_bufa` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `baibian_daxue` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `poison` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `finger` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `shedu_qiqiao` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `medical` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `baituo_michuan` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。
- `literate` — UCL `no_teach` 字符串：`"我可没答应教你其他武功。"`，逐字拒绝。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_skill1`–`ask_skill4` 绝招授予；`teach_pfm` 为 []，`accept_ask_body` 为 null。

  1. `引路神蛇` → UCL `inquiries` `give_item` 授予物品 `baituo:shenshe`（引路神蛇），`family = "欧阳世家"`，`cooldown_temp = "ask_shenshe"`，`cooldown_seconds = 900`，`cooldown_deny = "我不是刚刚给你一条吗？你怎么还要？"`，`success = "嗯，你可得收好了！别到处乱放。"`，`unique = false`，`count = shenshe_count`（reset_interval 900s，reset 5 条）。LPC `ask_shenshe`：900s 内重复询问拒绝。
  2. `神蛇` → 同上，`give_item` 授予 `baituo:shenshe`，`match = "shenshe"`，同 900s 冷却与 5 条重置配额。

---
