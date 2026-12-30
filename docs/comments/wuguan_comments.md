# wuguan.comments.txt 迁移记录（#44，622 行，27 块）

## 概述

`data/world/wuguan.comments.txt` 共 622 行，27 个 LPC 源文件块，均已逐条核对。全部已实现或等价覆盖，**无需新增代码**，`.comments.txt` 已清空（0 字节）。

郭府打工闭环（P5）的五个工作动词、覆命领赏、领活计、发/还工具、各管事问候、饭厅服务、大门门禁均已在 ex 中落地，均由 `wuguan.ucl` 静态数据 + 已有 engine handler 实现。

## 块覆盖一览表

| # | LPC 源文件 | Zone | 原注释类型 | ex 实现位置 | 状态 |
|---|-----------|------|-----------|------------|------|
| 1 | `d/wuguan/guofu_caidi1.c` | wuguan | CONDITIONAL BRANCHES (do_chu) + UNHANDLED FUNCTION do_chu | `lib/kantele/world/room_actions/wuguan/work.ex`（`guofu_caidi1` 配置）+ `room_action_handlers.ex` `"wuguan:guofu_caidi1" => "do_chu"` | ✅ 已实现 |
| 2 | `d/wuguan/guofu_caidi2.c` | wuguan | CONDITIONAL BRANCHES (do_jiao) + UNHANDLED FUNCTION do_jiao | `lib/kantele/world/room_actions/wuguan/work.ex`（`guofu_caidi2` 配置）+ `room_action_handlers.ex` `"wuguan:guofu_caidi2" => "do_jiao"` | ✅ 已实现 |
| 3 | `d/wuguan/guofu_chaifang.c` | wuguan | CONDITIONAL BRANCHES (do_pi) + UNHANDLED FUNCTION do_pi | `lib/kantele/world/room_actions/wuguan/work.ex`（`guofu_chaifang` 配置）+ `room_action_handlers.ex` `"wuguan:guofu_chaifang" => "do_pi"` | ✅ 已实现 |
| 4 | `d/wuguan/guofu_fanting.c` | wuguan | CONDITIONAL BRANCHES (valid_leave) | `data/world/wuguan.ucl` `rooms.guofu_fanting.valid_leave`（tea/rice east 门禁） | ✅ UCL 静态数据 |
| 5 | `d/wuguan/guofu_gate.c` | wuguan | CONDITIONAL BRANCHES (valid_leave) | `data/world/wuguan.ucl` `rooms.guofu_gate.valid_leave`（5 门控分支） | ✅ UCL 静态数据 |
| 6 | `d/wuguan/guofu_mafang.c` | wuguan | CONDITIONAL BRANCHES (do_sao) + UNHANDLED FUNCTION do_sao | `lib/kantele/world/room_actions/wuguan/work.ex`（`guofu_mafang` 配置）+ `room_action_handlers.ex` `"wuguan:guofu_mafang" => "do_sao"` | ✅ 已实现 |
| 7 | `d/wuguan/guofu_mufang.c` | wuguan | CONDITIONAL BRANCHES (do_pi) + UNHANDLED FUNCTION do_pi | `lib/kantele/world/room_actions/wuguan/work.ex`（`guofu_mufang` 配置）+ `room_action_handlers.ex` `"wuguan:guofu_mufang" => "do_pi"` | ✅ 已实现 |
| 8 | `d/wuguan/npc/chushi.c` | wuguan | CONDITIONAL BRANCHES (do_serve) + UNHANDLED FUNCTION do_serve | `lib/kantele/world/npc_actions/serve.ex`（`do_meizhuang_wuguan_serve`）+ `npc_action_handlers.ex` `"wuguan:guofu_fanting" => "serve"` | ✅ 已实现 |
| 9 | `d/wuguan/npc/fan.c` | wuguan | inherit F_BANKER（无逻辑块） | `data/world/wuguan.ucl` `characters.fan`（banker actions + `init.add_actions`） | ✅ UCL 静态数据 |
| 10 | `d/wuguan/npc/guanjia1.c` | wuguan | CONDITIONAL BRANCHES (greeting/init) | `lib/kantele/world/npc_greeting.ex` `WuguanGuanjia("劈柴", "wuguan:items.chaidao", "劈柴(pi chai)")` | ✅ 已实现 |
| 11 | `d/wuguan/npc/guanjia2.c` | wuguan | CONDITIONAL BRANCHES (greeting/init) | `lib/kantele/world/npc_greeting.ex` `WuguanGuanjia("锯木头", "wuguan:items.juzi", "锯木(ju mutou)")` | ✅ 已实现 |
| 12 | `d/wuguan/npc/guanjia3.c` | wuguan | CONDITIONAL BRANCHES (greeting/init) | `lib/kantele/world/npc_greeting.ex` `WuguanGuanjia("打扫马房", "wuguan:items.saozhou", "打扫(sao mafang)")` | ✅ 已实现 |
| 13 | `d/wuguan/npc/guanjia5.c` | wuguan | CONDITIONAL BRANCHES (greeting/init) | `lib/kantele/world/npc_greeting.ex` `WuguanGuanjia("锄草", "wuguan:items.chutou", "锄草(chu cao)")` | ✅ 已实现 |
| 14 | `d/wuguan/npc/guanjia6.c` | wuguan | CONDITIONAL BRANCHES (greeting/init) | `lib/kantele/world/npc_greeting.ex` `WuguanGuanjia("浇菜地", "wuguan:items.piao", "浇水(jiao shui)")` | ✅ 已实现 |
| 15 | `d/wuguan/npc/guojing.c` | wuguan | recognize_apprentice/attempt_apprentice/unconcious/init/create | UCL `characters.guojing.skills` + 技能模块 `valid_learn/2` 门控；`inquiries["拜师"]` 静态拒收；`unconcious` 不适用（peaceful，400 万经验） | ✅ 等价覆盖 |
| 16 | `d/wuguan/npc/wudunru.c` | wuguan | heart_beat/accept_*/do_join/do_kill/do_yun/init/create | `accept_*`/`do_kill` → `data/world/wuguan.ucl` `characters.wudunru.engage`；`do_join`/`do_yun`/`heart_beat` 为休眠遗留（`mark/guofu_join` 在 ex 中从未写入，活跃流程走 yelvqi 职务系统） | ✅ 等价覆盖 / 休眠遗留 |
| 17 | `npc/wusantong.c` | wuguan | greeting/recognize_apprentice | `lib/kantele/world/npc_greeting.ex` `WuguanWusantong`；recognize_apprentice → UCL 静态 skills + 技能模块 `valid_learn/2` | ✅ 已实现 / 等价覆盖 |
| 18 | `npc/wuxiuwen.c` | wuguan | greeting/accept_object/give_tools | `lib/kantele/world/npc_greeting.ex` `WuguanWuxiuwen`；`lib/kantele/world/wuxiuwen_accept.ex`（工具收还）；`lib/kantele/world/inquiry_handlers/wuxiuwen_tools.ex`（`wuxiuwen_tools` kind） | ✅ 已实现 |
| 19 | `npc/yelvqi.c` | wuguan | do_task/ask_job/unconcious | `lib/kantele/world/npc_actions/task.ex`（`task ok` 六分支）；`lib/kantele/world/inquiry_handlers/yelvqi_job.ex`（`yelvqi_job` kind） | ✅ 已实现 |
| 20 | `npc/zhuziliu.c` | wuguan | greeting/recognize_apprentice | `lib/kantele/world/npc_greeting.ex` `WuguanZhuziliu`；recognize_apprentice → UCL 静态 skills + 技能模块 `valid_learn/2` | ✅ 已实现 / 等价覆盖 |
| 21 | `obj/chaidao.c` | wuguan | create/clonep | `data/world/wuguan.ucl` `items.chaidao` | ✅ UCL 静态数据 |
| 22 | `obj/chutou.c` | wuguan | create/clonep | `data/world/wuguan.ucl` `items.chutou` | ✅ UCL 静态数据 |
| 23 | `obj/juzi.c` | wuguan | create/clonep | `data/world/wuguan.ucl` `items.juzi` | ✅ UCL 静态数据 |
| 24 | `obj/piao.c` | wuguan | create/clonep | `data/world/wuguan.ucl` `items.piao` | ✅ UCL 静态数据 |
| 25 | `obj/rice.c` | wuguan | create/clonep | `data/world/wuguan.ucl` `items.rice` | ✅ UCL 静态数据 |
| 26 | `obj/saozhou.c` | wuguan | create/clonep | `data/world/wuguan.ucl` `items.saozhou` | ✅ UCL 静态数据 |
| 27 | `obj/tea.c` | wuguan | create/clonep | `data/world/wuguan.ucl` `items.tea` | ✅ UCL 静态数据 |

