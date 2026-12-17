# team 阵法 / PK / 结义 移植计划（第 10 项缺口）

> 对应 `IMPLEMENTATION_GAP.md` 第 10 项「team 阵法/PK/结义简化」。
> LPC 源码：`mud/cmds/std/team.c` + `cmds/std/team/{with,talk,dismiss,kick,kill,form,swear}.c`、
> `cmds/usr/league.c`、`adm/daemons/leagued.c`、`adm/daemons/pkd.c`、`cmds/usr/pkd.c`、
> `cmds/std/fight.c`。
> EX 现有：`lib/kantele/character/commands/team_command.ex`、`team.ex`、`team_event.ex`、
> `league_command.ex`、`league_event.ex`、`Kantele.League`、`pkd_command.ex`、`pkd.ex`、
> `fight_command.ex`。
>
> 铁律：零信息丢失，ex ≥ lpc，不简化，发现缺口即建计划。

## 一、缺口清单（EX vs LPC）

### A. team_command.ex / team.ex / team_event.ex（对应 team.c + team/*.c）

| # | 子命令 | LPC 完整行为 | EX 现状 | 缺口 |
|---|--------|--------------|---------|------|
| A1 | with | 目标须同房间 present()；须 living/is_character；不可邀请自己；只有队伍领袖可邀请；队伍上限 12 人；双向 `pending/team` 确认（对方需 `team with` 回应）；房间 `message_vision` + `tell_object` 私信 | 仅发 `team/invite` event；无同房间/12 人上限/不可邀请自己/领袖限制/双向确认 | 补齐全部守卫与双向确认 |
| A2 | talk | 无 arg 默认 `"..."`；`message("team", …)` 广播全队 | 要求非空 arg | 补缺省 `"..."` |
| A3 | dismiss | 领袖解散 vs 成员脱离文案不同；`dismiss_team()` 一次性清所有人；`message("team", t, me)` 包含发言者 | 文案有区分，但其他成员清理靠 event 逐个 | 对齐文案与清理语义 |
| A4 | kill | 同房间检查；`no_fight` 检查；`accept_kill` 门控；`want_kill_flag`/`kill_flag` 主动/被动 PK 判定；全队成员跟随领袖 `kill_ob`/`fight_ob`；`message_vision` 喊杀（随机 3 种）；「没人能听你号令」/「你想攻击队伍中的人」文案 | 仅发 `team/attack` event，无上述全部逻辑 | 补齐团队攻击 + PK 标记协同（重大） |
| A5 | form | 检查领袖；`query_skill(arg,1)`；调用 `SKILL_D(arg)->form_array(me)` 真阵法 | 检查领袖 + `Stats.skill` 非零 + 设 formation + 广播；真实阵法走 `perform fanliangyi-dao/makearray`（已移植） | **审计结论（2026-12-16）**：LPC `form_array` 在 `kungfu/skill/fanliangyi-dao.c:68-201` 被 `/* */` 整块注释、`makearray.c:12` 同为 `//` 注释——是死代码，`team form` 在 LPC 运行时调用不存在的方法。EX 的 makearray perform + fanliangyi_event 已完整移植真实组阵，无需移植死代码；`team form` 保留守卫/文案/formation（EX 扩展，ex≥lpc）|
| A6 | swear | 队伍+领袖+arg；≥1 其他成员；`pending/team_doing` 冲突；cancel 分支；防重复倡议；威望分级 <1000/10000/20000/50000 五档文案；名字 4-12 且中文 `is_chinese`；`LEAGUE_D->valid_new_league`；全队同房间/living/playerp/not fighting/无已有联盟；双向确认 `pending/team_swear` + right/refuse + 随机 8 种同意文案；全部同意后再校验；`base = 10000 + 各人威望`；`rumor` 频道江湖传闻（随机 3 种） | 极度简化：仅队伍+威望<20000+名字长度+valid_new_league，直接 create_league；无双向确认/同房间/威望分级/中文检查/rumor 广播 | 补齐完整结义流程（重大） |

