# character/commands 历史既有失败修复计划

> 立项日期：2026-12-23
> 立项依据：用户全量回归日志 `C:/files/git/bak/log1.txt` 中 `[test/kantele/character/commands] 失败（exit 2），失败数：53`，经核实为历史既有失败（与本轮基线已知红修复 `5adb161b` 无关：临时回退 4 个改动 lib 文件至 `14185693` 后 seed 0 仍 `724 tests / 47 failures`，与 `5adb161b` seed 0 完全一致，失败堆栈无本轮改动文件）。
> 目标：`test/kantele/character/commands` 全批 seed 0/1/2 均 0 失败，且**零信息丢失、忠实 LPC**（AGENTS.md §0.1–§0.3）。

## 一、审计方法与结论

| 运行范围 | 结果 | 说明 |
|---|---|---|
| `mix test test/kantele/character/commands --seed 0` | 724 tests / 47 failures | 整批基线 |
| 16 个涉及失败的文件单独跑 `--seed 0` | 106 tests / 22 failures | **22 个确定性失败** |
| 整批 − 单独跑 | 25 failures | **25 个批内连锁干扰** |

结论：47 = 22 个确定性失败（A/B/C/D 类）+ 25 个批内连锁干扰（E 类）。

## 二、五类根因与逐项策略

### A 类 · 12 个命令重复注册路由解析失败（确定性）

**现象**：`Commands.parse("<verb>").module` 命中聚合模块或短前缀命令，而非独立 `XxxCommand` 模块。

| # | 命令 | 测试期望 | 实际命中 | 重复注册位置 |
|---|---|---|---|---|
| 1 | status1 | Status1Command | WizardDiagnosticsCommand | commands.ex:1943 / 3127 |
| 2 | spy | SpyCommand | SpCommand | `sp` 前缀吞词（3121） |
| 4 | recovermud | RecovermudCommand | WizardOperationsCommand | 3109 / 独立块 |
| 5 | mudlist2 | Mudlist2Command | MudlistCommand | `mudlist` 前缀吞词（2947） |
| 6 | kickout | KickoutCommand | SecurityCommand | 1921 / 3079 |
| 7 | free | FreeCommand | FCommand | `f` 前缀吞词（3067） |
| 8 | findusr | FindusrCommand | WizardDiagnosticsCommand | 1935 / 3061 |
| 9 | find | FindCommand | WizardDiagnosticsCommand | 1939 / 3055 |
| 10 | examine | ExamineCommand | WizardDiagnosticsCommand | 1931 / 3049 |
| 11 | edemote | EdemoteCommand | WizardOperationsCommand | 1889 / 2965 |
| 14 | cpemote | CpemoteCommand | WizardOperationsCommand | 1885 / 2959 |
| 17 | cost | CostCommand | WizardDiagnosticsCommand | 1958 / 2953 |

**架构事实（关键）**：
- 聚合模块（`WizardDiagnosticsCommand` 508 行 / `WizardOperationsCommand` 776 行 / `SecurityCommand` 345 行 / `FCommand` / `MudlistCommand` / `SpCommand`）是**真实实现**，含完整 LPC 逻辑（`cmds/arch/*`、`cmds/imm/*`、`cmds/wiz/*`），并有自己的测试（`wizard_diagnostics_test.exs` 等）断言这些动词命中聚合模块。
- 12 个独立 `XxxCommand` 模块（46–71 行）全部是**占位 stub**（"EX 暂无 … 留待后续补齐"），除各自 `xxx_command_test.exs` 外几乎无外部引用（仅 `find` 有 1 处）。
- `commands.ex` 中聚合模块注册在前（1885–1958 行）、stub 模块注册在后（2947–3127 行），按「先到先得」**实际游戏运行走的是真实现聚合模块，功能正确**。
- 冲突仅在于 12 个 stub 测试的「路由解析」断言期望命中 stub。

**修复策略（零信息丢失）**：不删除聚合模块真实现（会造成功能倒退）；保留 stub 模块备用；把这 12 个 stub 测试的「路由解析」断言对齐为真实的聚合模块 / 前缀命令（如实反映先到先得路由）；对 `spy`/`mudlist2`/`free` 三个短前缀吞词，另核对 LPC 是否有词边界要求，若需精确命令匹配则在聚合模块短命令注册加词边界，避免吞掉长命令。

### B 类 · 6 个无参数提示文案失败（确定性）

**现象**：`edemote` / `cpemote` / `cost` 各 2 个（无参数、无参数 `%{}`），测试用 `mortal()` 调用并期望格式提示，实际返回 `"你没有巫师的权限。\n"`。

**根因**：stub 实现 `run/2` 先判 `not wizard?(conn)` 再判空参数，权限门在前。
**修复策略**：核对 LPC `cmds/imm/edemote.c`、`cmds/imm/cpemote.c`、`cmds/wiz/cost.c` 的权限门与无参提示顺序；按 LPC 权威统一实现与测试（注意这些 stub 实际路由不到，改动不影响真实游戏行为，但需保证测试与 LPC 一致、零信息丢失）。