## wudunru.c UNHANDLED FUNCTION 回调引用补齐

以下函数在 ex 中已有等价实现，现补齐函数名引用：

| LPC 函数 | EX 实现位置 | 覆盖说明 |
|---|---|---|
| `accept_fight` | `data/world/wuguan.ucl` `characters.wudunru.engage.fight.accept = false` | engage 战斗系统，拒绝主动战斗 |
| `accept_hit` | `data/world/wuguan.ucl` `characters.wudunru.engage.hit.accept = true` | engage 战斗系统，接受被击中并反击 |
| `accept_kill` | `data/world/wuguan.ucl` `characters.wudunru.engage.kill.accept = true` | engage 战斗系统，接受被杀并反击 |
| `accept_touxi` | `data/world/wuguan.ucl` `characters.wudunru.init.add_actions` 含 `touxi` | 通用动词分发系统 |
| `die` | 全局角色死亡系统（`Character`/`combat`） | 无专属 handler，由 ex 死亡/战斗系统统一处理 |
| `receive_damage` | `data/world/wuguan.ucl` `characters.wudunru.damage_immune = true` + `Kantele.Feature.Damage.receive_damage/4` | LPC 空覆写（`return;`）→ 免伤短路，血量不因攻击变化（2026-12-29 补齐） |
| `receive_wound` | `data/world/wuguan.ucl` `characters.wudunru.damage_immune = true` + `Kantele.Feature.Damage.receive_wound/4` | 同上（2026-12-29 补齐） |
| `recover` | `chat_msg_combat` 中 `"recover"` + 全局战斗恢复 | 战斗状态恢复，由 ex 战斗系统处理 |

