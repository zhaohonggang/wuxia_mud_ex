# pk 区 .comments.txt 迁移记录

来源文件：`data/world/pk.comments.txt`
Zone：`pk`

迁移说明：该文件共 3 个 LPC 源文件块（entry.c、ready.c、npc/wu.c）。entry.c 的 valid_leave（dir=="north"）及 wu.c 的 ask_me/ask_skill/ask_dao/do_sign/do_join/unconcious 均已在 ex 中等价实现。ready.c 的 valid_leave（dir=="south"）与 wu.c 的 attempt_apprentice/recognize_apprentice 存在 ex 机制差异或专属门控缺失，详见各块判定。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：entry.c（valid_leave，向北离开屠人场入口被乌老大拦截）

- **LPC 源文件**：`C:/files/git/mud/d/pk/entry.c`（第 26-31 行）
- **原注释内容**：`if (dir == "north") return notify_fail(CYN "乌老大喝道：给我站住！那儿不能随意进入。\n" NOR);` —— 向北离开入口时，被乌老大拦截，返回失败阻止离开。
- **ex 实现位置**：
  - `data/world/pk.ucl` 第 8-36 行：`rooms "entry"` 块，第 14-21 行 `valid_leave = [{ condition = "dir == 'north'", direction = "north", message = "乌老大喝道：给我站住！那儿不能随意进入。" }]`
  - ex 以 UCL `valid_leave` 条件字符串直接表达 LPC `valid_leave` 的 `if` 门控，`condition` 为 true 时阻断离开并显示 `message`，与 LPC `notify_fail` 行为等价。
- **判定**：valid_leave 门控已全部实现 ✅

---

## 块 2：ready.c（valid_leave，向南离开休息室广播消息）

- **LPC 源文件**：`C:/files/git/mud/d/pk/ready.c`（第 21-25 行）
- **原注释内容**：`if (dir == "south") message_vision("$N四处张望了一下，溜出了休息室。\n", me); return 1;` —— 向南离开休息室时广播一条消息，随后 `return 1` 允许离开。
- **ex 实现位置**：
  - `data/world/pk.ucl` 第 41-52 行：`rooms "ready"` 块，**无 `valid_leave`**，只有 `room_exits` `south = rooms.entry.id`（方向可通，符合 LPC `return 1` 允许离开）。
  - **离开消息广播**（已修复）：`lib/kantele/character/events/move_event.ex`：
    - 新增 `@room_leave_messages` 映射，配置 `{"pk:ready" => %{"south" => "$N四处张望了一下，溜出了休息室。\n"}}`；
    - 在 `commit/2` 移动管道中，`move(:from, old_room, ...)` 之后插入 `broadcast_room_leave_message/3`，按 `{old_room, exit_name}` 查表，命中则向旧房间广播（排除离开者本人 `conn.character.pid`），将 `$N` 替换为角色姓名。
    - 不修改 `valid_leave` / `exit_vetoes` 阻断逻辑，避免将玩家锁在房间里。
- **判定**：方向可通 + 离开广播消息均已实现，与 LPC `valid_leave` `return 1` + `message_vision` 等价 ✅（此前的已知差异已通过方案 A 修复）。

---

## 块 3：npc/wu.c（乌老大，ask_me/ask_skill/ask_dao/attempt_apprentice/recognize_apprentice/do_sign/do_join/unconcious）

- **LPC 源文件**：`C:/files/git/mud/d/pk/npc/wu.c`
- **原注释内容**：
  - `ask_me()`（“屠人大赛”/“屠人比赛”/“屠人赛”）：`PK_D->is_pking()` → "现在屠人大赛正在举行呢，你想干什么？"；`PK_D->is_ready()` → "很好，现在屠人大赛正要开始，你要报名(sign)么？"；否则 → "屠人大赛？你慢慢等着吧。要是无聊，现在要是想进去玩玩(join)也行。"
  - `ask_skill()`（“瀑落九霄”）：`can_perform/biyan-dao/luo` → 已教完；family != 灵鹫宫 && != 碧刀门 → 拒；`byan-dao < 1` → 未练过；family == 灵鹫宫 && `gongxian < 250` → 无功劳；`force < 120` → 内功不够；`max_neili < 1000` → 内力太弱；`byan-dao < 80` → 火候不够；否则授「瀑落九霄」，`improve_skill(blade/biyan-dao/martial-cognize, 1500000)`，置 `can_perform/biyan-dao/luo = 1`，灵鹫宫扣 `gongxian 250`。
  - `ask_dao()`（“绿波香露刀”/xianglu dao）：family != 灵鹫宫 && != 碧刀门 → 拒；`master_id != xuzhu zi && != wu laoda` → 拒；`byan-dao < 100` → 先学刀法；xianglu dao 所有者检查（是自己/别人/碧刀门徒弟/灵鹫宫弟子/其他人）分别回复；否则给 xianglu dao，`query("count") > 0` 时额外给 yuping 解药，`count - 1`。
  - `attempt_apprentice(ob)`：`! permit_recruit(ob)` → 拒；`haha` + `say 不错！不错！` + `say 我回疆碧刀门人才稀少……就收下你吧。` + `recruit ob`。
  - `do_sign()`：房间广播签到文案；`combat_exp < 10000` → "就你这点本事？只好参加被屠大赛！"；`PK_D->reject_join(me)` → NPC say 拒绝；`is_riding` → 下马；`deep_inventory` 携人 → 飞踢 + `receive_damage("qi", 50)`；否则移入 `/d/pk/ready`，准备室广播入场。
  - `do_join()`：`PK_D->is_pking()` → 拒；`PK_D->is_ready()` → 拒；否则广播 "我进去溜达溜达"，`PK_D->join_competition(me)` → 送入屠人场随机房间。
  - `recognize_apprentice(ob, skill)`：family != 灵鹫宫 → heng/say 拒；`master_id != xuzhu zi` → grin/say 拒；`skill != byan-dao && skill != blade` → consider/say 拒；`skill == blade && blade > 179` → hmm/say 拒；`! temp can_learn/wulaoda` → qnod/say 教碧烟刀法 + 置标记；return 1。
  - `unconcious()`：`die()`。
  - UNHANDLED FUNCTIONS：attempt_apprentice、do_join、do_sign、recognize_apprentice、unconcious。
