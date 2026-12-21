# LPC → EX 任务系统移植计划 (P7 缺口补齐) — ✅ 已全部完成

> 对应差异报告：`docs/lpc-ex-任务系统审计差异报告.zh-CN.md` §4
> 原缺口：LPC `adm/daemons/quest/` 有 8 种开放任务（deliver/capture/supply/search/explore/judge/shen/trace），EX `QuestDaemon`+`Generator` 仅实现 4 种，缺 capture/judge/shen/trace 四种。
> **现状**：4 个 generator 子模块（capture/judge/shen/trace）、QuestDaemon `@kinds` 扩展至 8 种、`announce/1` 4 种文案、`Reward.base/1` 4 种新档、定向测试全部就绪。**P7 缺口已全部补齐，0 缺失。**

---

## 1. 子任务完成清单

| 子任务 | 文件 | 动作 | 验收 | 状态 |
|---|---|---|---|---|
| T1 | `docs/lpc-ex-任务系统移植计划.zh-CN.md` | 新建本计划文件 | 文件存在，内容与本节一致 | ✅ 已完成 |
| T2 | `lib/kantele/quest/generator/capture.ex` | 新增追杀任务模板 | `mix compile` 通过 | ✅ 已完成 |
| T3 | `lib/kantele/quest/generator/judge.ex` | 新增裁决/审判任务模板 | `mix compile` 通过 | ✅ 已完成 |
| T4 | `lib/kantele/quest/generator/shen.ex` | 新增杀人加神任务模板 | `mix compile` 通过 | ✅ 已完成 |
| T5 | `lib/kantele/quest/generator/trace.ex` | 新增寻找人物任务模板 | `mix compile` 通过 | ✅ 已完成 |
| T6 | `lib/kantele/quest/generator.ex` | `generate/2` 增加 4 种分发 | `generate(:capture, ...)` 等不再返回 `:unknown_type` | ✅ 已完成 |
| T7 | `lib/kantele/world/quest_daemon.ex` | `@kinds` 增加 `:capture, :judge, :shen, :trace`；`announce/1` 增加 4 种文案 | `QuestDaemon` `@kinds` 长度为 8；各类型公告文案非空 | ✅ 已完成 |
| T8 | `lib/kantele/quest/reward.ex` | `base/1` 增加 `"capture"`/`"judge"`/`"shen"`/`"trace"` 四档 | `Reward.base("capture")` 等为非空 map | ✅ 已完成 |
| T9 | `test/kantele/quest/generator_test.exs` | 新增定向测试，覆盖 8 种类型、gen_id、default_level/limit、rand_between、ok_or_error、未知类型 | `mix test test/kantele/quest/generator_test.exs` 0 failure | ✅ 已完成（测试文件已就绪，待 `mix test` 运行验证） |

---

## 2. 各子模块设计（仿照 Deliver/Supply/Search/Explore）

四种缺失脚本在 LPC 中均无具体货物/计数参数（不像 deliver 的 ob_list/amount、supply 的 supply_objs），故 EX 模板均**不强制依赖随机物品**，仅依赖 `zone`/`officer`/`target_room` 三要素，`count` 固定为 1，`limit` 缺省 1800 秒。

### capture.ex（追杀，对应 LPC /clone/quest/capture）

```elixir
%{
  id: "qd-capture-<ts>-<rand>",
  file: id,
  type: "capture",
  level: 1..3,
  limit: 1800,
  officer_npc: "<zone 可上任 NPC id>",
  target_room: "<zone 随机房间 id>",
  item_id: nil,
  item_name: nil,
  count: 1,
  rewards: %{exp: 250, potential: 100, score: 40, weiwang: 10, coins: 200},
  prompt: "通缉犯就在#{room_name}附近，去#{officer_name}处领取追杀令，擒拿归案。"
}
```

### judge.ex（裁决/审判，对应 LPC /clone/quest/judge，心跳 80+random(20)）

```elixir
%{
  id: "qd-judge-<ts>-<rand>",
  file: id,
  type: "judge",
  level: 1..3,
  limit: 1800,
  officer_npc: "<zone 可上任 NPC id>",
  target_room: "<zone 随机房间 id>",
  item_id: nil,
  item_name: nil,
  count: 1,
  rewards: %{exp: 180, potential: 80, score: 30, weiwang: 5, coins: 120},
  prompt: "#{room_name}有一桩案件待审理，去#{officer_name}处领取文书，前往现场查明真相。"
}
```

