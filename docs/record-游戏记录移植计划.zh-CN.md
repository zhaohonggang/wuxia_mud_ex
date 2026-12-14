# `record` 游戏记录命令与统计计数器移植计划（2026-12-13）

> 状态：**已实现（R1/R2/R3/R4 落地，待提交）**（Task #7，2026-12-14）
> 权威源：`C:\files\git\mud\cmds\usr\record.c`（123 行）
> 审计来源：`docs/LPC-EX-缺口审计-2026-12-13.zh-CN.md` §十
> 原则：输出逐行对齐；计数器必须来自真实行为，不用假数据填充。

---

## 一、LPC `record` 输出

`record` 无参数查看自己；带参数仅巫师可查看他人（`wizardp` + `valid_grant("(wizard)")`），否则「只有天神能察看别人的状态。」。玩家未出生时「还没有出生呐，察看什么？」。

输出字段：

| 分类 | 字段 | LPC 来源 |
|---|---|---|
| 生日礼物 | `sizeof(birthgift)` | `birthgift/<age>` 标记 |
| 武庙祈福 | `state/pray` | 武庙祈福次数 |
| 打工 | `mark/job_smith`、`mark/job_copy`、`mark/job_sew`、`mark/job_cook`、`mark/job_peiyao`、`mark/job_zhonghua`、`mark/guofu_job`、`mark/job_mine1`、`mark/job_transit1`、`mark/job_mine2`、`mark/job_transit2` | 各打工任务 |
| 任务 | `state/quest`（缺省回落 `quest_count`）、`state/mirror`（缺省回落 `mirror_count`） | 师门/宝镜 |
| 挑战 | `state/challenge`、`state/challenge_win` | 江湖挑战 |
| 屠人大赛 | `state/pk`、`state/pk_win` | PK 大赛 |
| 解谜 | `state/puzzle` | 支线解迷 |
| 生活 | `state/fish`、`state/hunt`、`state/zhenjiu`、`over_quest/liandan_quest` | 钓鱼/打猎/行医/炼丹 |
| 其它 | `thief`、`state/sleep`、`state/go * 5`（米）、`state/beg`（仅丐帮） | 偷窃/睡觉/移动/乞讨 |

输出使用 `HIC/HIY/HIW` 色码与 `≡---≡` 分隔线，末尾 `cecho("……更多游戏记录完善中……")`。

---

## 二、EX 现状

| 能力 | EX 现状 | 结论 |
|---|---|---|
| `record` 命令 | 无 | **缺失** |
| `birthgift/<age>` | `wenmiao/pray.ex` 已写 `meta.env`，可统计 | 已有 |
| `state/pray` | `wumiao2/pray.ex` 已累加 | 已有 |
| `mark/job_smith` | `smith.ex` 持久到 `meta.marks` | 已有 |
| `mark/job_copy` / `job_sew` / `job_mine` | `jobs.ex` 使用 | 已有（键名与 LPC 有差异，需核对） |
| `mark/job_cook` / `job_peiyao` / `job_zhonghua` / `guofu_job` | `job_ask.ex` / `peiyao.ex` / `task.ex` 使用 | 部分已有 |
| `mark/job_transit1/2`、`job_mine2` | 未找到 | **缺失** |
| `state/quest` / `state/mirror` | `quest_count` / `mirror_count` 已有，`state/*` 键未写 | 部分已有 |
| `state/challenge` / `state/challenge_win` | `challenge_combat.ex` 写 `state/challenge_win`；`state/challenge` 覆盖不全 | 部分已有 |
| `state/pk` / `state/pk_win` | 未找到 | **缺失** |
| `state/puzzle` | 未找到 | **缺失** |
| `state/fish` / `state/hunt` / `state/zhenjiu` | 未找到 | **缺失** |
| `over_quest/liandan_quest` | 未找到 | **缺失** |
| `thief` | `room.ex` 读 `attributes["thief"]`，有偷窃计数语义 | 部分已有 |
| `state/sleep` / `state/go` / `state/beg` | 未找到 | **缺失** |

### 影响面

1. 玩家无法查看自己的游戏记录，LPC 的成就/统计反馈缺失。
2. 即使直接实现 `record`，大量字段只能显示 0，属于「有界面无数据」，不符合 `ex ≥ lpc`。
3. 缺失计数器对应的行为（钓鱼/行医/屠人大赛/解谜等）是否已建模也需要逐项确认；不能只补显示。

---

## 三、缺口清单与优先级

| # | 缺口 | 优先级 | 说明 |
|---|---|---|---|
| R1 | `record` 命令与视图 | P3 | 自己查看；巫师查看他人（权限门） |
| R2 | 已有计数器接入 | P3 | birthgift/state/pray/marks/quest_count/mirror_count/challenge_win |
| R3 | 缺失计数器补齐 | P3 | transit/mine2/pk/pk_win/puzzle/fish/hunt/zhenjiu/liandan/sleep/go/beg |
| R4 | 对应行为确认 | P3 | 钓鱼/行医/屠人大赛/解谜等是否已有玩法；无玩法则计数器无意义，需另立任务 |

