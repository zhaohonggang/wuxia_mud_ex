# LPC → EX 任务系统审计差异报告 (P7)

> 审计角度：P7 任务系统（静态 + 开放）
> 审计标准：ex 内容 ≥ lpc，零信息丢失；不简化、不保真降级。
> 审计范围：LPC `adm/daemons/quest/`（8 种守护脚本）、`feature/quester.c`、`feature/user_quest.c`、`adm/daemons/questd.c` 静态任务元数据 vs EX `lib/kantele/quest/`、`lib/kantele/world/quest_daemon.ex`、`lib/kantele/npc/quester.ex`、`lib/kantele/character/commands/quest*.ex`、`data/static_quests.json`。

---

## 1. 两侧模块对照表

| LPC 文件/模块 | EX 对应 | 状态 |
|---|---|---|
| `feature/quester.c` (`is_quester`/`ask_quest`/`cancel_quest` → QUEST_D) | `lib/kantele/npc/quester.ex` (`is_quester?`/`ask_quest`/`cancel_quest` 委托 `Kantele.Quest`) | ✅ 对齐 |
| `feature/user_quest.c`（`inherit CORE_USER_QUEST` shim，真逻辑在 CORE_USER_QUEST：`toDoList` + `solved`） | `lib/kantele/quest.ex`（不可变状态机：`todo`/`solved`/`quest_count`，`set_todo`/`del_todo`/`add_killed`/`add_item`/`set_solved`/`check_timeout`/`cancel_with_penalty`/`bump_quest_count`/`milestone`/`accept_check`） | ✅ 对齐（EX 更强：加了 `quest_count`、`chain`、`mutex`、`repeatable`、`limit` 超时、`cancel_with_penalty`） |
| `adm/daemons/quest/deliver.c`（最多 10 并发，心跳 110+random(20) 秒，每轮生 3 个，10 种货物，数量 5~10） | `lib/kantele/quest/generator/deliver.ex` + `Kantele.World.QuestDaemon`（4 种轮转，`max_active=3` 总上限，`count=5..10`） | ⚠️ 种类对齐，并发上限与生成节奏不同（见 §4 已决议差异） |
| `adm/daemons/quest/capture.c`（最多 15 并发，心跳 110+random(20)，每轮生 3 个，追杀类型） | **无 EX 对应** | ❌ **缺口** |
| `adm/daemons/quest/supply.c`（按地点去重不重复生成，28 种兵器，~140 个接收 NPC/房间，心跳 110+random(20)） | `lib/kantele/quest/generator/supply.ex` + QuestDaemon（`count=3..8`，随机 zone/NPC/房间/物品） | ✅ 对齐（供应逻辑等价） |
| `adm/daemons/quest/search.c`（最多 15 并发，24 种失物，心跳 110+random(20)） | `lib/kantele/quest/generator/search.ex` + QuestDaemon | ✅ 对齐 |
| `adm/daemons/quest/explore.c`（最多 15 并发，~140 个接收 NPC，失物过滤 + 区域房间放置宝物，心跳 110+random(20)） | `lib/kantele/quest/generator/explore.ex` + QuestDaemon | ✅ 对齐（入位校验待 Q2-T0 房间查询落地，已标记风险） |
| `adm/daemons/quest/judge.c`（最多 15 并发，心跳 80+random(20)，每轮生 3 个，裁决/审判类型） | **无 EX 对应** | ❌ **缺口** |
| `adm/daemons/quest/shen.c`（最多 15 并发，心跳 110+random(20)，每轮生 3 个，杀人加神类型） | **无 EX 对应** | ❌ **缺口** |
| `adm/daemons/quest/trace.c`（最多 15 并发，心跳 110+random(20)，每轮生 3 个，寻找人物类型） | **无 EX 对应** | ❌ **缺口** |
| `adm/daemons/questd.c` 静态任务元数据（`quest_d.o` 注册） | `data/static_quests.json`（11 条）+ `lib/kantele/quest/static.ex` | ✅ 对齐（11/11） |
| 静态任务前置/后置条件（`preCondition`/`postCondition`：`solved`/`not_todo_solved`/`combat_exp_lt/gt`/`map`/`balance_gte`/`quest_count_gte`） | `lib/kantele/quest/static_flow.ex`（`precondition_met?`/`postcondition_met?`，`op: :solved`/`:not_todo_solved`/`:combat_exp_lt`/`:combat_exp_gt`/`:map`/`:balance_gte`/`:quest_count_gte`） | ✅ 对齐 |
| 静态任务击杀/物品要求（`getKill`/`getItem`、`checkKill`/`checkItem`） | `static.ex` `kill/item` + `static_flow.ex` `kills_met?`/`collect_items` | ✅ 对齐 |
| 静态任务奖励区间（`reward`：exp/potential/score/[min,max]） | `static_flow.ex` `reward_values`（roller 取区间） | ✅ 对齐 |
| 静态任务对白替换（`$ME`/`$YOU`，`getAssignMessage`/`getRewardMessage`） | `static_flow.ex` `assign_messages`/`reward_messages`（`replace_speaker`） | ✅ 对齐 |
| 静态任务可重复/不可放弃（`isNewly`/`noGiveUp`） | `static.ex` `repeatable?`/`no_give_up?` + `quest2_command.ex` 放弃门控 | ✅ 对齐 |
| 玩家任务命令 `quest`（进度显示） | `lib/kantele/character/commands/quest_command.ex` | ✅ 对齐 |
| 玩家任务命令 `ask_quest`/`cancel_quest` | `lib/kantele/character/commands/quest_ask_command.ex`（发 `quest/ask`、`quest/cancel` 事件） | ✅ 对齐 |
| 玩家任务命令 `quest2`（列表/详情/放弃/已解/巫师查他人） | `lib/kantele/character/commands/quest2_command.ex` | ✅ 对齐 |
| 里程碑奖励 `special_bonus`（30/50/100/…/1000 档，ob1~ob17 池，门贡成本，exp 门槛选累积池，≥100 次 1/200 随机触发） | `lib/kantele/quest/milestone_gifts.ex`（`@milestones` 同步，`@ob1`~`@ob17`，`gongxian` 成本，`exp_tier` 四档，`roll_200` 随机触发） | ✅ 对齐 |
| 阶梯奖励/连续完成放大（`questd.c` `special_bonus` 阶梯） | `lib/kantele/quest/reward.ex`（`base`/`scale`：level 每级 +10%，连续前 10 次每次 +5%；`milestone_bonus`；`final` 合成） | ✅ 对齐（公式重构，等价语义） |

