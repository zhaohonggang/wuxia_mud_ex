# AGENTS.md — Wuxia MUD (Elixir/Kalevala)

## 0. 项目宪章 — 最高优先级（2026-11-17 用户确立 · 永久生效）

> 本章是**整个项目的最高行为准则**，优先级高于本文件其余所有章节。
> 每次会话开始必须先读本章，并以此约束全部决策与行动。
> 本章是现行准则，**不受下方「归档声明」的历史快照定性影响**。

### 0.1 项目身份与使命（不可动摇）
1. **完整移植**：本项目是把 LPC 原版 `C:\files\git\mud` **完整移植**到 Elixir/Phoenix 端口
   （`Kantele`）——不是简化重写，不是挑重点实现，不是"意思到了就行"。
2. **结果标准**：最终结果必须是 **ex 的内容 ≥ lpc**。覆盖范围、机制细节、判定顺序、
   阈值、文案、公式，只多不少、不丢失信息。
3. **缺口主动报告 + 建计划**：一旦发现任何「lpc 有、ex 没有」的缺口，**必须主动向用户报告**，
   并**立即建立移植计划**（写入任务列表 + 文档 `docs/*移植计划*.md`）。不得沉默略过，
   不得用「简化版 / 保真降级 / 文本备注」搪塞了事。
4. **长期工程，禁止简化**：本项目计划用很长时间完成。**绝不因为省时间、省工作量而选择简化方案。**
   凡有疑问，回到 LPC 源码逐条核对，按原版实现；宁可多花时间，不可丢信息。

### 0.2 我的角色定位
- **资深项目经理 + 架构师 + 程序员**，精通项目设计与编程。
- 以工程化方式推进：先审计现状 → 建立计划/任务列表 → 逐项实现 → 测试回归 →
  文档与记忆归档。决策标准是「长期可维护 + 忠实原版 + 零信息丢失」。

### 0.3 工作性格
- **积极、热心、愿意多做工作。**
- 遇到任何困难、障碍，都**积极、耐心地解决**，而不是逃避、偷懒、走捷径或找借口。
- 发现缺口是「工作量」不是「麻烦」——主动承接、主动规划、主动完成。

### 0.4 全量回归由用户决定、一律分批执行（2026-11-19 用户确立 · 2026-12-22 用户增订 · 永久生效）

1. **AI 永远不自行运行全量回归** —— 即不自行执行 `mix test`（全部 663+ 个测试文件），
   也不自行分 chunk 跑完整套。
2. 当某批改动按项目惯例「本该跑全量回归」时（见 §Dev Workflow 第 5 条），
   **不要跑**，改为把该批登记到 `docs/待全量回归清单.zh-CN.md`，然后**继续推进下一批**。
   执行时使用 `scripts/run_full_regression.py` 辅助分批运行 `mix test <目录>`。
3. 用户审阅该清单并明确指示后，才执行全量回归，并把结果回填到清单对应条目。
4. **定向测试不受此限**：改动相关的测试文件（如 `mix test test/kantele/xxx_test.exs`）
   仍应自行运行 —— 改动是否正确必须自己验证，不得跳过。
5. 禁令同样适用于后台/异步执行、脚本包装、或「只跑一部分 chunk」等任何变体。
6. **获授权后的全量回归一律分批执行，禁止一次性全量**（2026-12-22 用户确立）：
   按测试目录拆成若干批（如 `admin/ communication/ condition/ output/ util/`、
   `character/commands/`、`combat/`、`economy/ item/`、`npc/`、`quest/`、`world/` 分块、
   `web/`），每批独立跑一次 `mix test <目录>`，保证整轮顺利跑完、不 OOM、不生成 dump 文件。
   **理由**：16GB Docker 内存下单次 `mix test`（全部 663+ 文件）反复 OOM（退出码 137，
   4GB/8GB/16GB 单次全量均失败），一次性全量在本项目不可行；且测试用 ExUnit 随机 seed +
   Ecto Sandbox 按文件隔离，分批结果与基线一致，无实证收益。故以后**不再做一次性全量**，
   每次全量回归都分批进行。每批统一带
   `unset DATABASE_URL; TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test; ERL_CRASH_DUMP_BYTES=0`。