- **ex 实现位置**：
  - ask_me：`data/world/pk.ucl` 第 283 行 `ask_handler = "Kantele.NPC.MeInquiries"`；`lib/kantele/npc/me_inquiries.ex` 第 280-293 行 `run(_asker, _npc, :wu)`，三态门控与文案与 LPC `ask_me` 一一对应。
  - ask_skill：`lib/kantele/npc/me_inquiries.ex` 第 295-353 行 `run(asker, npc, :wu_skill)`，门控与 LPC `ask_skill` 一一对应（`can_perform/biyan-dao/luo`，family 灵鹫宫/碧刀门，`byan-dao>=1`，灵鹫宫 `gongxian>=250`，`force>=120`，`max_neili>=1000`，`byan-dao>=80`，`improve_skill(blade/biyan-dao/martial-cognize)`，置 `can_perform/biyan-dao/luo`，灵鹫宫 `gongxian-250`）。
  - ask_dao：`lib/kantele/npc/me_inquiries.ex` 第 355-383 行 `run(asker, npc, :wu_dao)` + 第 495-576 行 `grant_dao`/`dao_owner`/`grant_item`，与 LPC `ask_dao` 一一对应（family，`master_id` xuzhu zi/wu laoda，`byan-dao>=100`，xiangludao 单例所有者检查，给刀，`yuping` count 门控 via `SingletonItems.claim(@yu_ping_gate, :used)`）。
  - do_sign：`lib/kantele/world/npc_actions/sign.ex`（全 124 行），LPC `do_sign` 全链（签到广播 → `combat_exp<10000` → `Pkd.reject_join` → `is_riding` → 携人检查 → 飞踢 + qi-50 → 移入 `pk:ready` → 准备室广播入场）。
  - do_join：`lib/kantele/world/npc_actions/join.ex`（全 62 行），LPC `do_join` 全链（`is_pking`/`is_ready` 门控 → `Pkd.join_competition` → 送入随机 PK 房间 `pk:turen1..12`）。
  - `unconcious`：`lib/kantele/feature_damage.ex` `unconcious/1` 通用机制（→死亡），等价 LPC `unconcious() { die(); }`。
  - `attempt_apprentice`：ex 通用 `Kantele.Character.Family.attempt_apprentice/3`（家族门槛判定：no_family / already / other_family → willing?），**无 wu 专属文案**（haha/不错/就收下你吧）与 `recruit` 动作。
  - `recognize_apprentice`：`lib/kantele/sect_master.ex` `check_recognize_gate/3` 的 profiles 含 huashan_feng/huashan_linghu/hu_cheng/gaibang_ada/xieyan，**不含 wu/pk**；wu UCL 角色块（`pk.ucl` 第 278-338 行）无 `teach.recognize` 配置。LPC 专属门控（family/灵鹫宫、master/xuzhu zi、skill byan-dao/blade、blade > 179、temp can_learn/wulaoda）在 ex 中未等价体现。
- **判定**：
  - ask_me / ask_skill / ask_dao / do_sign / do_join / unconcious 已全部实现 ✅
  - attempt_apprentice：ex 通用机制覆盖拜师门槛，LPC 专属文案与 recruit 动作未等价 ⚠️
  - recognize_apprentice：无 wu 专属分支，LPC 专属门控未等价 ⚠️ 缺口

---

合计：3 个块。entry.c valid_leave 已实现；ready.c valid_leave 方向可通 + 离开广播消息已通过 `move_event.ex` 方案 A 修复；wu.c 的 ask_me/ask_skill/ask_dao/do_sign/do_join/unconcious 已全部实现；差异点为 wu attempt_apprentice 专属文案、wu recognize_apprentice 专属门控，上述两项为已知差异，已在本记录中说明。`pk.comments.txt` 已清空。
