# fight 挑战较量机制 LPC → EX 移植计划

> 状态：**已落地**。按项目铁律「LPC 有而 ex 没有 ⇒ 报告 + Task + 计划」登记并完成。
> LPC `cmds/std/fight.c` 是「较量/切磋」命令，与 `kill.c`（致命一搏）不同：
> fight 需要对方 `accept_fight` 同意，对方可拒绝；战斗非致命，点到为止，只耗体力不真伤。
> EX 端已在 `room.ex` `combat/attack` dispatch 中落地完整的挑战→接受两阶段机制。

**项目**：wuxia_mud_ex（LPC → Kantele/Elixir）  
**分支**：`origin/kalevala`  
**LPC 源**：`/c/files/git/mud/cmds/std/fight.c`（76 行）  
**EX 相关文件**：
- `lib/kantele/character/commands/fight_command.ex`（命令入口，发送 `combat/attack` 事件）
- `lib/kantele/world/room.ex`（`combat/attack` 事件分发，已插入挑战阶段）
- `lib/kantele/npc/engage_rule.ex`（NPC accept_* 规则，已有，作为 accept_fight 等价）
- `lib/kantele/npc/attitude.ex`（NPC 态度判定，已有，作为 accept_fight 等价）
- `lib/kantele/character/combat.ex`（`kill_ob`/`add_enemy`/`want_kill`/`enemy?`，已有）
- `test/kantele/world/fight_challenge_test.exs`（新增，8 测试全绿）
- `test/kantele/character/fight_command_test.exs`（现有，5 测试全绿，无回归）

**原则**：LPC `fight.c` 完整建模，零信息丢失；`mix compile` 必过；定向测试必跑；commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。

---

## 1. 背景与对照

LPC `fight.c` 主流程（`main/2`）：

| 步骤 | LPC 代码 | 含义 | EX 现状 |
|------|---------|------|---------|
| 1 | `is_chatter()` 过滤 | 闲聊对象不可 fight | ❌ 缺失（EX chatter 机制不同，需单独评估，不属于 fight.c 核心流程） |
| 2 | `environment(me)->query("no_fight")` | 禁止战斗房间 | ✅ `room.ex` `no_fight?` 已有 |
| 3 | `present(arg, environment(me))` | 目标存在 | ✅ `room.ex` `safe_matches?` 已有 |
| 4 | `obj->is_character()` | 必须是生物 | ✅ EX 角色均为 character |
| 5 | `obj->is_fighting(me)` | 已在打则提示「加油」 | ✅ `room.ex` `fight_already_fighting?/2` + `fight_pre_check/4` |
| 6 | `living(obj)` | 目标必须活着 | ✅ `room.ex` `dead?` 已有 |
| 7 | `me->query("qi") < max_qi * 3/10` | 体力不足拒绝 | ✅ `room.ex` `fight_qi_insufficient?/1` + `fight_pre_check/4` |
| 8 | `obj == me` | 不能攻击自己 | ✅ `room.ex` 已有（`character.pid != attacker.pid`） |
| 9 | `obj->query("can_speak")` 分支 | 会说话 vs 不会说话 | ✅ `room.ex` `fight_can_speak?/1` + can_speak=false kill 分支 |
| 10 | 挑战文案广播 | `$N对著$n说道：...领教…的高招！` | ✅ `room.ex` `fight_challenge_broadcast/3` |
| 11 | `set_temp("pending/fight", obj)` | 记录待接受挑战 | ⚠️ 不需要（挑战与接受在同一次 `dispatch/3` 中原子完成，无需持久 pending 状态） |
| 12 | 旧 pending 取消通知 | `tell_object(old_target, "...取消了和你比试的念头。")` | ⚠️ 不需要（同上，无 pending 状态即无旧 pending 待取消） |
| 13 | `obj->accept_fight(me)` | 对方可拒绝（返回 0/-1） | ✅ EX `EngageRule` + `Attitude` 决策链作为 accept_fight 等价，type="fight" 时走 guarder→engage_rule→attitude 分支，`{:refuse}` 则不开战 |
| 14 | `me->fight_ob(obj)` + `obj->fight_ob(me)` | 双方入战，非致命 | ✅ `room.ex` `engage/4` → `start_combat` 已有 |

与 `kill.c` 的关键区别（LPC `cmds/std/kill.c`）：
- kill：单方发起，`accept_kill` 拒绝只是提示，`kill_ob` 仍强制进入杀意；双方用 `kill_ob`（致命）
- fight：需要对方 `accept_fight` 同意，拒绝则战斗不发生；双方用 `fight_ob`（非致命）

---

## 2. 待迁移项清单（全部落地）