### B. pkd_command.ex / pkd.ex（对应 cmds/usr/pkd.c + adm/daemons/pkd.c）

| # | 功能 | LPC 完整行为 | EX 现状 | 缺口 |
|---|------|--------------|---------|------|
| B1 | 状态机 | 心跳 30s，周日定时开赛（18:00/19:00/20:00/21:00 四场，`tlist`）；SLEEPING/GET_READY/STARTING；`ready_time` + `GET_READY_TIME 180` | 阶段 5 已补齐：`:none/:ready/:starting/:pking` + 周日四场定时 + 30s/1s 链式心跳 + 180s GET_READY→STARTING + `last_days` 同日一次 | 已补齐（阶段 5） |
| B2 | 报名进入 | 经验门槛 800000；无异常状态；传送到 PK 房间；`override unconcious/die/quit` | 阶段 5 已补齐：`reject_join/2` 上下限文案、`join_competition/2` 经验/队伍/条件门控、`pk:entry`→`pk:ready`→`pk:turen1..12`、`pkd/*` 事件 + `damage`/`quit` hook | 已补齐（阶段 5） |
| B3 | 比赛奖励 | 胜利奖励经验/潜能；冠军/夫妻双双；`rumor` 广播；`check_out` 淘汰 | 阶段 5 已补齐：淘汰/冠军/夫妻双榜奖励、`CHANNEL_D rumor`→`Communication.announce("rumor", …)`、`check_out`/`check_quit`、`state/pk`/`state/pk_win` 计数 | 已补齐（阶段 5） |
| B4 | reject_join | 经验范围检查（下限/上限），不同文案 | 阶段 5 已补齐 `reject_join/2`，LPC 原文案 | 已补齐（阶段 5） |

### C. fight_command.ex（对应 cmds/std/fight.c）

| # | 功能 | LPC 完整行为 | EX 现状 | 缺口 |
|---|------|--------------|---------|------|
| C1 | fight | `pending/fight` 双向确认；`accept_fight` 门控；`qi<30%` 拒绝；NPC vs 玩家差异；`fight_ob`/`kill_ob` | 阶段 6 已补齐：`room.ex` CombatEvent 全量对齐 LPC fight.c 前置检查（no_fight/目标存在/is_character/已在战斗/living/qi<30%/自攻击），PvP 双向确认 `pending/fight`，NPC accept_fight 走 EngageRule + Attitude，can_speak=true 挑战文案/可说话目标双向确认，can_speak=false 直接 kill 语义 | 已补齐（阶段 6） |

### D. league_command.ex / Kantele.League（对应 league.c + leagued.c）

| # | 功能 | LPC 完整行为 | EX 现状 | 缺口 |
|---|------|--------------|---------|------|
| D1 | league kill | 号召同一房间同盟成员协同攻击（`league.c league_kill`），`grant>=2`，`no_fight`，`accept_kill`，成员 `no_kill` 设置 | 仅发文案，无真正协同攻击 | 补齐同盟协同攻击 |
| D2 | out 退盟 | 二次确认 `pending/out_league`；扣威望；`rumor` 广播「背离」 | 已对齐 | 无 |
| D3 | grant/set/title | 权限 0-4 递增；`set no_kill/weiwang/follow`；`title`（LPC 标「制作中」） | 基本对齐 | 无 |

## 二、实施阶段（按依赖与复杂度排序）