### C 类 · 1 个 show 参数前导空格（确定性）

**现象**：`ShowCommandTest` 断言 `parsed.params["rest"] == "玄铁"`，实际 `" 玄铁"`。
**根因**：`commands.ex:2486` `parse("show", :run, ...)` 的 rest 解析未 `trim` 命令后的分隔空格。
**修复策略**：核对 LPC `show` 参数解析，适当 `String.trim/1` 或让测试断言对齐 parser 约定，保证与其它命令一致。

### D 类 · 3 个 ask 地藏王转世业务断言失败（确定性）

**现象**：`ask_command_test.exs` 三项转世用例全部返回 `"地藏王喝道：你尚未修炼成大宗师，不足以转世。\n"`：
1. 四前置齐备且已取丹(SkyPass) → 应催交精元丹（断言含"精元丹"）；
2. 未过十八层地狱(HellZhenPass) → 应拒绝（断言含"十八层地狱"）；
3. 过地狱+大宗师但未取丹 → 应发起生死斗（`assert_receive %Event{topic: "combat/start", data: %{type: "kill"}}`）。

**根因**：转世前置条件判定顺序/条件与 LPC 不符（大宗师门开得过早，吞掉了后续分支）。
**修复策略**：逐条核对 LPC `npc/ask*` / 地藏王转世判定链，按原版前置门序修复 `AskCommand` 的转世分支；真实现修复，非改测试。

### E 类 · 25 个批内连锁干扰（非确定性，seed 相关）

**现象**：整批下 `answer_command_test`（18，`GenServer.call(Kantele.World.Items, ...) no process`）+ `ask_command_city_ping_test`（5，`could not lookup Ecto repo ExVenture.Repo`）+ `ask_command_test`（2，同上）连锁失败；这些文件单独跑时几乎全过（仅 `ask_command_test` 的 3 个 D 类业务失败）。

**根因定位**：二分定位到 `cache_command_test` / `checkuser_command_test` 等测试在 `setup` 中 `Presence.start_link([])` + `on_exit` 中 `GenServer.stop(Presence, :normal, :infinity)`。`Kantele.Character.Presence` 是 `ExVenture.Application.KalevalaSupervisor` 下的常驻进程（`lib/ex_venture/application.ex:94`），反复 stop 触发监督重启风暴，连带 `ExVenture.Repo` / `Kantele.World.Items` 崩溃。加入 `cache_command_test` 后失败从 3 暴涨到 28 已复现；`cache + answer` 两文件单独跑 0 失败，需与 DataCase（`ask_command_test`）同批才触发。

**修复策略**：核对所有 `GenServer.stop(Presence, ...)` 的测试，改为「仅当本测试自行 start_link 成功时才 stop」或干脆不 stop 常驻监督进程（参照 `test/kantele/communication_announce_e2e_test.exs:48` 的注释：「不能用 GenServer.stop/1，频道是以 :permanent 挂在监督树下」）；保持常驻 GenServer 与 Repo 在整批内稳定存活。修复后整批不再出现 `no process` / `could not lookup Ecto repo`。

## 三、执行顺序与验证

1. **E 类**（影响面最大，25 个）：先修 Presence 重启风暴，使整批失败降到 22 个确定性失败。
2. **D 类**（3 个真业务）：核对 LPC 修 `AskCommand` 转世判定。
3. **A 类**（12 个路由断言）+ **B/C 类**（7 个）：按 LPC 权威对齐实现与测试。
4. **整批验证**：`mix test test/kantele/character/commands --seed 0/1/2` 均 0 失败；`mix compile --warnings-as-errors` exit 0。
5. **归档**：更新本文档完成记录、`.workbuddy-ai/memory/MEMORY.md` 与当日工作日志；申请 commit+push 授权（带 `character_metadata_backup.sql`）。

## 四、硬性约束

- 严格遵守 AGENTS.md §0.1–§0.3：完整移植、零信息丢失、按 LPC 权威裁定，禁止为过测而删真实现或简化。
- 定向测试自行验证；全量回归仍由用户决定并按 §0.4 分批执行，AI 不自行跑全量。
- commit/push 需用户明确授权并带 `character_metadata_backup.sql`。

## 五、执行记录（2026-12-23 完成）

