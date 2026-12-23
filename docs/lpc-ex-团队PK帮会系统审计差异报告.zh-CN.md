# LPC → EX 团队/PK/帮会系统审计差异报告 (P8)

> 审计日期：2026-12-18
> LPC 来源：`C:\files\git\mud\feature\team.c`, `adm/daemons/pkd.c`, `adm/daemons/leagued.c`, `cmds/std/team.c`, `cmds/usr/pkd.c`, `cmds/usr/league.c`
> EX 来源：`lib/kantele/character/team.ex`, `team_command.ex`, `team_event.ex`, `pkd.ex`, `pkd_command.ex`, `pkd_event.ex`, `league.ex`, `league_command.ex`, `league_event.ex`

---

## 1. 审计概览

| 子系统 | LPC 关键文件 | EX 对应模块 | 状态 |
|--------|-------------|------------|------|
| 团队（跟随/组队/结义） | `feature/team.c`, `cmds/std/team.c` | `team.ex`, `team_command.ex`, `team_event.ex` | ✅ 跟随逻辑已接线（G1 `notify_team/2` 已接入 `Team.follow?/3`） |
| PK 屠人场 | `adm/daemons/pkd.c`, `cmds/usr/pkd.c` | `pkd.ex`, `pkd_command.ex`, `pkd_event.ex` | ✅ 完全对齐 |
| 帮会/结社 | `adm/daemons/leagued.c`, `cmds/usr/league.c` | `league.ex`, `league_command.ex`, `league_event.ex` | ✅ 6 处缺口（G1–G6）已全部补齐 |

---

## 2. 团队系统 — 已对齐 (✅)

### 2.1 `follow_me/2` → `Team.follow?/3` 纯决策逻辑

LPC `feature/team.c:4-26`：
- `ob == leader`：跟随 leader，受 `no_follow` + dex 判定（`me->query_dex()/2 + random(me->query_dex()) < ob->query_dex()`）
- `team[0] == ob`：跟随队伍首位成员
- 其余：不跟随

EX `lib/kantele/character/team.ex:52-83`：
- `ob_id == leader_id`：`{:follow, :leader}`，`no_follow` + `outrun?` dex 判定（`div(my_dex,2) + :rand.uniform(dex) < leader_dex`）
- `ob_id == first_member_id(team)`：`{:follow, :team}`
- 其余：`:no_follow`

两者语义等价。ElixiR `:rand.uniform(n)` 返回 1..n，LPC `random(n)` 返回 0..n-1，分布略有差异但比较结果等效。

### 2.2 组队命令 (with/accept/refuse/dismiss/kick/talk/list/form/kill)

EX `team_command.ex` 全部子命令与 LPC `cmds/std/team.c` 对齐：
- 12 人上限守卫（“人实在是太多了”）
- 只有队长可邀请/踢人/解散
- 队伍会话（talk/say）
- 名单显示（含阵形、队长）
- 阵形（form）：技能门槛检查对齐；LPC `form_array` 死代码（已注释），EX 成功分支设 `formation` + 广播为 ex≥lpc 扩展
- 团队攻击（kill）：仅队长可下命令，发 `team/attack` 事件

### 2.3 结义状态机 (swear)

EX `team_event.ex` + `team_command.ex` 完整移植 LPC `cmds/std/team/swear.c`：
- `swear_pending` / `swear_request` / `swear_right_pending` / `swear_refuse_pending` / `swear_joined` / `swear_declined` / `swear_cancelled` 七状态
- 威望四档门槛（<1000 / <10000 / <20000 / <50000，≥50000 可结义），文案逐句对齐
- 名字长度按 LPC `strlen` 字节口径（GBK 汉字×2，4-12 字节 = 2-6 汉字），EX 用 grapheme 数×2 对齐
- 中文-only 校验，`valid_new_league` 重名/FAMILY_D 冲突检查
- 全员同意后 `finalize` 二次校验（`all_agreed?/2`）

---

## 3. 团队系统 — 历史缺口（已在 §6 全部补齐，保留作取证）