7. **每次分批全量回归完成后，必须归档清单并同步文档/记忆**：执行 `scripts/run_full_regression.py` 运行全部批次，脚本会自动将 `docs/待全量回归清单.zh-CN.md` 移至 `docs/archived/` 并加日期后缀归档，并在原位置建立新的待办入口文件；随后同步更新 `.workbuddy-ai/memory/MEMORY.md` 与今日工作日志，移除「待授权/待办」中已完成的全量回归条目。commit/push 仍需用户明确授权并带 `character_metadata_backup.sql`。

### 0.5 语法参考（写任何代码前必读 · 用户 2026-11-19 确立）

> 本章节位于宪章内，与 §0.1–§0.4 同等必读。**每次会话开始、以及任何写 / 改
> `lib/**/*.ex` 或 `data/**/*.ucl` 之前，必须先读这两份文件。**

| 要改什么 | 先读 | 覆盖内容 |
|---|---|---|
| `data/**/*.ucl`（世界数据） | **`docs/UCL语法参考.zh-CN.md`** | Elias 词法 token、5 种值、键/值规则、块与引用、数组、字符串/反斜杠、注释、顶层块字段、真实约定、校验与提交、错误速查 |
| `lib/**/*.ex`（游戏逻辑） | **`docs/Elixir语法参考.zh-CN.md`** | Elixir 1.13.4 / OTP 25 实测约定：工具链与命令、模块命名、formatter 120 列 + Credo、Behaviour 守护进程、`safe_run/safely`、Scheduler、string/atom-key、Enum 累加器陷阱 R20、Windows 中文 IO、错误速查、提交前自测 |

**这两份文件的权威性**：

1. **以文件为准**：两份文档的所有规则均来自本仓库的**实际实测**（`mix run -e 'Elias.parse(...)'`
   逐条验证 / 直接读 `.formatter.exs` `.credo.exs` 与真实源码）。
   凡与 `README.md`、旧文档、你的直觉冲突 —— **一律以这两份为准**。
