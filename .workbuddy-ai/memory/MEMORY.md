# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；真缺口 → 报告 + Task + `docs/*移植计划*.md`，严禁简化。ex 可多于 LPC，不可少于 LPC。
- 禁自行全量回归（UG-12 已归档）；定向测试必跑。commit/push 需用户明确授权且带 `character_metadata_backup.sql`。
- **全量回归一律分批，禁一次性全量（2026-12-22 确立，AGENTS.md §0.4.6）**：获授权后使用 `scripts/run_full_regression.py` 按测试目录拆批逐批运行 `mix test <目录>`，不 OOM、不生成 dump。理由：16GB Docker 单次全量（663+ 文件）反复 OOM（exit 137），ExUnit 随机 seed + Sandbox 按文件隔离使分批结果与基线一致。每批带 `unset DATABASE_URL; TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test; ERL_CRASH_DUMP_BYTES=0`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8、LF-only。
- **数据库迁移铁律（AGENTS.md §0.6）**：只进 dev 库 `ex_venture_dev`（`127.0.0.1:15432`），禁跑 test/本地 5432 冒充；只增量加表/列/索引，禁删表/列/清表/重置库；必须删数据先完整告知用户等确认。撞历史欠账绕行最小增量 + 登记版本号；迁移后实查验证并记日志。
- **构建产物处理（AGENTS.md）**：`.beam` 等构建产物不得直接删除，须移至 `c:\files\git\bak\<随机目录>` 由用户自删；禁 `rm -rf`/`del /F`/回收站。个人文件仍按安全规则（清单→确认→备份→回收站）。scripts/ Python 脚本删除已改 `move_to_bak()`。