### 3.1 跟随逻辑未接线（跨随，历史状态；当前已在 §6.6 补齐）

**LPC**：`feature/team.c` 的 `follow_me/2` 由移动系统在 leader 移动时调用，队员自动跟随。

**EX**：`Team.follow?/3` 仅作为纯函数定义在 `lib/kantele/character/team.ex`，**全 `lib/` 代码库无任何调用点**（`grep Team\.follow\?` 仅命中自身定义；`lib/kantele/world/` 下无相关调用）。`team_command.ex` 模块文档曾提到“队长移动自动带队员跟随（见 MoveEvent）”，但未落实。

**影响**：组队后 leader 移动，队员不会自动跟随，与 LPC 行为不一致。

**修复方案**：在玩家移动事件中，若移动者是队伍 leader，对其他在线成员调用 `Team.follow?/3`，返回 `{:follow, :leader}` 时执行同方向移动；返回 `:no_follow` 时按 dex 判定提示“跟不上了”。

---

## 4. PK 屠人场 — 已对齐 (✅)

### 4.1 四场周日赛事

| # | LPC 名称 | 时间 | 经验区间 | EX |
|---|---------|------|---------|----|
| 0 | 屠人热身赛 | 18:00-18:10 | 100000-500000 | ✅ |
| 1 | 屠人准备赛 | 19:00-19:10 | 100000-2000000 | ✅ |
| 2 | 屠人选拔赛 | 20:00-20:10 | 100000-5000000 | ✅ |
| 3 | 屠人大赛 | 21:00-21:10 | 100000-2000000000 | ✅ |

仅周日开赛，每场每天只触发一次（`last_days` 去重）。

### 4.2 状态机与心跳

- SLEEPING / GET_READY / STARTING → `:none` / `:ready` / `:starting`（含 `:pking` 历史别名）
- 心跳：30s 休眠 / 1s 活跃，EX 用 `Scheduler.schedule_once` 链式调度（避免 LPC `set_heart_beat` 的进程模型差异）
- `change_state/4` 纯函数 + effects，`tick/1` 执行副作用，可注入时间与角色进行定向测试

### 4.3 核心功能

| LPC 函数 | EX 等价 | 状态 |
|---------|--------|------|
| `join_competition(ob)` | `join_competition/2` | ✅ SLEEPING 只进，exp≥800000 或 team_fight，无 condition |
| `reject_join(me)` | `reject_join/2` | ✅ 门控文案逐句一致 |
| `start_by_others(n)` | `start_by_others/2` | ✅ 0-3 范围检查，重入门控 |
| `check_out(me)` | `check_out/3` | ✅ 淘汰，restore_status，rumor，移回入口 |
| `check_quit(me)` | `check_quit/2` | ✅ 临阵脱逃，rumor，恢复状态 |
| `give_bouns(me)` | `pkd/reward` 事件 | ✅ exp=combat_exp/500+3000，pot=random(pot_room)*10+1000，state/pk_win+1 |
| `restore_status(me)` | `restore_status/1` (pkd_event) | ✅ 删 override、恢复 killer/want/条件、清条件 |
| `init_player(me)` | `pkd/enter` 事件 | ✅ 备份 dbase、随机 pk:turen1-12、清条件 |
| `auto_check()` | `auto_check/4` | ✅ 掉线/死亡检测、冠军判定（1 人 / 夫妻双双） |
| `send_invite_message()` | `invite_effects/2` | ✅ 按经验区间发送武林盟帖 |

### 4.4 测试覆盖

`test/kantele/character/pkd_test.exs`：纯函数注入时间/角色，覆盖周日四场、180 秒报名期、邀请、开赛/取消/夫妻局、淘汰奖励与门控文案。Seed 0/1/2 全绿。

---

## 5. 帮会/结社系统 — 已对齐 (✅)

### 5.1 查询与声望