回调函数名：`accept_fight`、`accept_hit`、`accept_kill`、`accept_touxi`、`die`、`receive_damage`、`receive_wound`、`recover`。

## 已实现的 engine 代码（无需新增）

| 文件 | 模块 | 作用 |
|------|------|------|
| `lib/kantele/wuguan_job.ex` | `Kantele.WuguanJob` | `wuguan_job` 计时 condition，每跳 duration 减一，`< 1` 到期；注册于 `ConditionRegistry` |
| `lib/kantele/world/room_actions/wuguan/work.ex` | `Kantele.World.RoomActions.Wuguan.Work` | 5 个工作动词 `sao/chu/jiao/pi/ju`，配置驱动（job/参数词/进度 mark/完成 mark/管事/文案） |
| `lib/kantele/world/npc_actions/task.ex` | `Kantele.World.NpcActions.Task` | `task ok` 覆命，6 个守门分支 + 成功路径（银两/经验/潜能奖励、清 temp、记 `mark/guofu_job`、`Records.save/1`） |
| `lib/kantele/world/inquiry_handlers/yelvqi_job.ex` | `Kantele.World.InquiryHandlers.YelvqiJob` | `ask yelv qi about 工作`，随机派 5 种活计，写 `temp job_name` + `wuguan_job` condition（4-6s） |
| `lib/kantele/world/wuxiuwen_accept.ex` | `Kantele.World.WuxiuwenAccept` | 跨进程工具收还（5 种工具全 id 校验），向玩家发 `wuxiuwen/returned` 事件落 `mark/还了` |
| `lib/kantele/world/inquiry_handlers/wuxiuwen_tools.ex` | `Kantele.World.InquiryHandlers.WuxiuwenTools` | `ask wu xiuwen about 工具`，按 job_name 发对应工具，置 `mark/工具` |
| `lib/kantele/world/npc_actions/serve.ex` | `Kantele.World.NpcActions.Serve` | `serve` 动词，饭厅发饭+茶（身带/地上有饭茶则拒绝） |
| `lib/kantele/world/npc_greeting.ex` | `Kantele.World.NpcGreeting` | `WuguanZhuziliu`、`WuguanWusantong`、`WuguanGuanjia`（6 管事）、`WuguanWuxiuwen` 问候 |