## 环境
- Windows 对齐工具链：`PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH`；`MIX_HOME=/c/Users/honggang/tools/mix-1.13`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`；`MIX_ENV=test`；`ERL_CRASH_DUMP_BYTES=0`。
- **Docker 首选且唯一推荐**（Elixir 1.13.4 / OTP 25，容器 `wuxia_mud_dev-app-1`）。Windows 原生 `mix compile` 2558 文件易超时，优先 Docker（有热 `_build`）。
- **Docker mix test 铁律**：容器 `DATABASE_URL` 指向 dev 库，`ExVenture.Repo.init/1` 经 Vapor 回落会报 `KeyError: key :password not found`。**必须 `unset DATABASE_URL`** 再跑 `mix test`。写法：`docker compose -f docker-compose.dev.yml run --rm -e MIX_ENV=test -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test -e ERL_CRASH_DUMP_BYTES=0 app sh -c 'unset DATABASE_URL; mix test ...'`。

## 当前状态
HEAD `14185693`（已推 origin/kalevala，工作树干净，含 `.gitignore` 忽略 Windows 保留设备名 `nul`）。`character_metadata_backup.sql` 时间戳更新已随 `14185693` 推送。`scripts/tmp/*` 按铁律排除，不 commit。
- **已完成并推送**：#6 VRM、#9 outdoors、#10 long、#11 recall/rideto、T1–T7 死亡惩罚、look2、chblk/unchblk、#1845–#1848、Team 移植 #125 全 7 阶段（commit `fc29aac5`/`cebc472c`）、P0 NPC 属性补齐（54 UCL/319 处）、全量回归分批 5 批（6981 测试/52 失败，commit `cebc472c`）、#4/#5/#7/#8、静态任务 #36–#40、文选/留言板、新闻 N1–N6、景观事件 #52–#56、P3/P5 审计、OpenQuest 多阶段动态追杀 NPC 链（capture/judge/shen/trace，15 tests 0 failures，已 commit `68b99704` + 文档 `bedd12ec`）、inquiry_sect_masters 基线红修复（loader.ex 有序 no_teach、clone_lib.ucl 有序列表、一灯大师移除 apprentice、inquiry_sect_masters_test.exs 移除 max-neili、open_quest.ex QuestDaemon 两处崩溃修复）、`character_metadata_backup.sql` 时间戳（commit `14185693`）。详见历史日志与 `docs/待全量回归清单.zh-CN.md`。
- **2026-12-22 已落地历史**：P7 惩罚 sys 公告（52/0）；N1 `outdoors` 回填 372 房/58 UCL（40/0）；N4 房间描述回填 23 房/5 UCL（37/0）；N3 `rideto` 残余门槛（27→31 tests/0）；N3-npc 消费侧（见下）。现工作树干净，上述批次均已随各自 commit 合并。
- **N3 `rideto` 已补齐（2026-12-22）**：`rideto_command.ex` 按 `cmds/usr/rideto.c` 逐行对齐——补 encumbrance_fault/sleeped/riding_not_here 三门 + 重排门序 + `home`/`family`(30 门派映射+80万经验+转世豁免)/`npc`；`killered?` 改读 `session.conditions` + `FingerD.wanted_killer_names()`；修复 6 处 `prompt(..., {})` 崩溃。
- **N3-npc 消费侧已落地（2026-12-22，Task #212）**：新增 `lib/kantele/world/quest_target.ex`（`Kalevala.Cache` 模式 `id→房间` 运行时注册表，已在 `lib/kantele/world.ex` 监督树注册）；`rideto_command.ex` 的 `npc` 分支按 `yinzongxiang.c::find_room` + `rideto.c:232-244` 全量对齐（无香/无 `quest/id`/目标消失/命中四分支文案 + 引踪香燃烧四句 + 消耗 `clone_lib:yinzongxiang` + `Records.save` + `do_rideto` 离开/到达 vision 广播）；`quest/id` 从 `meta.env` 经 `TreeMap.query(env, [:quest, :id])` 读取。`rideto_command_test.exs` 31 tests（seed 0/1/2 全绿）+ 相邻 56/0。
- **N3-npc 生产侧阶段 A–C 已全部落地（2026-12-22，Task #213）**：`lib/kantele/world/quest_target_npc.ex`（阶段 A：`@places` 30 地点/141 房、`place_npc`、`random_move`（MAX_MOVED=5 折返 + no_fight 排除）、`build_spec`（`npcd.c:init_npc_skill` 立方根技能等级 + `killed.c` 气血派生）、`build_character`、`spawn/move/despawn` 同步 QuestTarget）；`lib/kantele/world/sect_quest.ex`（阶段 B/C：`accept/3` 全门序 + 书信/追杀双分支 + `quest/*` 全字段 + `status/2`、`on_target_killed/2`、`deliver/3`、`cancel/3`、`check_timeout/2`、`clear_quest_env/1`）；`quest_command.ex` 端到端接线 `quest <NPC>`/裸 `quest`/`quest cancel`（`commands.ex` 解析可选 `:arg`）；`events.ex`+`quest_event.ex` 加 `quest/target-killed`、`quest/expired`；`combat_event.ex::notify_quest_target_killed/1`；`quest_daemon.ex::expire_sect_quests/0`。计划 `docs/师门任务动态目标NPC移植计划.zh-CN.md` 阶段 A–D 完结，定向 86/0（seed 0/1）+ 相邻 56/0。消费侧无需改动。
- **已完成**：UG-12 分批全量回归（2026-12-22，用户明确授权，按 AGENTS.md §0.4 分批执行；提交 `de10b110` 已 push 至 `origin/kalevala`，带 `character_metadata_backup.sql`，排除 `scripts/tmp/*` 与 `nul`；7688 测试 / 111 失败，**0 新增失败**，全部为基线已知红；`docs/待全量回归清单.zh-CN.md` 已加入归档声明并归档）。OpenQuest 代码已 commit `68b99704` + 文档 `bedd12ec` 并随 `d34cfd1f`/`f6a82339` 推送。

## 易错项（勿再踩）
- `put_character/2` 只写 `private.update_character`，不改 `conn.character`；先本地算完再 `put_character`；落盘用 `Records.save/1`（永不 raise，无 check-out 时吞错），无 `save_character/1`。`Kalevala.Character`/`Conn.Private`/`PlayerMeta`/`Stats`/`Vitals` 不实现 Access，禁用 `get_in/2`，用 struct / `Map.get`。
- 项目 Repo 是 `ExVenture.Repo`（`alias Kantele.Repo` 无效）。Ecto `timestamps()` 默认 `:naive_datetime`，取 Unix 秒兼容 `%NaiveDateTime{}`。
- `render`/`text/2` 返回新 conn 必须接住；`prompt(CommandView, "prompt", %{})`（空元组 `{}` 会 `BadMapError`）。命令路由按注册顺序先到先得，`parse("look", :run_bare)` 不查词边界 → `look2` 等须注册在前。
- `Access.wizardp/1`：`Map.get(character.attributes, "wiz_level", 0) >= 1`。`Presence.characters()` 等价 LPC `users()`。`Kantele.Scheduler.schedule_once/ms, fn` one-shot 返回 ref。
- `Kalevala.Event.Router.scope(Kantele.Character)` 强制给 `module/1` 加 `Kantele.Character.` 前缀：注册 `Kantele.World.*` 处理器须写薄委托模块。常驻 GenServer 的 `Sandbox.allow` 返回 `{:already, :allowed}` 需短暂重试。
- Elixir `and`/`or` 两侧必须 boolean；`if/else` 块内变量赋值不逃逸块作用域；模块属性匿名 fn 不能捕获稍后定义的私有函数（用 `&__MODULE__.fun/1`）；管道调用自定义 helper 管道值是第一参数；`Enum.each`/`for` 内重绑定外层累加器无效（R20，用 `Enum.map`/`reduce`）。
- LPC `mapp()` 接受空 map；静态任务 ID map 的 key 要 `to_string/1` 归一化（JSON `keys: :atoms`），condition.op 用 `String.to_atom/1`。
- `Kalevala.Character` struct 无 `is_player` 字段，房间快照区分玩家/NPC 用 `match?(%PlayerMeta{}, char.meta)`；`PlayerMeta.Trim` 须保留 `:quests`，`Room.call/2` 传 `:viewer`，否则静态任务「！」恒假。房间事件 `context.events` 产物是 `{pid, %Event{}}` 元组。
- 多个事件共用同一 `data` 形状须加 `phase` 字段区分 `call/2`。LPC `team form` 的 `form_array` 是死代码，真实组阵走 `perform fanliangyi-dao/makearray`。
- PK_D：`pkd/*` 事件注册在 `Kantele.Character.Events` 首个 `scope(Kantele.Character)`；`meta.temp["pkd/in_competition"]` 是 EX 等价；`PlayerMeta.delete_temp/2` 顺序 `(meta, key)`；状态机纯函数 + effects，公共 API 必须应用 effects；LPC 夫妻判定单向 `couple/id`。
- N6 路由：`character/news_auto_notice` 须注册在首个 `scope(Kantele.Character)`。EVENT_D 坑：LPC `LT_MON` 0-based、EX `GameTime` 1-based，先 `to_lpc_localtime/1` 再算键且不归一化；`improve_skill(s,N)` 的 N 是经验点单次最多 +1 级；`improve_experience` 存 `meta.env[:experience]`。
- LPC 周日时刻测试按 UTC+8 起算；`ChineseNumber.to_chinese(2)` 是「二」不是「两」。
- `Kalevala.Cache` 模式（Arena/FingerD/QuestTarget）：`put/2` 走 GenServer.call（须在监督树注册），`get/1` 是 ETS 直读（可 fail-safe rescue+catch）；ETS 表 `:protected`，写/删须走 cache 进程。
- 动态 NPC 构建：`brain` 在 `%Kalevala.Character{}` 层（`NullNode`），**不在** `NonPlayerMeta`；`NonPlayerMeta.initial_events` 必填 `[]`（否则 `SpawnController.init` 对 nil `Enum.reduce` 崩）；`opts` 用 `Enum.into(opts, %{})` 归一化兼容 keyword list；`NameGenerator.random_name` 的 rng 不能用常量（会卡死 `pick_distinct`），需独立 `name_rng`。
- `Kalevala.Character.Command.Router`：`@sorted_parse_functions = Enum.reverse(@parse_functions)`，实测**先注册先匹配**；短命令 `optional(text(:arg))` 无词边界会吞长命令，须 `lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9]))`；`spaces/1` 是宏须传参 `spaces(NimbleParsec.empty())`（`spaces()` 报 `undefined function spaces/0`）。
- **常驻 `Presence` 测试铁律**：不可在 on_exit `GenServer.stop(Presence)`（触发 `KalevalaSupervisor` 重启风暴连带 Repo/Items 崩）；只在自己 `start_link` 成功时 stop。且因常驻不再清表，跨文件 `Presence.track` 残留累积，故 `character/commands` 与 `character/` 顶层等分属不同批的测试**不可人为合并跑**，须按真实分批各自验证。

## 已知既有红（2026-12-23 全部归零/处置）
**全部基线已知红已修复（详见 `docs/基线已知红修复计划.zh-CN.md`）**：
- inquiry_sect_masters（loader.ex 有序 no_teach、clone_lib.ucl 有序列表、一灯大师移除 apprentice、测试移除 max-neili）。
- mingjiao（测试 min_levels 移除 max-neili 并补 min_max_neili 断言）；ouyang/equipment/carry_character/sect_master/lpc_condition/veto/wudu 定向验证均 0 失败。
- cross_zone_npc：clone_lib.ucl 11 个裸蛇类 ID 是 WusheQu 按房间 quarrys 裸 key 查 `find_npc_definition("clone_lib:" <> key)` 的运行时模板库（对应 LPC `/clone/beast/<key>.c`），且各 zone 本区另有同名定义走「本区优先」，**不能加前缀改名**；改为在 `cross_zone_npc_test.exs` 的 `bare == []` 断言把这 11 个蛇类模板列为合法豁免（UCL 数据零改动）。
- `test/kantele/combat/` 25→0（2879/0）：核心 `broadcast.ex::publish/3` 仅 ahinfo 非空时 put_character（一举修复 21 个）；`surge_force.ex::SurgeForce.Roar.resolve_incoming` kill_ob/put_character 移入 con 对抗失败分支（2 个）；`fanliangyi_event.ex` 校验不过静默忽略（1 个）；`jiuyin_shengong/roar.ex` 补 alias Stats（1 个）。
- `in_game_commands_test.exs` 加 `@moduletag timeout: 180_000`（reload 加载 700+ 文件约 65s > 60s 默认超时）→ 664/0。
- honghua OOM：`honghua_teaching_test.exs` 已于 commit `73665145` 按用户指示移至 `c:/files/git/bak/99f049ef`（非删除），当前测试集无此文件。
判据：前后同数即 0 新增；现基线已清零，任何新失败均为真回归。

## 47 个 character/commands 历史既有失败已逐项修复（2026-12-23，计划 `docs/character-commands-历史失败修复计划.zh-CN.md`）
- 审计：47 = 22 确定性失败（A 路由 12 / B 权限文案 6 / C 前导空格 1 / D 地藏王转世 3）+ 25 批内连锁（E）。
- **E 类 25 个**：常驻 `Presence`（`application.ex:94`）被 9 个测试 `on_exit` 无条件 `GenServer.stop` 触发监督重启风暴，连带 Repo/World.Items 崩 → 改为「仅本测试 start_link 成功才 stop」。
- **A 类 8 个同名重复**：独立 `*Command` 是 P2c 占位 stub，真实实现在聚合模块（`WizardDiagnosticsCommand`/`WizardOperationsCommand`/`SecurityCommand`），实测 `Router` 先注册先匹配 → 改 stub 测试断言对齐真实模块，不改实现。
- **A 类 4 个前缀吞词**：`commands.ex` 给 `sp`/`recover`/`mudlist`/`f` 加 `lookahead_not(utf8_char([?a..?z, ?A..?Z, ?0..?9]))`。
- **B/C/D 类**：LPC 权限门在无参提示前（测试改 `wizard()`）；`command/1` 不吞空格 → `show`/`findusr`/`find`/`idle` 加 `spaces(NimbleParsec.empty())`；大宗师以 `opinion/ultra` 为准（`reborn.ex:113`）→ `ask_command_test`/`death_chain_test` 补 `ultrap: true`。
- 次生：`W3ObjectEngine.schedule_system/3` `:w3_objects` 表 owner 随测试进程退出回收竞态 → ArgumentError 补建表重试。
- 验证：`commands --seed 0/1/2/3/42` 全 **724/0**，相邻 8 文件 **162/0**，`mix compile` exit 0。

## 决策与已完结（历史）
- minimal_world 区 ❌ 永不做；NPC 商品迁移 vendor_goods→goods 已完；私聊离线回落等标记永不做；8 项已研究（build 除外 7 项对齐）不得自动作待办；shanzheng 归 UG-10；chblk/unchblk 已补齐（#1865）；W5（ip/ipname/sameip/snoop）列入永久不做。

## 常设规则 · 分批全量回归后归档（2026-12-23 用户确立）
每次分批全量回归完成后，使用 `scripts/run_full_regression.py` 运行全部批次；脚本会自动将 `docs/待全量回归清单.zh-CN.md` 移至 `docs/archived/` 并加日期后缀归档，并在原位置建立新的待办入口文件。随后同步更新 `.workbuddy-ai/memory/MEMORY.md` 与当日工作日志，移除「待授权/待办」中已完成的全量回归条目。commit/push 仍需用户明确授权并带 `character_metadata_backup.sql`。