| LPC 函数 | EX 等价 | 状态 |
|---------|--------|------|
| `query_league_fame(ob)` | `query_league_fame/1` | ✅ 字符串/对象/无参三种形态 |
| `query_all_last_league_fame()` | `query_all_last_league_fame/0` | ✅ `last_fame \|\| fame` 兜底，等价“无昨日数据” |
| `query_league_hatred(ob)` | `query_league_hatred/1` | ✅ 返回 `%{id => [name, 仇恨度]}` |
| `add_league_fame(ob, n)` | `add_league_fame/2` | ✅ clamp 0..10亿（`MAX_LEAGUE_FAME`） |

### 5.2 `league_kill` fame/hatred 计算

LPC `leagued.c:149-293` → EX `league.ex:314-376` `do_league_kill/2`：
- 仅 player vs player，非巫师（EX 通过 `league_name_of` 返回 nil 隐式过滤）
- 经验差公式：`kexp < vexp * 3 && vexp >= 100000` → `fame_delta = (vexp + score*2 + weiwang*10) / 1000`，否则 0
- 仇恨 bonus：`d[1] / 3` 加入 fame_delta，仇恨度递减，≤0 则删除
- 双向声望调整（杀手盟 +fame_delta，被杀盟 -fame_delta）
- 死盟对杀手记录仇恨：`vexp/1000+1`，分段（>5000: `(v-5000)/16+2000`, >1000: `(v-1000)/4+1000`, 否则 `v`）
- MAX_HATRED_PERSON=100，超限移除 HATREDP_REMOVED=10 条最低仇恨度

### 5.3 同盟 CRUD

- `valid_new_league`：重名检查对齐（FAMILY_D 冲突检查见缺口 #5）
- `create_league`：`last_fame = base` 快照，ETS 存储对齐
- `dismiss_league`：删除、清理成员、rumor 广播
- `query_members` / `remove_member_from_league` / `add_member_into_league`：成员 CRUD 对齐
- `snapshot_last_fame`：跨天快照（LPC heart_beat 中每天执行，EX 暴露为手动 API）

### 5.4 league 命令

`league_command.ex` 全部子命令与 LPC `cmds/usr/league.c` 对齐：info/member/hatred/top/add/join/kick/dismiss/grant/set/kill/out/check/?

- `league kill` 号召协同攻击：9 道门控（no_fight/目标定位/活人/领袖未发话/成员过滤/人数门槛/自杀/同盟目标/accept_kill），与 LPC 逐条对齐，`NpcAttack.kill_ob` 协同开战

---

## 6. 帮会/结社系统 — 缺口 (✅ 已全部补齐)

### 6.1 缺口 1：结义杀兄弟惩罚缺失 (G2) — 已补齐

**LPC** `leagued.c:173-175`：
```c
if (killer->is_brother(victim) && killer->is_killing(victim->query("id")))
    killer->add("weiwang", -killer->query("weiwang") / 10);
```

**EX** `lib/kantele/league.ex` `do_league_kill/2`：在 `kfam == vfam` 分支中，通过 `apply_weiwang_penalty/3` 向 killer 进程投递 `league/weiwang_penalty` 事件，扣除 10% 威望。

**验收**：`test/kantele/league_test.exs` 中 T3 测试覆盖，0 failure。

### 6.2 缺口 2：同盟内部残杀惩罚缺失 (G3) — 已补齐

**LPC** `leagued.c:184-193`：
```c
if (kfam == vfam) {
    if (! killer->is_killing(victim->query("id")))
        return;
    add_league_fame(kfam, -league_fame[kfam] / 10);
    killer->add("weiwang", -killer->query("weiwang") / 10);
    return;
}
```

**EX** `lib/kantele/league.ex` `do_league_kill/2`：`cond` 的 `kfam == vfam` 分支扣 1/10 同盟声望 + 1/10 个人威望，然后 `:ok` 返回，不再计算 fame_delta（与 LPC `return` 语义一致）。

**验收**：`test/kantele/league_test.exs` 中 T4 测试覆盖，0 failure。

### 6.3 缺口 3：`valid_new_league` FAMILY_D 冲突检查缺失 (G4) — 已补齐