```
阶段 1：team with/talk/dismiss 守卫与文案对齐（命令层，无 combat 依赖）
阶段 2：team kill 团队攻击 + PK 标记（需 combat.enemies/kill_ob/fight_ob 配合）
阶段 3：team swear 双向确认 + 威望分级 + rumor 广播（状态机，pending/team_swear）
阶段 4：team form 阵法技能调用（需 SKILL_D/form_array 等价，可能跨 skill 子系统）
阶段 5：pkd 定时开赛 + 经验门槛 + 传送 + 奖励 + rumor（daemon 状态机）
阶段 6：fight 讨教双向确认 + accept_fight + qi 检查（命令层）
阶段 7：league kill 同盟协同攻击（需 combat 协同）
```

## 三、验收标准（每阶段）

- `mix compile` 清；`mix format --check-formatted` 改动文件清
- 新增/更新测试全部绿（seed 0/1/2），0 新增失败
- 与 LPC 文案/守卫顺序/阈值一一对照，记录有意差异于 IMPLEMENTATION_GAP
- `mix credo` 无新增问题（预存复杂度除外）
- 条目登记 `docs/待全量回归清单.zh-CN.md` + `.workbuddy-ai/memory/YYYY-MM-DD.md`
- 不 commit/push，待用户明确授权

## 四、备注

- `team kill` / `league kill` / `fight` 涉及跨角色 combat 状态变更，需与 `Kantele.Character.Combat` / `Kalevala.Event` 机制配合，属跨进程协同，优先做命令层守卫与文案，combat 状态变更按现有 `Combat` 结构逐步对齐。
- `team form` 的 `SKILL_D->form_array` 在 EX 中无等价 daemon，先保留为「检查技能 + 设 formation」，阵法真实生效登记为后续 skill 子系统专案。
- `pkd` 房间映射已于阶段 5 落地：LPC `/d/pk/entry`→EX `pk:entry`、`/d/pk/ready`→`pk:ready`、`/d/pk/turen1..12`→`pk:turen1..12`；LPC `set_override("unconcious"/"die"/"quit")` 由 `meta.temp["pkd/in_competition"]` + `Feature.Damage` / `QuitCommand` hook 等价实现。

## 五、实施进度

- [x] 阶段 1（team with/talk/dismiss 守卫与文案）：2026-12-16 完成，26 tests。
- [x] 阶段 2（team kill 团队攻击 + PK 标记）：2026-12-16 完成，命令层 + 房间层 `team/attack`。
- [x] 阶段 3（team swear 双向确认 + 威望分级 + rumor）：2026-12-16 完成，65 tests（含阶段 1/2），seed 0/1/2 全绿。
  - 命令层 `TeamCommand.swear/2`：LPC main/2 守卫全链（队伍/队长/arg/威望四档/名字 strlen 字节口径/全中文/valid_new_league/cancel/重复倡议/team_doing 冲突），门槛由旧版 20000 纠正为 LPC 50000。
  - 房间层 `TeamSwearEvent`（`team_swear/start|answer|finalize|cancel`）：全队校验（同房间/living/playerp/not fighting/无 league）、message_vision 提议喊话、right 同意 8 种/rule refuse 文案、accept 累积存队长 temp、全员同意后二次校验 + base=10000+Σweiwang + create_league + rumor 3 种。
  - 角色事件层 `TeamEvent`：swear_pending/request/right_pending/refuse_pending/joined/declined/cancelled 七个 handler；`RightCommand`/`RefuseCommand` 识别 `pending/team_swear_from` 走 team_swear/answer（优先于个人结拜）。