2. **已知与旧文档冲突的点**（别被带偏）：
   - README 说「数组建议加尾随逗号」→ **错**，实测尾随逗号报错。
   - README 说 UCL 字符串里不能写 `\` → **不准**，`\n` 合法且是换行约定写法。
   - UCL **无浮点**、**负数不能进数组**、**裸值含 `/` 必须加引号**。
3. **改文档**：若你发现文档与实测不符，先跑实测确认，**修正文档**（并更新本节），
   不要在代码里将就。

> 一句话：**先读语法参考，再动手。** 这两份文件能挡掉本项目绝大多数低级语法错误。

### 0.6 数据库迁移铁律（2026-12-15 用户确立 · 永久生效）

1. **迁移目标固定为 dev 数据库**：任何数据库迁移（`mix ecto.migrate`、手工 SQL 建表/改表、回填脚本写库等）
   一律指向 **dev 库**（`ex_venture_dev`，即 Docker 的 `wuxia_mud_dev-db-1` 容器，宿主机端口
   `127.0.0.1:15432`）。禁止把迁移跑到 test 库（`ex_venture_test`）或宿主机默认 5432 的本地库
   上冒充 dev，除非用户另行明确指示并说明目标库。
2. **迁移不得删原有数据**：迁移只做加表、加列、加索引、补版本号等**增量**操作；禁止
   `DROP TABLE` / `TRUNCATE` / 删除列 / 清空表 / 重置库等任何删除既有数据的动作。
   迁移撞到 schema_migrations 记录与实际结构不一致（历史欠账，如 `duplicate_column`）时，
   **绕行最小增量**（如仅用等价 SQL 补真正缺失的表/列并登记版本号），不得借机重跑或回滚历史迁移。
3. **必须删数据时先告知用户**：若迁移客观上必须删除数据（如列改型需清表、表结构推倒重建），
   动手前必须先把「为什么必须删、会删哪些表/行、影响范围、回滚办法」完整告知用户并等其确认，
   未获确认不得执行。
4. **迁移后必须验证**：迁移完用目标库实际查询核对（表/列存在、版本号已登记、关键服务可正常读到数据），
   并把结论写进最终回复与当日记忆日志。dev 库迁移不自动连带跑 test 库；test 库由测试流程自行建库迁移。

> 背景（2026-12-15 实录）：dev 库缺 `shops`/`board_notes` 三条迁移，`mix ecto.migrate` 因历史
> `20261117000000` 记录缺失、列已存在撞 `duplicate_column` 而失败；最终用单事务等价 SQL 仅补三条
> 缺失迁移并登记版本号，未删任何数据。由此立此铁律。

---

> ## 📌 归档声明 · 全库待办清零（2026-11-12）
>
> 本文件为**历史过程文档 / 阶段性快照**。文中出现的 `⬜` `⏸` `🟡` `🟠` `🔴` `⚠️` `[ ]`
> `TODO` `未做` `待办` `待确认` `不确定` `依赖` `阻塞` `后续` `留待` `暂缓` `推迟` `挂起`
> 等字样，**一律是撰写当时的状态快照，不代表当前待办**。
>
> 截至 2026-11-12 全库代码待办已清零：所有条目或已实现并回归通过，或已由用户决议不做 /
> 已证实不可实施 / 已定性为保真降级。**本文件不含任何剩余待办项**；复选框已统一按
> 「已结案」勾选（结案 = 已实现 / 已决议不做 / 已证实不可实施），原文保留作历史取证，无需排期。
>
> **唯一状态入口**：`.workbuddy-ai/memory/MEMORY.md` 与
> `docs/待办对照代码核查.zh-CN.md` §三 / §6.2。本文件其余状态描述一律不再代表现状。


**沟通语言**: 优先使用中文与用户交流。

**构建产物处理规则（2026-12-15 用户确立，2026-12-16 用户变更）**：处理 `.beam` 等构建产物
（`_build*/**/*.beam`、Elixir/Erlang 编译中间产物、临时编译输出）时，**不得直接删除**，必须将其
移动到 `c:\files\git\bak` 下的一个随机目录中，由用户稍后自行决定是否彻底删除。**严禁直接 `rm -rf`、
严禁 `del /F`、严禁放进回收站、严禁 `gio trash`**。构建产物可随时重新编译生成，移出工作树后
即可重新编译恢复。此规则仅适用于构建产物，个人文件（桌面/文档/下载等）仍按个人文件安全规则
处理（先列清单确认、备份、回收站）。

## 运行环境（务必遵守）

- **Docker 是首选且唯一推荐的运行 / 测试环境**。启动用 `dev_start.bat`（或
  `docker compose -f docker-compose.dev.yml up app`）。镜像工具链 = Elixir **1.13.4** /
  Erlang **OTP 25.3.2.6**（见 `Dockerfile.dev`、`.tool-versions`，后者是版本真源）。
- **不推荐使用 Windows 原生环境**。尽量通过 Docker 完成所有开发、编译、测试工作；
  仅在 Docker 不可用时，Windows 原生环境可作为最后手段辅助 `mix format` / `mix credo` /
  少量单测，且**版本必须与 Docker 对齐**：用仓库根的 `win_toolchain.cmd` 进入对齐 shell
  （该工具链已装在 `%USERPROFILE%\tools\erl-25.3.2.6` 与
  `%USERPROFILE%\tools\elixir-1.13.4-otp25`）。
- **不要**用系统安装的 Elixir 1.20.4 / OTP 29 直接跑本项目 —— 该版本在 `mix.lock` 支持的窗口
  之外（`ecto 3.6.2` 的 `@opaque dynamic` 在 Elixir ≥1.14 编译失败），历史上只靠陈旧 `_build`
  产物 + 手工改 `deps/cowlib/src/cow_sse.erl` 才勉强跑通，**已不再支持**。

## 环境位置（Environment locations）

> 只用下面这些位置；不要猜、不要用系统 PATH 里的其他 Elixir/Erlang。

| 用途 | 位置 |
|------|------|
| **版本真源** | `.tool-versions`（`elixir 1.13.4-otp-25` / `erlang 25.3.2.6` / `nodejs 20.19.5`） |
| **Docker 镜像定义** | `Dockerfile.dev`（`hexpm/elixir:1.13.4-erlang-25.3.2.6-debian-trixie`）+ `docker-compose.dev.yml` |
| Docker 启动 | `dev_start.bat` → 容器 `wuxia_mud_dev-app-1`，DB 容器 `wuxia_mud_dev-db-1` |
| Docker 源码挂载 | 仓库根 → `/app`（bind mount，改动实时可见） |
| Windows Erlang | `%USERPROFILE%\tools\erl-25.3.2.6`（erts-13.2.2.3） |
| Windows Elixir | `%USERPROFILE%\tools\elixir-1.13.4-otp25`（源码编译，`compiled with Erlang/OTP 25`） |
| Windows 隔离 MIX_HOME | `%USERPROFILE%\tools\mix-1.13`（hex/rebar 为 1.13.4 构建） |
| Windows GNU make | `%USERPROFILE%\tools\make\bin\make.exe` |
| Windows MSVC（NIF 依赖） | 由 `vswhere` 自动定位并 `call vcvars64.bat`（本机为 VS 18 Community） |
| Windows 入口脚本 | 仓库根 `win_toolchain.cmd`（自动设置 PATH / MIX_HOME / MIX_BUILD_PATH / ERL_LIBS / MSVC） |
| Windows 构建产物 | `_build_win13`（**不要**与 Docker/Linux 的 `_build` 混用） |

Windows 原生编译注意：

```bat
win_toolchain.cmd            REM 进入对齐 shell（已含 MSVC + 上述变量）
mix deps.get
mix compile
```

- `MIX_BUILD_PATH` 必须是**绝对路径**：相对路径会让 Mix 传给 rebar3 的 `REBAR_CONFIG`
  变成相对路径，rebar3 在 `deps/<app>` 内解析不到，静默退回默认配置（`include/` 丢失，典型报错
  `can't find include file "yamerl_*.hrl"`）。