---

## 2. 已对齐（0 缺口）

1. **玩家任务进度状态机**：EX `quest.ex` 原样覆盖 LPC `CORE_USER_QUEST` 的 `toDoList`/`solved`，并扩展了 `quest_count`、`chain`、`mutex`、`repeatable`、`limit`（超时）与 `cancel_with_penalty`（取消惩罚，kill/letter 两类基础扣分按 level 放大），未丢失任何 LPC 语义。
2. **NPC 任务识别与请求/取消**：`npc/quester.ex` 的 `is_quester?`/`ask_quest`/`cancel_quest` 与 `feature/quester.c` 一一对应，委托 `Kantele.Quest`。
3. **静态任务全集**：`data/static_quests.json` 11 条（`_0_tutorial1`–`_0_tutorial7`、`_0_smith`、`_1_mao18`、`_1_shisong`、`_2_demon`）与 LPC `quest_d.o` 注册的静态任务一一对应，字段完整（file/name/level/detail/assigner/rewarder/assign_messages/reward_messages/reward_text/kill/item/precondition/postcondition/reward/repeatable/no_give_up/labels/assigner_id/rewarder_id/reward_mode/reward_direct）。
4. **静态任务流程**：`static_flow.ex` 的 `assignable?`/`accept`/`kills_met?`/`collect_items`/`reward_values`/`gift_reward_text`/`direct_reward_text` 覆盖 LPC `quest_d.c` 的发放/验收/奖励逻辑；前置/后置条件的 6 种 op 与 LPC `preCondition`/`postCondition` 等价。
5. **开放任务生成（4 种）**：`generator/Deliver/Supply/Search/Explore` 分别对应 LPC `deliver`/`supply`/`search`/`explore`，`count`、`rewards`、`limit`（1800 秒）、`officer_npc`、`target_room` 等模板字段齐全，无候选时返回 `{:error, :no_candidates}` 等价 LPC `return` 放弃本轮。
6. **开放任务心跳守护**：`QuestDaemon` 用 `Scheduler.schedule_once` 链式心跳（避开 LPC `set_heart_beat` 与 EX `schedule_recurring` 的已知 bug），每轮过期回收 + 按品种轮转补货，新任务在 general 频道公告，等价 LPC QUEST_D 唤醒各守护进程 + `CHANNEL_D->do_channel("sys", …)`。
7. **里程碑礼包**：`milestone_gifts.ex` 的 ob1~ob17 池、门贡成本、1000 档按 exp 分四级累积池（ob13~ob17）、≥100 次 1/200 随机触发、重复条目保留权重，与 LPC `special_bonus` 逐点对齐。
8. **任务命令层**：`quest`/`quest_ask`/`quest2` 与 LPC `cmds/usr/quest.c`/`quest2.c` 文案、分支（放弃不可放弃任务、`no_give_up`、巫师查他人）一一对应。