- [x] 阶段 4（team form 阵法技能调用）：2026-12-16 完成审计 + 测试覆盖。LPC form_array 为死代码（fanliangyi-dao.c:68-201 /* */ 整块注释、makearray.c:12 // 注释），真实组阵走 `perform fanliangyi-dao/makearray`（EX 已完整移植）；EX form 守卫逐条对齐 LPC（队伍→队长→query_skill 非零），成功分支设 formation + 广播为 EX 扩展（ex≥lpc）。补 form 命令层 5 例 + formation 事件层 1 例，71 tests 三 seed 全绿。
- [x] 阶段 5（pkd 定时开赛 + 门槛 + 传送 + 奖励 + rumor）：2026-12-16 完成实现 + 定向验证。46 tests 三 seed 全绿，相邻 84 tests 全绿；`mix compile` / `mix format --check-formatted` 清。
  - `lib/kantele/character/pkd.ex`：周日 18/19/20/21 点四场定时（`屠人热身赛/准备赛/选拔赛/大赛`）、30s/1s 链式心跳、`ready_time + 180` 进入 `STARTING`、`last_days` 防同日重复；`join_competition/2` 经验门槛 800000 + 队伍/异常状态门控、`reject_join/2` LPC 上下限文案、`check_out/3`/`check_quit/2`、`auto_check/4` 淘汰、`resolve_finish/3` 冠军与夫妻奖励、`rumor` 广播、`state/pk`/`state/pk_win` 计数。
  - 纯函数状态机 + effects：心跳/换状态/结算返回 `{state, effects}`，effect 为 `{:announce, text}` / `{:send, pid, topic, data}` / `{:tell_room, room_id, text}`；时间、角色查找、announce、房间广播、事件发送、房间名、随机 PK 房均可注入，测试确定性。
  - `lib/kantele/character/events/pkd_event.ex`：角色进程侧 8 topic（`pkd/enter|teleport|notice|kickout|restore|check_out|check_quit|reward`），备份/恢复 killer、want_kills、conditions、applyer，清临时键，`pkd/restore` 只复原状态不传送，`kickout` 先设赛后 vitals 再复原再传送。
  - `lib/kantele/character/condition_event.ex`：新增 `restore_all/3`，从 `conn.session` 恢复完整 conditions + cond_applyer（LPC PK_D 直接改玩家对象，EX 改走角色事件 + session）。
  - `cmds/usr/pkd.c` 对齐：`pkd_command.ex` 报名期拒绝查询、空列表 `is_pking` 与否两档文案、移除自己、中文数字人数、每行 4 人 + `≡---≡` 分隔。
  - `d/pk/npc/wu.c` 对齐：`NpcActions.Sign` 全链（问候、<10000 经验拒绝、`Pkd.reject_join/2`、骑乘/携带拒绝、扣 50 qi、进 `pk:ready`、房间广播），新增 `NpcActions.Join`（`is_pking`/`is_ready` 拒绝、经验门、免费入场 + `pkd/enter`）。
  - LPC override 等价：`Feature.Damage.unconcious/1`、`die/2` 在 `pkd/in_competition` 时改走 `Pkd.check_out/3`；`QuitCommand.run/2` 先 `Pkd.check_quit/2`；`PlayerMeta` struct 判定避免 `NonPlayerMeta` 误入。
  - 测试：新建 `pkd_test.exs`（14）、`pkd_event_test.exs`（4+路由）、`npc_actions_join_test.exs`（4），更新 `pkd_command_test.exs`、`npc_actions_sign_test.exs`；Phase 5 定向合计 46 tests / 0 failures（seed 0/1/2），相邻 hooks/team 84 tests / 0 failures。
- [x] 阶段 6（fight 讨教双向确认 + accept_fight + qi 检查）：2026-12-16 完成。`room.ex` CombatEvent 全量对齐 LPC `cmds/std/fight.c`：
  - 前置检查：no_fight 房间、目标存在、is_character、已在战斗（"加油！加油！加油！"）、living、qi<30% max_qi（"你现在没有力气战斗了。"）、自攻击（"你不能攻击自己。"）
  - PvP 双向确认：`pending/fight` 会话态，第一次 fight 拒绝并提示对方同意，第二次双向确认通过后发 combat/start，旧 pending 取消通知
  - NPC accept_fight：EngageRule（UCL engage.fight.accept）+ Attitude.decide_fight（态度+气血百分比+已在战斗/heroism）
  - can_speak=true：message_vision 挑战广播（"$N对著$n" 替换），pending/fight 记录，fight_ob/fight_ob
  - can_speak=false：直接 kill 语义开战
  - 测试：`fight_command_test.exs`（5）、`fight_challenge_test.exs`（10，含新增自攻击检查）、`fight_player_confirm_test.exs`（6）、`accept_fight_dynamic_test.exs`（9），合计 30 tests / 0 failures
