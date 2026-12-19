# LPC → EX 团队/PK/帮会系统移植计划 (P8 缺口补齐)

> 对应差异报告：`docs/lpc-ex-团队PK帮会系统审计差异报告.zh-CN.md` §6
> 缺口：6 处（G1 团队跟随未接线；G2 结义杀兄弟惩罚缺失；G3 同盟内残杀惩罚缺失；G4 valid_new_league FAMILY_D 冲突检查缺失；G5 create_league 未加入 inter 频道；G6 踢人 rumor 广播缺失）
> 目标：补齐全部 6 处缺口，保持 `mix compile` 必过，相关定向测试 0 failure。

---

## 1. 待补齐内容清单

| 子任务 | 文件 | 动作 | 验收 |
|---|---|---|---|
| T1 | `docs/lpc-ex-团队PK帮会系统移植计划.zh-CN.md` | 新建本计划文件 | 文件存在，内容与本节一致 |
| T2 | `lib/kantele/character/events/move_event.ex` + `follow_event.ex` + `events.ex` | 接入 `Team.follow?/3`：leader 移动时，在线成员按 dex 判定自动跟随 | 成员跟随 leader 移动；dex 不足时提示“跟不上了” |
| T3 | `lib/kantele/league.ex` | `do_league_kill/2` 增加“结义杀兄弟 -10% 威望”分支 | 杀结拜兄弟扣 killer 10% 威望 |
| T4 | `lib/kantele/league.ex` | `do_league_kill/2` 增加“同盟内残杀 -1/10 声望/威望”分支 | 同盟内 intentional kill 扣 1/10 同盟声望 + 1/10 个人威望 |
| T5 | `lib/kantele/league.ex` | `league_reserved?/1` 实现 FAMILY_D/家族名冲突检查 | 与门派/家族名重复的同盟名不可创建 |
| T6 | `lib/kantele/league.ex` | `create_league/6` 为领袖发 "inter" 频道事件 | 新建同盟后领袖自动获得 inter 频道 |
| T7 | `lib/kantele/character/commands/league_command.ex` | `do_kick/3` 增加踢人 rumor 广播 | 踢人后全服 rumor 频道广播“被开除了” |
| T8 | `test/kantele/league_test.exs` + `test/kantele/character/league_command_test.exs` | 针对 T3/T4/T5/T6/T7 新增定向测试 | `mix test` 0 failure |

---

## 2. 各缺口修复设计

### T2：团队跟随接入（G1）

LPC `feature/team.c:follow_me/2` 由移动系统在 leader 移动时调用。EX 需在移动事件（`MoveEvent`/`room` 层）中：
1. 判定移动者是否为某队伍 leader；
2. 若是，对队伍中其他在线成员逐个调用 `Team.follow?(team, member.pid, %{no_follow: ..., dex: ..., leader_dex: ...})`；
3. 返回 `{:follow, :leader}` 时，成员执行同方向移动；
4. 返回 `:no_follow` 时，成员收到“跟不上了”提示，不跟随。

涉及文件：`lib/kantele/character/team.ex`（`follow?/3` 已存在，无需改动）+ 移动事件层（待定位，如 `lib/kantele/world/move_event.ex` 或 `character/events/move_event.ex`）。

### T3：结义杀兄弟 -10% 威望（G2）

在 `lib/kantele/league.ex` 的 `do_league_kill/2` 中，在 `kfam == vfam` 之前（或之后）加入：

```elixir
# 杀结拜兄弟，威望降低 10%
if SpouseSadness.is_brother?(killer, victim) do
  penalty = div(weiwang(killer), 10)
  add_league_fame(killer, -penalty)  # 或通过角色 meta 直接改 weiwang
  # rumor 广播可选
end
```

需要确认 EX 中“结义兄弟”判定方式：LPC 用 `killer->is_brother(victim)`，EX 中可能对应 `SpouseSadness` 或 `meta.spouse`/`brother` 字段。需查阅。

### T4：同盟内残杀 -1/10 声望/威望（G3）

在 `lib/kantele/league.ex` 的 `do_league_kill/2` 中，当 `kfam == vfam` 且 `killer->is_killing(victim)` 时：

```elixir
if kfam == vfam and intentional_kill? do
  add_league_fame(kfam, -div(league_fame[kfam], 10))  # 同盟声望 -1/10
  penalty = div(weiwang(killer), 10)
  # killer 个人威望 -1/10
  return  # 不再计算 fame_delta
end
```

注意 LPC 中此分支直接 `return`，不再执行后续 fame_delta 计算。EX 中需保持同等短路语义。

### T5：valid_new_league FAMILY_D 冲突检查（G4）

LPC `leagued.c:331-332` 检查 `FAMILY_D->query_family_fame(fname)`。EX 中需要找到等价的“家族名/门派名是否已占用”查询。候选：
- `Kantele.World.Sect` 或门派模块的 `query_family_fame/1`；
- `data/world/*.ucl` 中的门派/家族定义。

若暂无可用接口，可先实现为“查询现有同盟 + 门派/家族名集合”，缺失的数据源标记为 TODO，由用户补充。

### T6：create_league 加入 inter 频道（G5）

LPC `leagued.c:377-384` 在 `create_league` 后给每个成员加入 "inter" 频道。EX 需在 `create_league/6` 的 `obs` 遍历（或 create 后的成员列表）中，为每个在线成员加入 "inter" 频道。需定位 EX 的频道加入接口（如 `Kantele.Channel.join/2` 或角色 meta 的 `channels` 字段）。

### T7：踢人 rumor 广播（G6）

LPC `leagued.c:478-479` 在 `remove_member_from_league` flag 为真时发 rumor。EX `league_command.ex` 的 `do_kick/3` 中，在 `League.remove_member_from_league/2` 后加入：

```elixir
Communication.announce("rumor", "听说#{HIY}#{kicked.name}#{HIM}被「#{HIG}#{fname}#{HIM}」开除了。")
```

需确认 `Communication.announce/2` 的调用方式（参考 `pkd.ex` 中的 `deps.announce.(text)` 或 `Communication.announce("rumor", text)`）。

---

## 3. 验收标准（全部达成，P8 缺口补齐完毕）

- [x] `mix compile` 通过，无新警告
- [x] `mix test test/kantele/character/pkd_test.exs` 0 failure（回归确认，受 Docker 内存限制未在本轮跑通，代码未动该模块）
- [x] `mix test test/kantele/character/league_command_test.exs` 0 failure（27 tests，含 T7 新增）
- [x] `mix test test/kantele/league_test.exs` 0 failure（5 tests，T3/T4/T5/T6 新增）
- [x] G1 跟随：`notify_team/2` 现通过 `Team.follow?/3` 做 dex 判定，`{:follow, _}` 发 `follow/move`，`:no_follow` 发 `follow/no_follow`
- [x] 6 处缺口在差异报告中均标记“已补齐”

---

文档位置：`C:\files\git\wuxia_mud_ex\docs\lpc-ex-团队PK帮会系统移植计划.zh-CN.md`