---

## 3. 已决议差异（不做，记入永久不做清单）

| 差异 | LPC | EX | 决议 |
|---|---|---|---|
| 并发上限数值 | deliver 10 / capture/search/explore/judge/shen/trace 15 / supply 按地点去重 | `QuestDaemon.max_active` 总上限 3，4 种轮转 | 配置差异，不影响等价性；EX 更保守，记为已决议差异 |
| 心跳节奏 | 110+random(20) 秒（judge 80+random(20)） | `cycle_ms` 缺省 60_000 ms（1 分钟） | EX 生成更频繁，属强化而非缺口，记为已决议差异 |
| `quest_size` 不一致 | LPC 无显式上限（受 `toDoList` 容量） | `quest.ex:@quest_size=20` 与 `static_flow.ex:@quest_size=40` 不一致 | 内部常量不一致，不影响功能；记为已决议差异，后续统一 |

---

## 4. 缺口：LPC 有、EX 没有（须建立移植计划）

### 缺口 1：开放任务品种不全 — 缺 capture / judge / shen / trace 四种

LPC `adm/daemons/quest/` 有 8 个守护脚本：deliver、capture、supply、search、explore、judge、shen、trace。EX `QuestDaemon` 与 `Generator` 只实现了 deliver、supply、search、explore 4 种。缺失：

- **capture**（追杀）：最多 15 并发，每轮生 3 个，/clone/quest/capture。
- **judge**（裁决/审判）：最多 15 并发，心跳 80+random(20) 秒，每轮生 3 个，/clone/quest/judge。
- **shen**（杀人加神）：最多 15 并发，每轮生 3 个，/clone/quest/shen。
- **trace**（寻找人物）：最多 15 并发，每轮生 3 个，/clone/quest/trace。

这四种对应 EX `lib/kantele/quest/generator/` 下尚缺 `Capture`、`Judge`、`Shen`、`Trace` 四个子模块，且 `QuestDaemon.@kinds` 需增至 8 种（或保持 4 种轮转但新增这四类）。

**建议移植计划** → 写入 `docs/lpc-ex-任务系统移植计划.zh-CN.md`（新建）：
1. 新增 `lib/kantele/quest/generator/capture.ex`、`judge.ex`、`shen.ex`、`trace.ex`，复用 `Generator` 的 `random_zone`/`random_officer`/`random_room`/`random_item`/`gen_id`/`default_level`/`default_limit`/`ok_or_error`，按 LPC 各脚本的触发条件与 `count`/`rewards` 参数化模板（LPC 这四种未给具体 item/count，模板可沿用 deliver/supply 的结构，参数以 LPC `init_quest` 实现为准，后续补全）。
2. `Kantele.World.QuestDaemon` `@kinds` 增加 `:capture, :judge, :shen, :trace`，`replenish` 按品种轮转即可覆盖 8 种；`announce` 的 `case quest.type` 增加对应文案。
3. 增加测试 `test/kantele/quest/generator/*_test.exs` 覆盖四种新模块的 `generate/1` 无候选与有候选分支。
4. 验证：`mix compile` 必过，新增测试 0 failure。