- [x] 阶段 7（league kill 同盟协同攻击）：2026-12-16 完成，命令层 `Kantele.Character.LeagueCommand.do_kill/3` 完整门控与协同开战，11 tests，seed 0/1/2 全绿。
  - `lib/kantele/character/commands/league_command.ex`：`kill/2` 门控（`grant>=2`、`no_fight` 房间、活目标、领袖未发话、成员过滤 `no_kill`/忙碌/非同盟/非目标、人数>1、非自杀、非同盟目标、`EngageRule.decide` accept_kill 等价）+ `do_kill_engage/5` 广播 `message_vision` 文案 + `NpcAttack.kill_ob/2` 逐位参与者协同开战（`combat/start` type `"kill"` 登记 `killer`/`want_kills`）。
  - 新建 `test/kantele/character/commands/league_command_test.exs` 11 tests（无同盟/授权不足/no_fight/目标不在/尸体/领袖在场/人数不足/自杀/同盟目标/成功广播/跨房间目标不可见）。

### 阶段 3 有意差异（记录于本计划，不再视为缺口）
- LPC 用 `pending/answer/<id>/right|refuse` 绑定回调；EX 无 per-target 回调表，改用角色 temp `pending/team_swear_from` + `right/refuse` 命令 + 房间 `team_swear/answer` 事件转发，语义等价（right/refuse 名对齐 LPC）。
- 名字 strlen：LPC GBK 每汉字 2 字节；EX 用 UTF-8 grapheme 数 ×2 对齐字节口径（4-12 字节 = 2-6 汉字）。
- rumor 文案 LPC 带 HIG/HIM 色码与 `sort_string(msg,64,...)` 截断；EX 用纯文本 + UTF-8 安全按 62 字节截断（频道渲染层着色差异）。
- `create_league(name, base, t)` LPC 一次传全队；EX 显式 `create_league` + 逐人 `add_member_into_league` + 各角色 joined 写 `meta.league`。

### 阶段 5 有意差异（记录于本计划，不再视为缺口）
- LPC daemon 直接改玩家对象并 `set_override`；EX daemon 在独立进程持有 ETS 状态，通过 `pkd/*` 事件让角色进程改状态，`Feature.Damage` / `QuitCommand` 提供等价 hook。效果与文案对齐，跨进程模型不同。
- LPC `CHANNEL_D->do_channel(..., "rumor", msg)` → EX `Kantele.Communication.announce("rumor", text)`；HIG/HIM 色码由频道渲染层负责，daemon 只发纯文本。
- LPC `couple/id` 为单向检查（`total[0]->query("couple/id") == total[1]->query("id")`）；EX 用 `SpouseSadness.couple_id/1` 实现同一单向判定，未改成双向等价。
- LPC `SLEEPING/GET_READY/STARTING` → EX `:none/:ready/:starting`，保留历史别名 `:pking`；`GET_READY_TIME 180` 与四场周日时刻、30s/1s 心跳节奏不变。
- LPC `/d/pk/*` 房间 → EX `pk:entry`/`pk:ready`/`pk:turen1..12`；房间名与随机房映射走依赖注入。
- `Pkd.is_ready/0`、`Pkd.is_pking/0` 以 `is_` 前缀命名（Credo predicate-name 警告）是为保持 LPC API 可对照，属有意保留。
- EX 扩展（ex≥lpc）：状态机/effects 全部可注入、`check_out/3` 的 `emit_event?` 选项、`phase` 化的事件负载；LPC 无对应可注入测试面，不改变外部行为。