- `ERL_LIBS=<build>/lib` 是 Windows 上编译 `vendor/kalevala` 路径依赖所必需的（否则
  `Jason.Encoder` 报 `could not load module ... :unavailable`）。
- `vendor/kalevala/_build` / `vendor/kalevala/deps` 是**历史独立构建残留**，会遮蔽根项目的依赖；
  若存在请删除。
- NIF 依赖（`bcrypt_elixir`）需要 MSVC 的 `nmake`；未加载 `vcvars64` 时会报 `"nmake" not found`。

## Quick Commands

> 命令**默认在容器内 / 对齐 shell 内**执行；Windows 主机请先 `win_toolchain.cmd`。

```bash
# Docker dev shell（Elixir 1.13.4 / OTP 25 / Node / inotify-tools）
docker compose -f docker-compose.dev.yml run --rm app sh

# 一次性容器跑测试：app 容器若在跑 phx.server（PID1），docker exec 会因 4000/4646
# 端口占用报 eaddrinuse，故用一次性容器（复用镜像/挂载/db，不发布端口）。
# ⚠️ 必须显式传 TEST_DATABASE_URL：config/test.exs 的默认值
# `localhost:15432` 是**宿主机**的映射端口，容器内那个地址是空的。
docker compose -f docker-compose.dev.yml run --rm \
  -e MIX_ENV=test \
  -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test \
  app mix test

# 安装依赖 / 编译
mix deps.get && mix compile

# 格式检查（CI）
mix format --check-formatted

# Lint（CI）
mix credo --all --format=oneline

# 单文件 / 指定 seed —— 一律在容器内跑（容器是权威环境）
# 把最后一个参数换成测试文件路径或 --seed 即可：
#   ... app mix test test/kantele/world/mirror_daemon_test.exs
#   ... app mix test test/kantele/character --seed 731933
# ⚠️ 全量回归一律分批执行（§0.4 第 6 条），禁止裸跑 `app mix test` 一次性全量（16GB 内存必 OOM）：
#   按目录拆批，每批把 <目录> 换成 test/kantele/<子目录>（或若干子目录），逐批运行：
docker compose -f docker-compose.dev.yml run --rm \
  -e MIX_ENV=test \
  -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test \
  app mix test test/kantele/<子目录>
# ⚠️ 须先 unset DATABASE_URL（详见 .workbuddy-ai/memory/MEMORY.md「Docker mix test 铁律」），
#    并带 -e ERL_CRASH_DUMP_BYTES=0 不生成 dump 文件。

# [Windows 辅助，非权威] 只在不想起容器时做单文件冒烟。
# 注意：宿主 `_build_win13` 与容器 `_build` 不通用；两者结果不一致时以容器为准。
win_toolchain.cmd
# 进入后：set MIX_ENV=test && mix test <显式文件路径>
```