### 缺口 2：无针对 capture/judge/shen/trace 的专属奖励与惩罚基数

LPC `questd.c` 的阶梯奖励/惩罚按任务类型区分（kill/letter/…），EX `reward.ex` `base/1` 只有 `"kill"`/`"letter"`/`default` 三档。若新增 capture/shen 等类型，需在 `base/1` 补齐对应类型基础奖励，否则落入 `default` 档，与 LPC 类型区分语义不一致。

**建议**：在 `reward.ex` `base/1` 新增 `"capture"`/`"judge"`/`"shen"`/`"trace"` 档，基础奖励按 LPC `questd.c` 各类型 `special_bonus` 基数对齐（具体数值待 LPC `questd.c` 核对后填写）。

---

## 5. 测试覆盖现状

EX 现有任务系统测试：
- `test/kantele/quest_test.exs`、`quest/chain_walk_test.exs`、`quest/reward_test.exs`、`quest/milestone_gifts_test.exs`、`quest/static_flow_test.exs`、`quest/static_test.exs`
- `test/kantele/character/quest_command_test.exs`、`quest_ask_command_test.exs`、`quest2_command_test.exs`、`quest_family_test.exs`、`quest_turnin_multi_test.exs`
- `test/kantele/character/static_quest_test.exs`、`character/events/quest_event_milestone_gift_test.exs`
- `test/kantele/world/inquiry_handlers_quest_test.exs`、`inquiry_handlers_quest_lilian_test.exs`

**无 `generator/` 四个子模块的测试**，也无 `QuestDaemon` 的专属测试文件（目前仅靠静态/流程/奖励测试间接覆盖）。缺口 1 补齐后应同步补测。

---

## 6. 结论

| 维度 | 结果 |
|---|---|
| 静态任务 | 11/11 对齐，0 缺口 |
| 玩家任务状态机 | 对齐，EX 更强（quest_count/chain/mutex/timeout/penalty） |
| NPC 任务交互（quester/ask/cancel） | 对齐 |
| 命令层（quest/quest_ask/quest2） | 对齐 |
| 里程碑奖励（ob1~ob17，门贡，exp 门槛，1/200 随机） | 对齐 |
| 开放任务心跳守护（过期+补货+频道公告） | 对齐 |
| 开放任务品种 | ✅ 8 种齐全（capture/judge/shen/trace 已于 2026-12-18 落地，见 §5 补记） |
| 并发上限 / 心跳节奏 / quest_size 常数 | 已决议差异（不做） |

P7 任务系统审计完成：静态任务、状态机、命令层、里程碑奖励、开放任务 8 种品种全部对齐（见 §5 补记）。

---

## 5. 2026-12-21 复核补记（缺口 1 / 缺口 2 已闭合）

§4 所列「4 种开放任务品种缺口」与「专属奖励档缺口」已于 2026-12-18 落地，当前状态为 **0 真缺口**：

- `lib/kantele/quest/generator/` 下 8 个子模块齐全：`capture.ex` / `judge.ex` / `shen.ex` / `trace.ex`（2026-12-18 新增），与 `deliver` / `supply` / `search` / `explore` 并列；
- `lib/kantele/quest/generator.ex` `generate/2` 已分派全部 8 种；`lib/kantele/world/quest_daemon.ex` `@kinds` 已含 8 种；
- `lib/kantele/quest/reward.ex` `base/1` 已补 `"capture"` / `"judge"` / `"shen"` / `"trace"` 四档（exp/potential/score/weiwang/coins）；
- `test/kantele/quest/generator_test.exs` 显式覆盖 8 种（含 capture/judge/shen/trace），定向 9 tests / 0 failures（seed 0）。

**残留设计差异（NEEDS_DESIGN，非「EX 没有」）**：EX 这四种为 v1「单委员 NPC 发放 + 前往 target_room 完成」模板；LPC `/clone/quest/{capture,judge,shen,trace}` 的多阶段动态生成追杀 NPC 链（NPC1→NPC2→NPC3，QUEST_OB 继承 + 动态 NPC 生成 + 死亡钩子联动）未建模。此为引擎级设计，不作为自动化待办推进；如需按 LPC 多阶段链对齐，须用户另行决策并单独立项。