| # | 缺口 | LPC 源位置 | EX 实现 | 状态 |
|---|------|-----------|---------|------|
| 1 | **qi 体力门槛检查**（attacker qi < 30% max_qi） | fight.c L29-30 | `room.ex` `fight_qi_insufficient?/1` + `fight_pre_check/4` | ✅ 已落地 |
| 2 | **is_fighting 重复检查**（目标已在和 attacker 打） | fight.c L23-24 | `room.ex` `fight_already_fighting?/2` + `fight_pre_check/4` | ✅ 已落地 |
| 3 | **挑战文案广播**（`$N对著$n说道：...领教…的高招！`） | fight.c L37 | `room.ex` `fight_challenge_broadcast/3`，$N→"你"（攻击者视角）/ 名字（旁观者），$n→"你"（目标视角）/ 名字 | ✅ 已落地 |
| 4 | **pending/fight 状态设置与清理** | fight.c L41, L39-40 | 不需要（挑战与接受在同一次 `dispatch/3` 中原子完成，无持久 pending 状态） | ✅ 已决议不做 |
| 5 | **旧 pending 取消通知** | fight.c L39-40 | 不需要（同上，无 pending 状态即无旧 pending 待取消） | ✅ 已决议不做 |
| 6 | **挑战-接受两阶段机制**（accept_fight 返回 0/-1 → 拒绝，不开战） | fight.c L35-51 | `room.ex` dispatch：挑战广播 → EngageRule/Attitude 决策 → `{:refuse}` 不开战 / `{:engage}`/`{:kill}` 开战 | ✅ 已落地 |
| 7 | **can_speak 分支**（会说话 vs 不会说话的目标处理差异） | fight.c L35-61 | `room.ex` `fight_can_speak?/1`，can_speak=false 时跳过挑战，直接 kill 语义开战 | ✅ 已落地 |

---

## 3. Elixir 建模模式（已实现）

### 3.1 挑战-接受两阶段（fight 专属，原子化）

在 `room.ex` `dispatch/3` 的 `combat/attack` 分支中，当 `type == "fight"` 时：

1. **前置守卫**（`fight_pre_check/4`）：qi < 30% → "你现在没有力气战斗了。"；已在打 → "加油！加油！加油！"
2. **can_speak 分支**：`can_speak == false` → 直接 kill 语义开战（`trigger_guarded_allies` + `engage`）
3. **挑战广播**（`fight_challenge_broadcast/3`）：`$N对著$n说道：{self_title}{attacker_name}，领教{respect_title}的高招！`，按角色视角替换 $N/$n
4. **接受决策**：EngageRule（guarder/自写 accept）→ Attitude（qi/jing 阈值 + attitude 类型）→ `{:refuse}`（不开战）/ `{:engage}`（开战）/ `{:kill}`（翻脸反杀）
5. **正式开战**：`trigger_guarded_allies` + `engage(context, attacker, target, "fight")`

### 3.2 pending/fight 状态（已决议不做）

LPC 的 `set_temp("pending/fight")` 用于跨命令周期记录待接受挑战。EX 中挑战与接受在同一次 `dispatch/3` 调用中原子完成，由 `EngageRule` + `Attitude` 同步做出 accept/refuse 决策，无需持久 pending 状态。若未来需要异步接受（如玩家手动输入 accept 指令响应挑战），可再按此计划补设 `character.meta.pending_fight`。

### 3.3 can_speak 分支

- `can_speak == true`（会说话的 NPC/玩家）：走上述 3.1 两阶段挑战流程
- `can_speak == false`（不会说话的物体/NPC）：直接 `me->fight_ob(obj)` + `obj->kill_ob(me)`，即 EX 中直接 `engage`，目标对 attacker 走 kill 语义

### 3.4 qi 体力门槛

攻击方 `qi < max_qi * 3 / 10` 时返回 "你现在没有力气战斗了。"，不进入挑战阶段。

### 3.5 is_fighting 重复检查

若 `target` 已在 `attacker` 的 `combat.enemies` 中，返回 "加油！加油！加油！"，不进入挑战阶段。

---

## 4. 验收标准（全部达标）

- [x] `mix compile` 零错误
- [x] `mix format --check-formatted` 通过修改文件
- [x] 新增 `test/kantele/world/fight_challenge_test.exs` 覆盖：
  - [x] qi 不足 → 拒绝
  - [x] 已在战斗中 → "加油！加油！加油！"
  - [x] 挑战文案广播（fight 类型，$N/$n 视角替换）
  - [x] accept_fight 拒绝 → 不开战（guarder 外门派拒绝）
  - [x] accept_fight 接受 → 双方入战（combat/start ×2）
  - [x] can_speak=false 目标 → 直接开战（kill 语义，combat/start）
- [x] 定向测试全部绿，0 新增失败（13 测试，0 失败）
- [ ] `character_metadata_backup.sql` 随提交一并提供（由用户确认后 commit/push）

---

## 5. 关键代码位置

- `lib/kantele/world/room.ex` L3934-4063：`CombatEvent.dispatch/3`，插入 `fight_pre_check`、`fight_can_speak?` 分支、`fight_challenge_broadcast`
- `lib/kantele/world/room.ex` L4066-4110：`fight_qi_insufficient?/1`、`fight_already_fighting?/2`、`fight_can_speak?/1`、`fight_challenge_broadcast/3`、`fight_pre_check/4`
- `test/kantele/world/fight_challenge_test.exs`：8 个测试，覆盖所有验收标准项