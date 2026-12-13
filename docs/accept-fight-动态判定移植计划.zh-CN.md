# accept_fight 动态判定移植计划

## 立项背景

LPC 基类 `inherit/char/npc.c` 定义了默认 `accept_fight`，基于 `attitude`（态度）+ `qi/jing` 百分比做动态判定；未显式覆盖 `accept_fight` 的 NPC 会继承此默认行为。

EX 端当前使用 UCL `engage.fight.accept` 布尔值作为静态开关：
- `accept: true` → 直接开战（若配了 msg 则渲染 msg，跳过态度判定）
- `accept: false` → 直接拒绝
- 未配置 → 走 `Attitude.decide_fight/4` 动态判定

这与 LPC 不一致：EX 端 93 个 `accept: true` 的 NPC 不受态度/气血影响，总是接受挑战；而 LPC 端即使 NPC 看起来友好，也可能因为气血不足或态度友善而拒战。

## 目标

把 EX 的 `accept_fight` 决策改为 LPC 风格的动态判定：
- `Attitude.decide_fight/4` 成为主要决策路径（基于 `attitude` + `qi`/`jing` 百分比 + 是否已在战斗中）
- UCL `engage.fight.accept: false` 保留为「绝对拒绝」的覆盖（对应 LPC NPC 自写 `accept_fight` 返回 0）
- UCL `engage.fight.accept: true` 不再自动开战，而是进入态度动态判定；若 UCL 带有自定义 `msg`，在态度判定为 `{:engage}` 时用 UCL 的 msg 覆盖态度 msg（对应 LPC NPC 自写 `accept_fight` 返回 1 + say msg）
- 未配置 `engage.fight` 的 NPC 走 `Attitude.decide_fight/4`（对应 LPC 未自写，走基类默认行为）

## 影响范围

- `lib/kantele/world/room.ex`：`dispatch/3` 处理 `combat/attack` 的分支顺序调整
- `lib/kantele/npc/engage_rule.ex`：无需改动（`decide/5` 仍用于 `accept: false` 的绝对拒绝判定）
- `lib/kantele/npc/attitude.ex`：无需改动（`decide_fight/4` 已完整实现 LPC 基类逻辑）
- `data/world/*.ucl`：250 个 engage 块无需改动（93 accept:true / 105 accept:false 保留语义）

## 验收标准

1. `mix compile` 0 error
2. 新增定向测试覆盖以下场景，全部通过：
   - UCL `accept: false` → 直接拒绝，不受态度/气血影响
   - UCL `accept: true` + 气血充足 + 敌对态度 → 接受开战
   - UCL `accept: true` + 气血不足（<75%） → 拒绝（「今天有些疲惫」）
   - UCL `accept: true` + friendly 态度 + 气血充足 → 拒绝（「怎么可能是你的对手？」）
   - UCL `accept: true` + 已在战斗 + 非 heroism → 拒绝（「想倚多为胜」）
   - 未配置 engage.fight + 气血充足 + peaceful 态度 → 接受开战
   - 已在战斗 + heroism + qi >= 50% → 接受开战
3. 现有回归测试不增加新失败（`test/kantele/world/fight_challenge_test.exs`、`test/kantele/world/fight_player_confirm_test.exs`、`test/kantele/character/fight_command_test.exs`）

## 计划任务

| ID | 标题 | 状态 |
|----|------|------|
| #1829 | 建立 accept_fight 动态判定移植计划文档 | completed |
| #1830 | 修改 room.ex dispatch：attitude_decision 作为主要路径，engage_rule_deny 仅作为 accept:false 绝对拒绝 | pending |
| #1831 | 编写 accept_fight 动态判定定向测试 | pending |
| #1832 | 运行 mix compile + 定向测试，验证 0 error 且无新增失败 | pending |
| #1833 | commit + push（需用户明确授权，带 character_metadata_backup.sql） | pending |

## 决策优先级（修改后）

```
1. guarder_refuse?        → 拒绝（守卫配置，LPC guarder.c）
2. guarder_counter_kill?  → 反击（守卫配置）
3. engage_rule_deny?      → accept: false → 直接拒绝（LPC NPC 自写 accept_fight 返回 0）
4. attitude_decision      → Attitude.decide_fight/4（LPC 基类 inherit/char/npc.c 默认行为）
   - {:refuse, msg} → 拒绝，渲染态度 msg
   - {:kill, msg}   → 反杀
   - {:engage, msg} → 继续
5. engage_rule_allow_msg  → UCL 自定义 msg（若有），覆盖态度 msg
6. engage(...)            → 开战
```
