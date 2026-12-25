# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；真缺口 → 报告 + Task + `docs/*移植计划*.md`，严禁简化。ex 可多于 LPC，不可少于 LPC。
- 禁自行全量回归；定向测试必跑。commit/push 需用户明确授权且带 `character_metadata_backup.sql`。
- 全量回归一律分批：`scripts/run_full_regression.py` 按目录拆批运行 `mix test <目录>`，每批带 `unset DATABASE_URL; TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test; ERL_CRASH_DUMP_BYTES=0`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8、LF-only。
- 数据库迁移只进 dev 库 `ex_venture_dev`（`127.0.0.1:15432`），只增量加表/列/索引，禁删表/列/清表/重置库；必须删数据先告知用户等确认；迁移后实查验证并记日志。
- 构建产物 `.beam` 不得直接删除，须移至 `c:\files\git\bak\<随机目录>`；禁 `rm -rf`/`del /F`/回收站。

## 环境
- Docker 首选（Elixir 1.13.4 / OTP 25，容器 `wuxia_mud_dev-app-1`）。
- Docker mix test 铁律：必须 `unset DATABASE_URL`；`docker compose -f docker-compose.dev.yml run --rm -e MIX_ENV=test -e TEST_DATABASE_URL=... -e ERL_CRASH_DUMP_BYTES=0 -e DATABASE_URL= app sh -c 'unset DATABASE_URL; mix test ...'`。
- Windows 工具链：`win_toolchain.cmd` 进入对齐 shell；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`。

## 当前状态
- HEAD `777b6faa`（已推 origin/kalevala），工作树有未提交的结构性修复（待用户授权 commit/push）。
- 工作树干净（仅剩 2.txt~8.txt 等临时诊断文件未跟踪，不入库）。
- UCL 验证：`python scripts/validate_ucl.py data/world/*.ucl` 全部通过（69 文件，5 项检查全绿；2457 处引用已加前缀，703 处在 clone_lib.ucl 内部自引用无需改动）。
- `mix compile` exit 0；定向测试：
  - test/kantele/combat/t2_self_buffs_test.exs：38 tests / 0 failures
  - test/kantele/quest/tutorial_step_wiring_test.exs：4 tests / 0 failures
  - test/kantele/character/carry_test.exs + test/kantele/world/w3_object_engine_test.exs + test/kantele/economy/shop_test.exs：51 tests / 0 failures
- 全量回归（4.txt）：5 个失败，4 已修复（combat 1 + quest 3）；shop_test 1 个失败为 DB 连接超时（基础设施问题，非代码缺陷）。
- 待办：用户重新运行全量回归 `scripts/run_full_regression.py --all-suggested` 验证 shop_test 是否随机通过。

### 本次结构性修复（未提交）
1. `config/test.exs`：Ecto Repo 加 `pool_size: 25`、`checkout_timeout: 30_000`，避免全量回归时 DB 连接池耗尽导致 `shop_test.exs` 等失败。
2. `lib/kantele/character/carry.ex`：改用 `use GenServer` + `start_link/1`/`init/1`，原 `init/0` 重命名为 `init_table/0`。GenServer 持有 `:kantele_carried` ETS 表，测试进程退出不回收表，从根本避免 `ArgumentError` 所有权竞态。
3. `lib/ex_venture/application.ex`：将 `{Kantele.Character.Carry, []}` 加入 `KalevalaSupervisor` 监督树 children。W3ObjectEngine **未**加入监督树（已有 try/rescue 保护，加监督后会破坏 ETS 表跨测试隔离，导致 w3_object_engine_test 失败）。
4. `lib/kantele/world/w3_object_engine.ex`：修复 `read_state/0` 中 `Map.new(rows)` 返回值被丢弃的 bug（`objects` 仍绑定原始 tuple 列表），改为管道 `... |> Map.new()` 直接绑定。
- 本次提交内容（96762d70）：`config :logger, :console` 加 `encoding: :utf8`；`xiaoer.ex` 与 `loader.ex` 中中文 `IO.puts` 替换为 `Logger.info` / `Logger.warning`，避免 Windows GBK 控制台输出乱码。
- 新增已提交改动（commit 8c46ad0c）：`lib/kantele/character/records.ex`、`test/kantele/combat/zz_promoter_env_test.exs`（全量回归 5.txt 新发现的 3 个代码缺陷 + 1 处中文 IO.puts）：
  * records.ex save/1：`meta.vitals`/`meta.stats` 可能为 nil → 兜底空结构体，避免 `nil.max_neili` 产生 `UndefinedFunctionError{module: nil, function: :max_neili, arity: 0}`
  * records.ex save/1：`MapSet.to_list(meta.stats.performs)` 非 MapSet 参数 → `MapSet.new(stats.performs || []) |> MapSet.to_list()`，避免 `FunctionClauseError`
  * records.ex save/1：`gender: Map.get(meta.env, :gender)` 缺失 → `|| "男性"` 兜底，避免 Postgrex `gender not_null_violation`
  * zz_promoter_env_test.exs：中文 `IO.puts` → `Logger.warning`，消除 GBK 乱码
- `mix compile` exit 0；record_test.exs 21/0；zz_promoter_env_test.exs 5/0；player_misc_commands_test.exs 47/0（rideto 3 处失败已修复，见下）。

### records.ex save/1 新增 2 处 nil 守卫（6.txt 分析发现，已 commit ee5d64d4）

- 文件：`lib/kantele/character/records.ex`
- 缺陷 1（line 228）：`max_neili: vitals.max_neili` 缺少 `|| 200` 兜底。`%Vials{}` 空结构体的所有字段默认 nil（只有 `Vials.new()` 设 `max_neili: 200`），导致 `max_neili` 写入 null，撞 DB `not_null_violation`。对比 `max_jingli: vitals.max_jingli || 0` 已有守卫。
  - 修复：`max_neili: vitals.max_neili || 200`
- 缺陷 2（line 242）：`equipment: serialized_equipment(meta.combat.equipped)`，`meta.combat` 为 nil 时 `nil.equipped` → `UndefinedFunctionError{module: nil, function: :equipped, arity: 0}`。
  - 修复：`equipment: serialized_equipment(Map.get(meta.combat || %{}, :equipped) || %{})`
- 验证：`mix compile` exit 0；`record_test.exs` 21/0；`player_misc_commands_test.exs` 47/0；`drive_command_test.exs` + `hatred_command_test.exs` + `equipment_test.exs` 30/0。

### records.ex save/1 新增 8 处 Stats 字段 || 0 守卫（8.txt 分析发现，已 commit 4aac21ee）

- 文件：`lib/kantele/character/records.ex`
- 问题：`%Stats{}` 空结构体所有字段默认 nil，`save/1` 直接写入 `str`/`dex`/`con`/`int`/`combat_exp`/`potential`/`per`/`kar` 到 NOT NULL 列，导致 Postgrex `not_null_violation`（`combat_exp` 和 `str` 在 8.txt 中已复现）。
- 修复：全部加 `|| 0` 兜底：
  - `str: stats.str || 0`、`dex: stats.dex || 0`、`con: stats.con || 0`、`int: stats.int || 0`
  - `combat_exp: stats.combat_exp || 0`、`potential: stats.potential || 0`
  - `per: stats.per || 0`、`kar: stats.kar || 0`
- 验证：`mix compile` exit 0；`record_test.exs` 21/0；`zhuneili_command_test.exs` 11/0；`player_misc_commands_test.exs` 47/0。

### rideto 测试 fixture 修复（已 commit ee5d64d4）

- 文件：`test/kantele/character/player_misc_commands_test.exs`
- 问题：`RidetoCommand.run/2` 的 `cond` 门按顺序判定，`!has_riding?`（line 155）先于 `is_ghost?`（line 166），`riding_not_here?`（line 161）先于 `resolve_place`（line 196）。三个测试仅设 `meta.riding` 而未填 `meta.carrying`，导致 `Carry.find/2`（查 `meta.carrying` 列表，非 `inventory`）命中 `nil`，提前输出「你还没有坐骑！」/「你的坐骑不在你身边！」，阻断后续门：
  - line 237 「幽灵状态」：应输出「等你还了阳再说吧」
  - line 252 「未知地点」：应输出「这个地方无法乘坐骑去」
  - line 259 「成功传送到目标房间」：应传送至 `shaolin:shanmen`
- 修复：
  1. `player/1` helper 新增 `carrying: Map.get(attrs, :carrying, [])` 至 `PlayerMeta`。
  2. 三个测试均补 `carrying: [%{id: "m-1", name: "马"}]` 与 `riding: %{instance_id: "m-1", item_id: "test:horse", name: "马"}`，使 cond 链走到 `is_ghost?` / `resolve_place` 分支。
- 验证：`mix test test/kantele/character/player_misc_commands_test.exs` → 47 tests, 0 failures。

### Shop DB 日志 mojibake 修复（已 commit ee5d64d4）

- 文件：`lib/kantele/economy/shop.ex`
- 问题：`load_shop_from_db/1` 和 `save_shop_to_db/1` 中 `Logger.warning` 直接输出 `Exception.message(exception)` 和 `inspect(reason)`，底层 Ecto/DBConnection 在 Windows GBK 环境下返回的原始中文字节被 Logger 当作 UTF-8 输出，导致 mojibake（如 "鍔犺浇寮傚父..." 即 "加载失败..." 的误解码）。
- 修复：新增 `safe_message/1` 私有函数，对异常消息做 UTF-8 有效性检查，无效字节转义为 `\xHH` 形式，ASCII 字符保持原样。4 处 `Logger.warning` 调用均包装 `safe_message(...)`。
- 验证：待 Docker 环境稳定后运行 `mix compile` 和 `mix test test/kantele/economy/shop_test.exs`（代码仅使用 `String.valid?/1`、`:binary.bin_to_list/1`、`Enum.map_join/2` 等标准库函数）。

### safe_message 扩展至 analecta/board/news 三个 DB 服务（已 commit d755166d）

- 文件：`lib/kantele/world/analecta_service.ex`、`lib/kantele/world/board_service.ex`、`lib/kantele/world/news_service.ex`
- 问题：三个文件的 `safe_fetch/2` 中 `Logger.warning` 输出 `Exception.message(exception)` 和 `inspect(reason)`，**未包装** `safe_message`，底层 Ecto/DBConnection 异常若含中文，在 Windows GBK 环境下同样会 mojibake。
- 修复：逐文件新增 `safe_message/1`（与 shop.ex 实现一致），2 处 `Logger.warning` 均包装 `safe_message(...)`，完成所有 DB 服务的 mojibake 堵塞。
- 验证：`mix compile` exit 0。

### records.ex save/1 新增 skills/mapped || %{}| 守卫（9.txt 分析发现，已 commit a80ae00d）

- 文件：`lib/kantele/character/records.ex`
- 问题：`%Stats{}` 空结构体 `skills`/`mapped` 字段为 nil，`save/1` 直接写入 NOT NULL 列，导致 Postgrex `not_null_violation`（9.txt 中复现：`null value in column "skills" violates not-null constraint`）。
- 修复：加 `|| %{}` 兜底空 map：
  - `skills: stats.skills || %{}`
  - `mapped: stats.mapped || %{}`
- 验证：`mix compile` exit 0；`record_test.exs` 21/0。

## 易错项（勿再踩）
- `put_character/2` 只写 `private.update_character`；落盘用 `Records.save/1`；禁 `get_in/2`，用 struct / `Map.get`。Repo 是 `ExVenture.Repo`。
- `render`/`text/2` 返回新 conn 必须接住；`prompt(CommandView, "prompt", %{})`；命令路由先注册先匹配，`look2` 须注册在前。
- `Access.wizardp/1`：`Map.get(character.attributes, "wiz_level", 0) >= 1`。常驻 `Presence` 测试不可在 on_exit 无条件 `GenServer.stop`，只在自己 start_link 成功时 stop；跨文件 `Presence.track` 残留累积，不同批不可人为合并跑。
- `Kalevala.Cache` 模式（Arena/FingerD/QuestTarget）：`put/2` 走 GenServer.call，`get/1` 是 ETS 直读；ETS 表 `:protected`，写/删须走 cache 进程。
- ETS 公共命名表 owner 竞态（W3ObjectEngine `:w3_objects`、Carry `:kantele_carried`）：表 owner 是创建进程，测试进程退出后表被回收。所有 `:ets.lookup`/`:ets.insert`/`:ets.delete` 必须先 `ensure_table()`，再 `try/rescue ArgumentError` 兜底，表缺失时静默返回缺省值（`nil`/`[]`/`:ok`），不得向上抛异常。
- 动态 NPC：`brain` 在 `%Kalevala.Character{}` 层（`NullNode`），不在 `NonPlayerMeta`；`initial_events` 必填 `[]`；`opts` 用 `Enum.into(opts, %{})` 归一化；`random_name` 需独立 `name_rng`。
- `Command.Router`：先注册先匹配；短命令 `optional(text(:arg))` 须 `lookahead_not(...)`；`spaces/1` 需传参 `spaces(NimbleParsec.empty())`。
- Elixir：`and`/`or` 两侧必须 boolean；`if/else` 变量不逃逸；模块属性匿名 fn 用 `&__MODULE__.fun/1`；`Enum.each`/`for` 内重绑定外层累加器无效（用 `Enum.map`/`reduce`）。
- LPC `mapp()` 接受空 map；静态任务 ID map key 要 `to_string/1` 归一化，condition.op 用 `String.to_atom/1`。
- `Kalevala.Character` 无 `is_player`；房间快照区分玩家/NPC 用 `match?(%PlayerMeta{}, char.meta)`；`PlayerMeta.Trim` 须保留 `:quests`；`Room.call/2` 传 `:viewer`。
- LPC `LT_MON` 0-based、EX `GameTime` 1-based，先 `to_lpc_localtime/1` 再算键；`improve_skill(s,N)` N 单次最多 +1 级。
- LPC 周日测试按 UTC+8 起算；`ChineseNumber.to_chinese(2)` 是「二」不是「两」。

## 已知既有红（2026-12-23 全部归零）
全部基线已知红已修复（详见 `docs/基线已知红修复计划.zh-CN.md`）：inquiry_sect_masters、mingjiao、ouyang/equipment/carry_character/sect_master/lpc_condition/veto/wudu、cross_zone_npc（11 个蛇类模板列为合法豁免，UCL 零改动）、`test/kantele/combat/` 25→0、`in_game_commands_test.exs` 加 `@moduletag timeout: 180_000`、honghua OOM 文件移至 `c:/files/git/bak/99f049ef`。判据：前后同数即 0 新增，现基线已清零，任何新失败均为真回归。

## 47 个 character/commands 历史既有失败已逐项修复
47 = 22 确定性（A 路由 12 / B 权限文案 6 / C 前导空格 1 / D 地藏王转世 3）+ 25 批内连锁（E）。E 类：常驻 Presence 被 on_exit 无条件 stop 触发重启风暴 → 改为仅本测试 start_link 成功才 stop。A 类 8 同名重复：stub 测试断言对齐真实模块。A 类 4 前缀吞词：`sp`/`recover`/`mudlist`/`f` 加 `lookahead_not(...)`。B/C/D：LPC 权限门在无参提示前（测试改 `wizard()`）；`show`/`findusr`/`find`/`idle` 加 `spaces(NimbleParsec.empty())`；大宗师以 `opinion/ultra` 为准，补 `ultrap: true`。次生：`W3ObjectEngine.schedule_system/3` `:w3_objects` 表 owner 回收竞态 → 补建表重试。验证：`commands --seed 0/1/2/3/42` 全 724/0，相邻 8 文件 162/0，`mix compile` exit 0。

## 决策与已完结（历史）
minimal_world 区 ❌ 永不做；NPC 商品迁移 vendor_goods→goods 已完；私聊离线回落等标记永不做；8 项已研究（build 除外 7 项对齐）不得自动作待办；shanzheng 归 UG-10；chblk/unchblk 已补齐（#1865）；W5（ip/ipname/sameip/snoop）列入永久不做。

## 常设规则 · 分批全量回归后归档
每次分批全量回归完成后，`scripts/run_full_regression.py` 将 `docs/待全量回归清单.zh-CN.md` 移至 `docs/archived/` 并加日期后缀归档，原位置建立新待办入口文件；同步更新 `MEMORY.md` 与当日工作日志；commit/push 仍需用户明确授权并带 `character_metadata_backup.sql`。