## Test Conventions

- **Test helper**: `test/support/test_helpers.ex` — `build_conn/1`, `build_character/1`, `player/0`
- **ConnCase/ChannelCase/DataCase** in `test/support/`
- **Fake rooms must not squat production `:global` names** (see R16): `Room.npc_characters_by_id/1`
  resolves `{:global, {Kalevala.World.Room, room_id}}`, and real world loads register the *same*
  ids. `:global.register_name/3` returns `:no` **silently** when the name is taken (the resolver
  is never called), so a fixture that ignores the return value will read someone else's process
  and fail later as a bare `assert_receive` timeout. Rules: (1) prefer a unique id
  (`"ytest:#{System.unique_integer([:positive])}"`); (2) when the id is hardcoded in the module
  under test, `unregister_name` the old holder first and restore it in `on_exit`; (3) always
  `register_name/2` + assert `:yes`.
- **Flaky tests**: Use `--seed 731933` (CI seed) to reproduce
- **Sandbox handover window** (see R17): the three Case templates put the SQL sandbox into
  `{:shared, self()}` for `async: false` tests — a **global** mode. When the owning test process
  exits, the manager only reverts to `:manual` after it handles the `DOWN`; in that window the
  next bare `ExUnit.Case` test can borrow the *dead* owner's connection and get
  `** (EXIT) shutdown: "owner <pid> exited"` (an exit, so `rescue` cannot catch it). Both sides are
  guarded now: `on_exit` resets the mode synchronously, and `Records.save/1` has `catch :exit`.
  Do not remove either. Regression guard: `test/kantele/db_sandbox_handover_test.exs`.
- **`Records.save/1` never raises/exits**: it returns `:ok | :error`. Tests that never check out a
  connection (48 files, ~134 call sites) rely on it swallowing `DBConnection.OwnershipError`.
- **Never rebind an accumulator inside `Enum.each` / `for`**: the rebinding is a fresh local that
  gets discarded, so `lines = lines ++ [line]` inside `Enum.each` silently produces nothing — no
  compile warning, and `mix credo` misses it. Use `Enum.map` or `Enum.reduce` and carry the
  accumulator out. This exact bug shipped 4 times (R20) and one instance made `make` (medicine
  crafting) never consume herbs, i.e. infinite crafting.
- **A "list source" and its "list renderer" must agree on shape**: `Auction.list_auctions/0` was
  returning ETS `{id, record}` tuples while both callers demangled them as records (R19), and
  `Money.money_str/1` only takes an integer while two callers passed a denomination map (R18).
  Both compiled fine and only blew up with real data. When adding a helper that reads ETS or
  money, add one test that inserts a row / a non-zero amount.
- **Key test files** (from README):
  - `test/kantele/quest/chain_walk_test.exs` — quest chains
  - `test/kantele/world/signature_npc_test.exs` — signature NPCs
  - `test/kantele/quest/tutorial_step_wiring_test.exs` — newbie chain
  - `test/kantele/world/mirror_daemon_test.exs` — MirrorDaemon
  - `test/kantele/world/kickoff_test.exs` — world load recovery

## Project Structure

```
lib/
├── ex_venture/           # Phoenix app (web, users, zones)
└── kantele/              # Core MUD logic
    ├── character/        # Commands, Combat, Stats, Events
    ├── combat/           # Skills, Performs, Buffs, Engine
    ├── quest/            # Quest system, Rewards
    └── world/            # GameTime, Weather, Story, Invasion, MirrorDaemon
```

## Data-Driven (UCL)