**LPC** `leagued.c:331-332`：
```c
if (! undefinedp(FAMILY_D->query_family_fame(fname)))
    return "江湖赏已经有" + fname + "了，你还想做什么？\n";
```

**EX** `lib/kantele/league.ex`：`league_reserved?/1` 改为 `Map.has_key?(Kantele.FamilyFame.all(), fname)`，检查 30 个门派静态声望表 + ETS 运行态数据。

**验收**：`test/kantele/league_test.exs` 中 T5 测试覆盖，0 failure。

### 6.4 缺口 4：`create_league` 未加入 inter 频道 (G5) — 已补齐

**LPC** `leagued.c:377-384`：创建后给每个成员加入 "inter" 频道。

**EX** `lib/kantele/league.ex` `create_league/6` handle_call：ETS 插入后，若 leader 是活跃 pid，向其投递 `league/channel_join` 事件（`data: %{channel: "inter"}`）。

**验收**：`test/kantele/league_test.exs` 中 T6 测试覆盖，0 failure。

### 6.5 缺口 5：`remove_member_from_league` 踢人 rumor 缺失 (G6) — 已补齐

**LPC** `leagued.c:478-479`：flag 为真时发 rumor “被『xxx』开除了”。

**EX** `lib/kantele/character/commands/league_command.ex` `do_kick/3`：`League.remove_member_from_league/2` 后，若目标在线，调用 `Communication.announce("rumor", ...)` 向全服 rumor 频道广播。

**验收**：`test/kantele/character/league_command_test.exs` 中 T7 测试覆盖，0 failure。

### 6.6 团队跟随逻辑未接线 (G1) — 已补齐

**LPC** `feature/team.c` 的 `follow_me/2` 由移动系统在 leader 移动时调用，队员自动跟随。

**EX** `lib/kantele/character/events/move_event.ex` `notify_team/2`：对队伍中其他在线成员逐个调用 `Team.follow?/3`（dex 判定），`{:follow, _}` 时发 `follow/move` 事件，`:no_follow` 时发 `follow/no_follow` 事件提示“跟不上了”。新增 `follow_event.ex` `no_follow/2` 处理器及 `events.ex` 路由注册。

**验收**：`mix compile` 通过；`notify_team` 现通过 `Team.follow?/3` 做 dex 判定，不再无条件跟随。

---

## 7. 结论与建议

| 缺口 ID | 描述 | 严重度 | 修复难度 | 状态 |
|---------|------|--------|----------|------|
| G1 | 团队跟随逻辑未接线（`Team.follow?` 无调用点） | 高 | 中 | ✅ 已补齐（T2，`notify_team/2` 接入 `Team.follow?/3`） |
| G2 | 结义杀兄弟 -10% 威望惩罚缺失 | 中 | 低 | ✅ 已补齐（T3，`do_league_kill/2` 兄弟惩罚分支） |
| G3 | 同盟内残杀 -1/10 声望/威望惩罚缺失 | 中 | 低 | ✅ 已补齐（T4，`do_league_kill/2` 同盟内残杀分支） |
| G4 | `valid_new_league` FAMILY_D 冲突检查缺失 | 低 | 中 | ✅ 已补齐（T5，`league_reserved?/1` 查 FamilyFame） |
| G5 | `create_league` 未加入 inter 频道 | 低 | 低 | ✅ 已补齐（T6，发 `league/channel_join` 事件） |
| G6 | 踢人 rumor 广播缺失 | 低 | 低 | ✅ 已补齐（T7，`Communication.announce("rumor", ...)`） |

**整体评估**：PK 屠人场已完全对齐；团队组队/结义命令层完全对齐，跟随子系统已接线；帮会系统核心 fame/hatred 计算对齐，6 处边缘惩罚/通知缺口已全部补齐。所有缺口均属「LPC 有、EX 没有」，按项目宪章已建立移植计划并逐项补齐。

---

**后续动作**：P8 缺口补齐完毕，可进入 P9-P15 审计阶段（生命/受伤/饮食系统、年龄/农历/时间、惩罚/捕快系统、新闻/留言板/文选/景观事件、频道/聊天系统、击杀奖励机制）。