---

## 四、移植设计

- 新增 `Kantele.Character.RecordCommand` + `RecordView`，输出逐行对齐 LPC。
- 统一读取 `character.meta`：
  - `meta.marks`（`mark/*`）
  - `meta.env`（`state/*`、`over_quest/*`、`birthgift/*`、`thief`）
  - `meta.stats`（`quest_count`、`mirror_count`、`challenge_win` 等）
- 缺失字段显示 0，但必须在文档/测试中标注「该计数器未建模」，不能把 0 当成真实数据。
- 计数器补齐顺序：先接已有（R2），再补行为侧（R3/R4）。
- 巫师查看他人：`Access.wizardp/1` + `valid_grant` 等价门；离线玩家用 `Records.load/1`。
- 文案、色码、分隔线、`state/go * 5`、丐帮 `state/beg` 分支逐字保留。

---

## 五、任务拆分

| Task | 内容 | 验收 |
|---|---|---|
| R1 | 命令 + 视图 + 权限门 | 自己/他人/未出生/非巫师四分支文案 |
| R2 | 已有计数器接入 | 每个字段有真实来源；单测注入 meta 验证输出 |
| R3 | 缺失计数器写入点 | 每个计数器至少一个行为侧测试 |
| R4 | 未建模行为审计 | 输出「已有/待建」清单；待建项另立任务，不静默显示 0 |

---

## 六、验收标准

- `mix compile` 通过。
- 定向测试：输出逐行、色码、缺省回落、巫师权限、丐帮分支、`state/go * 5`。
- 不自行运行全量回归（`AGENTS.md §0.4`）。
- 不把 `lpc_example` 的原始拷贝当实现。

---

## 七、风险与已知差异

- LPC `record` 的 help 文本写的是「指令格式: time」，是原版笔误；EX 保留原样还是修正需用户决定，默认逐字保留。
- 部分计数器在 LPC 中也只有写入没有读取（或反之），需逐项核对，避免「补了显示但行为没写」。
- EX 的 `mark/*` 键名与 LPC 存在 `mark/job_mine` vs `mark/job_mine1` 之类差异，接入时需做映射表，不直接改历史数据。

---

## 八、实现结果（2026-12-14）

### 落地文件
- `lib/kantele/character/record.ex`：纯函数层。逐字生成 LPC 全文（HIC/HIY/HIW 色码、64 段 `≡---≡` 分隔线、`%-30s%-20s` 列宽、女性行、丐帮行、`state/go*5`）；统一从 `meta.env` / `meta.marks` / `meta.stats` / `meta.quests` / `attributes` 抽真实计数。
- `lib/kantele/character/commands/record_command.ex`：命令层。无参看自己；带参巫师门（`Access.wizardp/1`）+ present/find_player 目标解析；未出生/非巫师/无目标三分支文案。
- `commands.ex`：`record` / `记录` 注册（带可选参数）。

### R3 已补写点（行为已在 EX 存在）
- `state/beg` ← `beg_credit_event.ex` `:success` 分支（乞讨成功后写 `meta.marks`）。
- `state/sleep` ← `sleep_command.ex` `start_sleep`（保留原 `temp.sleep_count`，另写持久 mark）。
- `state/hunt` ← `hunt_command.ex` `send_attack`（EX 无捕兽夹对象，成功发起狩猎时写同形 mark）。

### R4 未建模行为清单（输出仍为 0，与 LPC 缺省一致，但无行为侧写入）
- `job_zhonghua`（种花）、`job_mine1/2`、`job_transit1/2`（采石/采矿送货）：EX 无对应玩法。
- `pk` / `pk_win`（屠人大赛）：EX 无 PK 大赛 daemon（LPC `adm/daemons/pkd.c`）。
- `puzzle`（支线解迷）：EX 有李瘦辞灯谜但外部 API 缺部署 → 降级提示，不落地计数。
- `fish`（钓鱼，`clone/misc/diaogan.c` 钓竿）：EX 无钓竿对象/玩法。
- `zhenjiu`（行医，`d/beijing/obj/yinzhen.c` 银针）：EX 银针模块为桩（技能检查依赖缺失），未接计数。
- `liandan_quest`（炼丹，`d/beijing/npc/liandan_yaochun.c`）：EX 无对应玩法。
- `state/go`（移动距离）：EX 移动走房间进程中央管线（`Room.movement_request`），无逐次成功移动钩子；加计数需改全服移动路径，风险高，另立任务处理。

以上项不静默填假数据：`Record.unmodeled/0` 显式列出，测试校验清单不被悄悄删减。

### 验证
- `test/kantele/character/record_test.exs`：**21 tests / 0 failures**（路由/权限/字段/色码/列宽/女性/丐帮/go*5/未建模清单）。
- R3 行为侧回归：`beg_events_test` / `sleep_command_test` / `hunt_command_test` 加计数断言。四套合计 **39 tests / 0 failures**。
- `mix compile --no-start` 通过；未跑全量回归（`AGENTS.md §0.4`）。