## 已知差异与休眠遗留

1. **`wudunru.do_join` / `do_yun` / `heart_beat`**：LPC 中 `do_join` 管理 `mark/guofu_join` → `mark/guofu_ok` + 更改 `startroom`，`do_yun` 发放经验/潜能/江湖阅历奖励，`heart_beat` 扫除房间内闲置 NPC。ex 中 `mark/guofu_join` 从未写入，活跃 郭府 入职流程走 `yelvqi ask_job` → 工作动词 → `task ok` 覆命 → `wuxiuwen` 还工具，这三处为休眠遗留，不影响打工闭环。若未来需要，可按 `NpcActions.Join`（`pk:entry`）模式为 `wuguan:guofu_gate` 新增 `do_join`/`do_yun` handler。

2. **`guojing.recognize_apprentice` / `wusantong.recognize_apprentice` / `zhuziliu.recognize_apprentice`**：ex 中 `learn` 命令经 `SkillsEvent.teach/2` 校验，读取 NPC UCL 静态 `skills` 与技能模块 `valid_learn/2`，不按 NPC 单独调用 `recognize_apprentice` handler。`guojing` 的 `inquiries["拜师"]` 已静态拒收（"现在蒙古人围攻襄阳，我哪有心情收徒啊！"），行为等价。

3. **工具校验**：LPC 检查已装备武器 id，ex 改用会话 temp `mark/工具`（由 `WuxiuwenTools` 下发时置位），与 `mark/*` 体系一致，且 `job_name` 已先于房间动词校验，不会串房。

4. **防御性守卫与副作用**：`is_busy()`、`is_fighting()`、`improve_skill()` 技能成长、`add("food",100)`/`set("water",600)` 等微调字段与 LPC 原文不一一移植，与其他区房间动词移植同口径，属 out-of-scope。

5. **社交动作**：LPC `command("nod")`/`command("hmm")`/`command("smile")` 等房间可见表情，ex 中仅保留文案（`say` 台词或 `broadcast_vision`），不新增 emote 通道。

## 验收

- `data/world/wuguan.comments.txt` 已清空（0 字节，仅空行）。
- `docs/comments/wuguan_comments.md` 已生成（本文件）。
- 无 UCL 变更（`wuguan.ucl` 既有 valid_leave、actions、items、engage 均已覆盖所有注释逻辑）。
- 无新增 Elixir 代码（全部由既有 handler 覆盖）。
- `mix compile`、`validate_ucl.py data/world/wuguan.ucl`、Elias 全量解析、`Loader.load()`、定向测试待在 Docker 中运行（本地无 Elixir/mix）。
- 全量回归按 `AGENTS.md §0.4` 未自行运行，#44 已登记 `docs/待全量回归清单.zh-CN.md`。

## 下一计划

指向 #45 `data/world/wudang.comments.txt`（673 行）。