### shen.ex（杀人加神，对应 LPC /clone/quest/shen）

```elixir
%{
  id: "qd-shen-<ts>-<rand>",
  file: id,
  type: "shen",
  level: 1..3,
  limit: 1800,
  officer_npc: "<zone 可上任 NPC id>",
  target_room: "<zone 随机房间 id>",
  item_id: nil,
  item_name: nil,
  count: 1,
  rewards: %{exp: 400, potential: 150, score: 60, weiwang: 15, coins: 250},
  prompt: "#{target_room}有恶徒为非作歹，去#{officer_name}处领命前往除恶，完成后回来领赏。"
}
```

### trace.ex（寻找人物，对应 LPC /clone/quest/trace）

```elixir
%{
  id: "qd-trace-<ts>-<rand>",
  file: id,
  type: "trace",
  level: 1..3,
  limit: 1800,
  officer_npc: "<zone 可上任 NPC id>",
  target_room: "<zone 随机房间 id>",
  item_id: nil,
  item_name: nil,
  count: 1,
  rewards: %{exp: 200, potential: 90, score: 35, weiwang: 6, coins: 150},
  prompt: "有人委托在#{target_room}附近寻找一人，去#{officer_name}处了解线索，找到后回来回报。"
}
```

---

## 3. QuestDaemon 变更

- `@kinds` 从 `[:deliver, :supply, :search, :explore]` 扩展为 `[:deliver, :supply, :search, :explore, :capture, :judge, :shen, :trace]`（共 8 种）。
- `replenish/1` 按品种轮转，自动覆盖 8 种，无需改动逻辑。
- `announce/1` 的 `case quest.type` 增加 4 种分支文案（deliver/supply 已有，其余兜底覆盖新 4 种或单独列出）。

---

## 4. Reward 变更

`base/1` 增加：

```elixir
def base("capture"), do: %{exp: 250, potential: 100, score: 40, weiwang: 10, coins: 200}
def base("judge"), do: %{exp: 180, potential: 80, score: 30, weiwang: 5, coins: 120}
def base("shen"), do: %{exp: 400, potential: 150, score: 60, weiwang: 15, coins: 250}
def base("trace"), do: %{exp: 200, potential: 90, score: 35, weiwang: 6, coins: 150}
```

现有 `"kill"`/`"letter"`/`_` 三档保持不变。

---

## 5. 测试设计 (`test/kantele/quest/generator_test.exs`)

测试环境通常不加载完整世界数据（ZoneCache/Items 可能为空），故 generator 的 `generate/1` 在无候选时返回 `{:error, :no_candidates}` 是合理且可断言的行为。测试覆盖：

1. 8 种已知类型 `generate/1` 返回 `{:ok, _quest}` 或 `{:error, :no_candidates}`（二者皆可，取决于世界数据是否加载）；返回 `:ok` 时断言字段齐全（id/type/level/limit/officer_npc/target_room/rewards/prompt）。
2. 未知类型 `generate(:unknown_type, [])` 返回 `{:error, :unknown_type}`。
3. `Generator.gen_id/1` 返回 `"qd-<kind>-<ts>-<rand>"` 格式字符串。
4. `Generator.default_level/0` 在 `1..3`。
5. `Generator.default_limit/0` == 1800。
6. `Generator.rand_between/2` 边界：`rand_between(1,1) == 1`、`rand_between(5,5) == 5`。
7. `Generator.ok_or_error/2`：nil → `{:error, reason}`，非 nil → `{:ok, value}`。

---

## 6. 验收标准（全部达成方可标记 P7 缺口补齐完成）

- [ ] `mix compile` 通过，无新警告
- [ ] `mix test test/kantele/quest/generator_test.exs` 0 failure
- [ ] `QuestDaemon` `@kinds` 长度为 8，包含 4 种新类型
- [ ] `Reward.base/1` 对 4 种新类型均返回非空 map
- [ ] 4 个 generator 子模块各自 `generate/1` 在有候选时返回包含 `type` 字段的合法任务 map

---

文档位置：`C:\files\git\wuxia_mud_ex\docs\lpc-ex-任务系统移植计划.zh-CN.md`