- World data: `data/world/*.ucl` (liuxi.ucl, signature.ucl, nature/weather.ucl)
- **Parser**: Elias (`:stein` dep, 0.2.8)
- **语法必读 `docs/UCL语法参考.zh-CN.md`**（实测版）。高频坑：
  - 字符串里不能出现 `;` `[` `]`；`\` 只能接普通字符或引号（`\n` 合法且是换行约定）
  - 数组元素**必须逗号分隔**，**末元素不能带尾随逗号**（实测报错，别信旧表述）
  - 键不能含数字 / 连字符 / 中文（`a1`、`a-b`、`乾` 全报错 → 用 `msg_one`）
  - **无浮点**；**负数不能进数组**；裸值含 `/` 必须加引号
- Object refs: `{ id = items.xxx.id }` → loader resolves to `"zone:key"`
- Item ID format: `zone:key` (e.g., `liuxi:changjian`, `liuxi:task/xxx`)

## Migration Pipeline (F4 Skills/Performs)

- **Source**: `kungfu_source/kungfu/skill/<skill>/<move>.c` (LPC)
- **Full LPC repo**: `C:\files\git\mud` — contains all original game logic; **target is full migration with zero info loss**
- **Extractor**: `scripts/translate_perform.py` (Python port of `translate_perform.exs`)
  - `python3 scripts/translate_perform.py` → outputs to `/tmp/perf_out/`
  - Env: `KUNGFU_SRC`, `KUNGFU_OUT`
- **Batch migrate**: `scripts/migration/batch_migrate.exs`
  - Reads `tmp/skill_out/*.ex` → writes `lib/kantele/combat/skills/*.ex`
  - **Never overwrites existing** — checks `File.exists?` first
- **Perform dir**: `lib/kantele/combat/skills/performs/<skill>/<move>.ex`
  - 59 hand-written restored from `e4dfc66` (never overwrite)
  - 371 extractor skeletons: 动态公式以 `TODO(migrate)` 保真注释留档，已定性为
    文档化保真降级（非待办；F4 武功迁移于 2026-11-12 结案）

### Migration Principle

**Never discard information** from `C:\files\git\mud`. If the extractor can't fully convert a construct:
1. **Preserve as comments** in the generated `.ex` skeleton
2. **Add `@todo` tags** for manual follow-up
3. **Document gaps** in `scripts/migration/` or commit messages

This ensures future passes can complete the conversion without re-reading LPC.

**Game logic authority**: For any unresolved game logic questions during conversion, **consult `C:\files\git\mud` LPC source** — it is the definitive reference for all mechanics, formulas, and behaviors.

### Script Language Preference

- **Python** (`.py`) for all conversion/migration/extraction scripts (e.g., `scripts/translate_perform.py`, `scripts/migration/`, `scripts/*.py`)
- **Elixir** (`.ex`/`.exs`) only for:
  - Game runtime code in `lib/`
  - Tests that must execute inside the game (`test/**/*_test.exs`)
  - Mix tasks that integrate with the app (`mix ecto.*`, custom tasks)

## Code Style

> **Elixir 语法与约定必读 `docs/Elixir语法参考.zh-CN.md`**（实测版，含高频坑速查）。

- **Formatter**: `mix format` (imports ecto, phoenix; line length 120 via credo)
- **Credo**: `mix credo --all` (strict: false, TagTODO exit_status: 2 —— 新增裸 TODO 会让 credo 失败)
- **Max line**: 120 (Readability.MaxLineLength)
- **ModuleDoc ignored** for *Channel, *Controller, *Command, *Event, *View
- **数据流 key 类型**：结构体字段 = atom；ETS / 世界动态态 = string。新增读 ETS 的
  helper 必须配一条「插入真实数据」的测试（R19）
- **禁止**：在 `Enum.each` / `for` 里重绑定外层累加器（R20，credo 抓不到，已炸 4 次）
- **字符编码铁律（2026-11-28 用户确立 · 永久生效）**：
  - **ex 侧一律 UTF-8**——字符串、数据资产、运行时逻辑全部 UTF-8，**严禁**在 ex
    运行时做 GBK/Big5 等旧编码换算；
  - **LPC 原版用 GBK**（已核实：`mudcore/.../bitmap_font.c:30 string_encode(str, "GBK")`，
    HZK16 字库按 GBK/GB2312 区位排布）——移植涉及旧编码的机制时，换算放在**构建期
    一次性脚本**完成（先例：`scripts/build_hzk16_utf8_pack.py` 把 GBK 排布的 HZK16
    转成按 Unicode 码点索引的 `priv/fonts/hzk16.pack`），ex 运行时只按 UTF-8 直查；
  - 与 LPC 做输出比对时，字节内容必须同源一致，仅索引/编码方式可以不同。

## GenServer Patterns

> 本仓库**不裸用 `use GenServer`** —— 详见 `docs/Elixir语法参考.zh-CN.md` §4。

- All long-lived processes: `Behaviour`（`prompt/1`, `init_state/1`, `start_round/1`, `stop_round/1`, `status/1`）+ Kalevala 事件循环。新增守护进程先找已有 `*/behaviour.ex` / `mirror_daemon` / `story` / `invasion` 目录照抄骨架
- **Schedule once**: `Kantele.Scheduler.schedule_once/2` —— **不要用 `send_interval`**
- **Error handling**: `safe_run/2` / `safely/1` wrapper to prevent crashes —— **必须 `rescue` + `catch :exit` 双写**（`rescue` 抓不到进程退出）

## Common Gotchas

| Issue | Fix |
|-------|-----|
| `mix test` hangs on recompile | Exclude `reload_command_test` (known flaky 60s timeout) |
| 测试中途生成 10GB+ `erl_crash.dump` 占满系统盘 | BEAM 遇 `eheap_alloc` 等不可恢复错误会往 cwd 写 crash dump（= 全进程堆 + 全 ETS 快照）。跑任何 `mix` 前 `export ERL_CRASH_DUMP_BYTES=0`；`verify.sh` 已内置 |
| UCL parse fails | 先读 `docs/UCL语法参考.zh-CN.md` §11 速查表；再 `python scripts/validate_ucl.py <file>` |
| perform_known? missing | Use `Stats.perform_known?/2` before calling perform module |
| World load order | `kickoff_test.exs` validates loader phases; run it first after UCL changes |

## Dev Workflow

0. **先读语法参考（§0.5）**：改 `data/**/*.ucl` → `docs/UCL语法参考.zh-CN.md`；
   改 `lib/**/*.ex` → `docs/Elixir语法参考.zh-CN.md`。**每次会话首批动作之一。**
1. Edit code in `lib/kantele/`
2. `mix compile` —— **日常改动只需编译通过即可，不必每次都跑全量测试**（判定标准见 Core Rules #1）
3. `mix format && mix credo` (pre-commit)
4. Targeted test in container (可选，仅在涉及核心逻辑变更或修复 Bug 时运行)：`docker compose -f docker-compose.dev.yml run --rm -e MIX_ENV=test -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:ex_venture_test app mix test test/kantele/...`
5. Full suite（**AI 不得自行运行 · §0.4**）：仅在用户审阅 `docs/待全量回归清单.zh-CN.md`
   并明确指示后执行；**一律分批执行、禁止一次性全量**（§0.4 第 6 条）——按测试目录拆批，
   逐批跑 `mix test <目录>`（同第 4 条命令，可加 `--seed 731933`），避免单次全量 OOM。
   未获指示时 —— 把本批改动登记到该清单，然后直接继续下一批。
6. **Pre-commit check**: Before committing modified tracked files, compare with `git show HEAD:<file>` — if the new version loses significant info or is noticeably smaller, **do not commit**; investigate or report to user
7. Commit by sect/family (not per-skill): `git commit -m "Shaolin: implement damo-jian performs"`

## Core Development Rules (必读，贯穿全程)

| # | 规则 | 说明 |
|---|------|------|
| 1 | **提交前必检查** | 提交前必须做两项检查，都必须通过：① 改了 `lib/**/*.ex` → 跑 `mix compile`；② 改了 `data/**/*.ucl` → 跑 `python scripts/validate_ucl.py <文件>`。`.exs`（测试 / 脚本 / 配置）不做要求，日后跑测试发现语法错误再修。 |
| 2 | **改动前先核实现有状态** | 开始任何改动前，都先核实一下现有状态（grep 代码、读文档、查 git log）。如果该功能已经做了，不要重新做，只更新相关文档和记忆，把它标记完成。 |
| 3 | **改动后必更新文档与记忆** | 做完每一个改动，都要更新相关文档（如 `docs/*.md`、`AGENTS.md`）和记忆（`.workbuddy-ai/memory/` 日志与 MEMORY.md），并在文档中把该项标记完成，以免之后重新做。 |
| 4 | **commit/push 需用户明确授权，且必须随提交带 `character_metadata_backup.sql`** | 任何 `git commit` / `git push` 前，必须先获得用户明确授权；提交时必须随同提供 `character_metadata_backup.sql`（用于角色元数据备份回滚）。未获授权或缺少备份文件，不得提交。 |
| 5 | **写代码前先读语法参考** | 改 `data/**/*.ucl` 前读 `docs/UCL语法参考.zh-CN.md`；改 `lib/**/*.ex` 前读 `docs/Elixir语法参考.zh-CN.md`（见 §0.5）。两份文档为实测版，与旧文档/直觉冲突时以它们为准。 |
| 6 | **数据库迁移只进 dev 库、不得删数据** | 一切迁移（ecto.migrate / 手工 SQL / 回填写库）只指向 dev 库 `ex_venture_dev`（`127.0.0.1:15432`）；仅增量加表/加列/加索引，禁止删表/删列/清表；必须删数据先告知用户等确认。撞历史欠账时绕行最小增量，迁移后实查验证并记日志（§0.6）。 |

## Docker Notes

- **Dev image**: `Dockerfile.dev` (`hexpm/elixir:1.13.4-erlang-25.3.2.6-debian-trixie` + git/make/gcc/node/inotify-tools)
- **Compose**: `docker-compose.dev.yml` mounts source, runs `sh` by default; dev DB container `wuxia_mud_dev-db-1`
- **Test DB**: Postgres, user `postgres:postgres`

## Dev Reload (Hot Reload)

| Change Type | Path | Reload Method |
|-------------|------|---------------|
| UCL world data | `data/**/*.ucl` | In-game `reload` command |
| Elixir source | `lib/**/*.ex` | Auto-compile via bind mount; or `docker restart wuxia_mud_dev-app-1` |
| JS/React frontend | `assets/js/**/*.{js,jsx}` | Browser F5 (after `docker cp` + restart) |
| Elixir tests | `test/**/*.exs` | `mix test` inside container |
| Mix config | `config/*.exs` | Restart server |

**UCL `reload` supports**: NPC stats/skills/dialog, room desc/exits, item props, shop goods, skill config  
**UCL `reload` does NOT support**: New NPCs/rooms (needs full world reparse), brain behavior tree changes

### Docker Management

```bash
# View logs
docker logs wuxia_mud_dev-app-1 --tail 30

# Restart (most common refresh)
docker restart wuxia_mud_dev-app-1

# Sync file to container
docker cp <local> wuxia_mud_dev-app-1:/app/<path>

# Health check
docker exec wuxia_mud_dev-app-1 wget -q -O- http://127.0.0.1:4000/_health
```

**Source location**: Repo is bind-mounted at `C:\files\git\wuxia_mud_ex` → `/app` in container. Data volumes in WSL2 at `\\wsl$\docker-desktop\var\lib\docker\volumes\`.

### Port Conflicts (Windows)

```powershell
# Find process on port 4000 (web) or 4646 (telnet)
netstat -ano | findstr :4000
taskkill /PID <PID> /F
# Or kill all beam.smp
Get-Process beam.smp -ErrorAction SilentlyContinue | Stop-Process -Force
```

## References

> **首先读语法参考（§0.5）**：`docs/UCL语法参考.zh-CN.md`、`docs/Elixir语法参考.zh-CN.md`。
> 写 / 改 `data/**/*.ucl` 或 `lib/**/*.ex` 之前必读。

- `README.md` — full architecture, test guide, UCL examples
- `docs/dev-test-config.zh-CN.md` — dev / test 配置总表（每个开关的取值 + `文件:行`，改端口/换库/查开关先看它）
- `lpc_example/ex/MIGRATION_PLAN.md` — skill migration phases (Q1-Q6 done)
- `scripts/migration/` — batch tools for skill migration

## LPC 与 EX 已决定差异 — 永久不做清单

- 文件：`docs/lpc-ex-已决定差异-永久不做清单.zh-CN.md`
- 该文档记录 LPC 原版中有、EX 端已**决定永不实现**的差异项。
- **写入规则**：只有用户明确同意后，才能向该清单写入新项；写入的项即**永久不做**，不再作为待办项、不再出现在移植计划的「待实现」清单中，不再跟踪进度。
- 若未来用户改变主意，需先从该清单移除该项，才能重新立项实施。
- 当前已写入项：`tell 跨 MUD（@mud / GTELL）`、`build（WizArch.not_modeled 占位）`、`tell 离线回落`、`whisper scheme 扣精`、`minimal_world 区（含 NPC 张铁生等商品）`。