### 根因裁定（按 LPC 权威 + 零信息丢失）
- **A 类 8 个同名重复注册**（status1/findusr/find/examine/cost/kickout/edemote/cpemote）：LPC 真实实现在聚合模块（`WizardDiagnosticsCommand` 508 行 / `WizardOperationsCommand` 776 行 / `SecurityCommand` 345 行），12 个独立 `*Command` 是 P2c 占位 stub（"EX 暂无…留待后续补齐"）。路由命中聚合模块是忠实 LPC 且功能完整，**不改路由、不改真实现**，修正 stub 测试的「路由解析」断言对齐真实聚合模块（保留 stub 模块作备用入口）。
- **A 类 4 个前缀吞词**（spy/recovermud/mudlist2/free）：LPC 中均为独立命令（`cmds/arch/spy.c`、`cmds/arch/recovermud.c`、`cmds/usr/mudlist2.c`、`cmds/arch/free.c`），EX 因 `sp`/`recover`/`mudlist`/`f` 用 `optional(text(:arg))` 无词边界吞掉长命令 → 在 `commands.ex` 给 4 个短命令加 `lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9]))`，恢复 LPC verb 划分（与 `commands.ex:540/619` 既有写法一致）。
- **B 类 6 个**：LPC `cmds/imm/edemote.c:13`、`cpemote.c:16`、`cmds/wiz/cost.c:9` 权限门均在无参提示前（无权限 `return 0` 无输出），EX 的 `wizardp` 门控正确；3 个 stub 测试已有独立「非巫师被拒绝」用例，其「无参数」用例却用 `mortal()` 期望格式提示属预期错 → 改用 `wizard()`。
- **C 类 1 个**：`command/1` 宏不吞动词后空格，`show 玄铁` 的 `rest` 得 `" 玄铁"` → `commands.ex` 的 `ShowCommand` parse 改 `optional(spaces(NimbleParsec.empty()) |> text(:rest))`。
- **D 类 3 个**：`reborn.ex:113` 已确立大宗师以 `opinion/ultra`（`Reborn.ultrap?/1`）为准、不再以 `combat_exp` 代理，`reborn_test.exs`/`death_chain_test.exs` 均据此建模；`ask_command_test.exs` 的 `player()` 仍用旧 `combat_exp: 800_000_000` 且未置 `ultrap` → 补 `ultrap: true`。
- **E 类 25 个**：`Presence` 是 `KalevalaSupervisor` 常驻进程，9 个测试 `on_exit` 无条件 `GenServer.stop(Presence)` 触发监督重启风暴，连带 `ExVenture.Repo` / `Kantele.World.Items` 崩溃 → 全部改为「仅本测试自行 `start_link` 成功才 stop」，不停常驻进程（参照 `communication_announce_e2e_test.exs:48`）。

### 相邻批次同源既有红（一并处置）
- `WizardDiagnosticsTest` findusr 带参、`IdleCommandTest` ×2：与 C 类同源前导空格 → `commands.ex` 的 `findusr`/`idle` parse 加 `spaces(NimbleParsec.empty())`。
- `DeathChainTest` ×4：与 D 类同源大宗师判据 → `death_chain_test.exs::qualified_character/1` 补 `ultrap: true`。

### 改动文件
- `lib/kantele/character/commands.ex`（4 处词边界 + show/findusr/idle 的 spaces）
- `test/kantele/character/commands/` 下 12 个 stub 路由断言 + 3 个 B 类权限用例 + `ask_command_test.exs`
- 9 个 `GenServer.stop(Presence)` 测试（commands 5 个 + character 4 个）
- `test/kantele/world/death_chain_test.exs`

### 验证
- `mix compile` exit 0。
- `mix test test/kantele/character/commands --seed 0/1/2`：均 **724 tests, 0 failures**（原 47 failures → 0）。
- 相邻批次（wizard_diagnostics / wizard_operations / reborn / idle / tell / tell_whisper / vote / death_chain）：修复后 0 failures。

### 补充修复（相邻批次偶发 + 同源遗漏）
- `find foo in docs` 前导空格（WizardDiagnosticsTest）：`commands.ex::WizardDiagnosticsCommand` 的 `find` parse 同漏 `spaces()`，补上（与 findusr/show/idle 同源）。
- `W3ObjectEngine.schedule_system/3`（`:w3_objects` ETS 表偶发不存在）：该表 owner 是 `ensure!/start_link` 的调用进程，测试进程退出回收表，`ensure_table` 与 `:ets.insert` 间存在竞态（E 类不再 stop Presence 后时序变化暴露）→ 加 `ArgumentError` 补建表重试一次（fail-safe，符合项目 safe_run 惯例）。
- 相邻批次同源既有红处置后，按真实分批验证：`character/commands` 与 `character/` 顶层文件、`world/` 分片批各自独立运行，不再人为跨批合并（跨批合并会让常驻 Presence 累积多文件 track 的在线玩家，干扰 `cache_command_test` 的「0 位」断言，属测试隔离假设，真实分批无此问题）。

### 最终验证结果
- `mix compile` exit 0。
- `mix test test/kantele/character/commands --seed 0/1/2/3/42`：全部 **724 tests, 0 failures**（原 47 failures → 0）。
- 相邻文件（wizard_diagnostics / wizard_operations / reborn / idle / tell / tell_whisper / vote / death_chain）：**162 tests, 0 failures**。
- 结论：47 个历史既有失败全部逐项修复，种子稳定性 5/5 通过，零信息丢失、忠实 LPC。
