# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；真缺口 → 报告 + Task + `docs/*移植计划*.md`，严禁简化。ex 可多于 LPC，不可少于 LPC。
- 禁自行全量回归（UG-12 已归档）；定向测试必跑。commit/push 需用户明确授权且带 `character_metadata_backup.sql`。
- **全量回归一律分批，禁一次性全量（2026-12-22 用户确立，AGENTS.md §0.4 第 6 条）**：获授权后按测试目录拆批逐批跑 `mix test <目录>`，保证整轮顺利跑完不 OOM、不生成 dump。理由：16GB Docker 下单次全量（663+ 文件）反复 OOM（exit 137），一次性全量不可行且无实证收益（ExUnit 随机 seed + Sandbox 按文件隔离）。以后不再做一次性全量，每次全量回归都分批进行。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8。
- **数据库迁移铁律（AGENTS.md §0.6，2026-12-15 用户确立）**：一切迁移只进 dev 库 `ex_venture_dev`（`127.0.0.1:15432`），禁跑 test/本地 5432 库冒充；只增量加表/加列/加索引，**禁删表/删列/清表/重置库**；必须删数据先完整告知用户（原因/范围/回滚）等确认。撞历史欠账（如 schema_migrations 记录缺失致 duplicate_column）绕行最小增量（等价 SQL 仅补缺失项 + 登记版本号）；迁移后实查验证并记当日日志。
- **构建产物处理（2026-12-15 用户确立，2026-12-16 用户变更）**：处理 `.beam` 等构建产物（`_build*/**/*.beam`、编译中间产物）**不得直接删除**，必须移动到 `c:\files\git\bak` 下的随机目录，由用户稍后自行删除；禁直接 `rm -rf`/`del /F`，禁进回收站、禁软删/备份恢复；构建产物随时可重编译。仅限构建产物，个人文件仍按安全规则（清单→确认→备份→回收站）。详见 AGENTS.md「构建产物处理规则」。

## 环境
PATH=/c/Users/honggang/tools/erl-25.3.2.6/bin:/c/Users/honggang/tools/elixir-1.13.4-otp25/bin:$PATH；MIX_HOME=/c/Users/honggang/tools/mix-1.13；MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13；ERL_LIBS=$MIX_BUILD_PATH/lib；MIX_ENV=test；ERL_CRASH_DUMP_BYTES=0。
- **Docker mix test 铁律**：容器环境中 `DATABASE_URL` 指向 dev 库（`ex_venture_dev`），`ExVenture.Repo.init/1` 经 `Config.database()`/Vapor 会把 `DATABASE_URL` 作为 url 回落，导致 `mix test` 报 `KeyError: key :password not found` 并连测试库失败。**必须 `unset DATABASE_URL` 后再跑 `mix test`**，否则 fresh 编译的测试文件全数连库失败；已缓存的文件偶能跑通但不可依赖。
  正确写法：`docker compose run --rm -e MIX_ENV=test -e TEST_DATABASE_URL=... app sh -c 'unset DATABASE_URL; mix test ...'`。

## 当前状态
HEAD `cebc472c`（已推 origin/kalevala）。工作树另有 `scripts/tmp/*` 未提交（日志/备份/ scratch 脚本，不入仓库，未授权不 commit）。

**已完成并推送**：#6 VRM、`#9 outdoors`、`#10 long`、`#11 recall/rideto`、T1–T7 死亡惩罚/生死玄关、look2、chblk/unchblk、#1845 年龄成长、#1846 potential_limit、#1847 农历历法、#1848 naobaijin。

**Team 移植（Task #125，已全部 commit/push）**：阶段 1 with/talk/dismiss（26 tests）+ 阶段 2 team kill + 阶段 3 team swear 双向确认（65 tests 合计，seed 0/1/2）+ 阶段 4 team form 审计与测试（71 tests 合计，seed 0/1/2）+ 阶段 5 PK_D 定时开赛/报名/淘汰/奖励（Phase 5 定向 46 tests / 0 failures，seed 0/1/2；相邻 84 tests / 0 failures）+ 阶段 6 fight 讨教双向确认 + accept_fight + qi 检查（30 tests / 0 failures，新增自攻击检查）+ 阶段 7 league kill 同盟协同攻击（2026-12-16 完成，11 tests，seed 0/1/2 全绿；命令层 do_kill/3 全量门控 + NpcAttack.kill_ob 协同开战）。已 push commit `fc29aac5` + `cebc472c`。

**本轮新完成**：#4 T2/T3/T4/T5/T6、#5 S1–S7（店铺 51 tests）、#7 record（39 tests）、#8 W1–W4（11+10+5 命令 + Mix VFS/status 替代，31/22/19/25 tests）、#8 W5（ip/ipname/sameip/snoop 列入永久不做）、静态任务 #36–#40（11 条；静态+look 39 tests / 相邻 148+76 tests）、文选与留言板 W1–W4（32 tests，相邻 bboard/board/look 102 + loader 67）、新闻系统 N1–N5（16 tests；三套合计 48）、新闻 N6 auto_notice（20 tests / 0 failures，seed 0/1/2；`Events` 首 scope 路由已实测）、景观事件 EVENT_D #52–#56（25 tests / 0 failures，seed 0/1/2；相邻 45 tests / 0 failures）。T4 补齐 21 个惩罚者 + 1 捕快 UCL；T5 捕快全链 + 12 tests；T6 family_punish + 11 tests。详见 `.workbuddy-ai/memory/2026-12-14.md`。

**待办**：
- #4 T1–T7、#5、#7、#8、静态任务 #36–#40、文选/留言板 #42–#45、新闻 N1–N6 #46–#51、景观事件 #52–#56 均已完结；W5 四项已列入永久不做清单，不再跟踪。
- P3 门派系统审计已完成（2026-12-17）：164/164 NPC 匹配，0 缺失，74 差异（jiali 56 / shen_type 19 为系统性，随 P0 处理；其余随机表达式/个别技能需人工审查）；报告 `docs/lpc-ex-门派系统审计差异报告.zh-CN.md`；差异已列入 `docs/lpc-ex-已决定差异-永久不做清单.zh-CN.md`（标注“现在不做”）。
- P5 经济/商店系统审计已完成（2026-12-18）：LPC vendor.c/banker.c/dealer.c/shopd.c/moneyd.c 全部核心功能在 EX 中均有对应，0 缺口；差异仅为有意设计差异（货币形态/找零逻辑/店主判定/店铺 balance），不影响等价性；报告 `docs/lpc-ex-经济商店系统审计差异报告.zh-CN.md`。
- **P0 NPC 基础属性系统性补齐已完成（2026-12-18）**：54 个 UCL 文件，319 处修改（209 jiali + 110 shen_type，276 个 NPC），`scripts/tmp/p0_fix_apply.py` 执行无误，`validate_ucl.py` 全部通过，`mix compile` + 54 个相关测试 0 失败。备份在 `c:/files/git/bak/` 下各 uuid 目录。修复了两处脚本 Bug：(1) `newline=''` 防 CRLF 污染；(2) `\bcharacters` 词边界避免 `room_characters` 误匹配。
- **P7 惩罚系统 sys 频道公告已补齐（2026-12-22）**：`lib/kantele/world/punish_daemon.ex` `init/1` 发 "执法精灵已经启动。"（对应 LPC `punishd.c::create`），`do_scan/1` 未跳过分支发 "各大门派扫描所有在线玩家。"（对应 LPC `punishd.c::monitor`）。52 tests 0 失败，`mix format` 通过。严格按 LPC 单阶段，多阶段扩展已写入设计文档供日后。
- N6 路由坑：`character/news_auto_notice` 必须注册在玩家 `Kantele.Character.Events` 的首个 `scope(Kantele.Character)`，注册到后续 `NonPlayerEvents` scope 会导致 `Events.call/2` 查不到。
- EVENT_D 坑：LPC `LT_MON` 是 0-based，EX `GameTime` 是 1-based；先把 EX 时间 `to_lpc_localtime/1` 再算键，且**不归一化**月份/日期。LPC `improve_skill(s,N)` 的 N 是经验点、单次最多 +1 级，不可当 N 级发。LPC `improve_experience` 与 potential 是两条曲线，EX 存 `meta.env[:experience]`，转世清档已补键。
- commit + push 需用户明确授权，并带 `character_metadata_backup.sql`。

**2026-12-17 新增**：scripts/ 6 个 Python 脚本的直接删除（os.remove / shutil.rmtree / os.unlink）已全部改为 `move_to_bak()`，移至 `c:/files/git/bak/<随机目录>`；同步更新 `AGENTS.md` 构建产物处理规则、MEMORY.md 铁律#8、2026-12-16.md 工作日志。已 push commit `fc29aac5`。

**2026-12-17 新增**：全量回归已完成（分 5 批执行，16GB Docker 内存，无 OOM，无 dump 文件）。共 6981 测试 / 52 失败，其中 `test/kantele/combat/` 25 个为基线已知红，其余 27 个需与基线对照确认。结果已记入 `docs/待全量回归清单.zh-CN.md`，已 push commit `cebc472c`。
1. 年龄成长：`mud_age`/`age` 不累积 → 已落地（#1845）。
2. `potential_limit`：EX +100 vs LPC `+int*100+20000` → 已落地（#1846）。
3. 农历历法：`to_lunar` 未建模 → 已落地（#1847）。
4. `naobaijin`：UCL 无定义 → 已落地（#1848）。

## 易错项（勿再踩）
- `put_character/2` 只写 `private.update_character`，**不改 `conn.character`**；先本地算完再 `put_character`。
- 项目 Repo 模块是 `ExVenture.Repo`；历史代码里的 `alias Kantele.Repo` 是无效别名（analecta_service/board_service 已修）。
- Ecto schema `timestamps()` 默认 `:naive_datetime`；取 Unix 秒要兼容 `%NaiveDateTime{}`（`AnalectaService.add_time/1`）。
- 测试中给常驻 GenServer 做 `Sandbox.allow`：上一个测试进程退出后 manager 处理 `:DOWN` 有竞态，返回 `{:already, :allowed}` 时需短暂重试，否则服务会拿到已失效连接报 `OwnershipError`。
- LPC `add_time = time()` 为秒级：同秒加入的多篇文选共享 add_time，`new` 未读过滤按 `add_time > last_read`（测试用固定 `inserted_at` 区分先后）。
- `if/else` 块内变量赋值不逃逸块作用域；要 `env = if … do … else … end` 赋回外层变量。
- `render`/`text/2` 返回新 conn，必须 `conn = render(conn, …)` 接住，否则输出丢。
- 命令路由按注册顺序先到先得；`parse("look", :run_bare)` 不查词边界 → 同前缀命令（如 `look2`）必须注册在前面。
- `Access.wizardp/1`：`Map.get(character.attributes, "wiz_level", 0) >= 1`。
- `Presence.characters()`：在线角色列表，等价 LPC `users()`。
- `Kantele.Scheduler.schedule_once/ms, fn`：one-shot timer，返回 ref。
- `Kalevala.Event.Router.scope(Kantele.Character)` 会给 `module/1` 强制加 `Kantele.Character.` 前缀：要注册 `Kantele.World.*` 下的事件处理器必须写薄委托模块（如 `catcher_scan_event.ex`）。
- Elixir `and`/`or` 两侧必须是 boolean；map 快照要做 `is_map(x)` 判断，不能裸写 `x and …`。
- 模块属性里的匿名 fn 不能捕获稍后定义的私有函数；用 `&__MODULE__.fun/1` 远程捕获。
- 管道调用自定义 helper 时，管道值始终是第一个参数；`put_times(map, value, original)` 的顺序必须匹配。
- 静态任务与开放任务是两套系统：开放任务 `QuestDaemon` 用裸击杀键；静态 `data/static_quests.json` 用 LPC 文件 ID 和完整 `zone:key` NPC 映射；`register_kill_any/2` 两种都登记但每个任务只 +1。
- `put_character/2` 后落盘要调用 `Records.save/1`，没有 `save_character/1`；`Kalevala.Character`/`Conn.Private` 不实现 Access，要用 struct / `Map.get` 直接访问。
- JSON decode `keys: :atoms` 会把 ID map 的 key 变成 atom；静态任务 ID map 的 key 要 `to_string/1` 归一化，condition.op 要 `String.to_atom/1`。
- LPC `mapp()` 接受空 map，`postCondition` 的 map 判定不能要求 `map_size > 0`。
- 房间 `look` 拿到的 viewer 是 trim 后快照；`PlayerMeta.Trim` 必须保留 `:quests`，`Room.call/2` 要传 `:viewer`，否则静态任务「！」标记恒假。
- `Kalevala.Character` struct **无 `is_player` 字段**；房间快照区分玩家/NPC 用 `match?(%PlayerMeta{}, char.meta)`（trim 保留 struct），勿用 `is_player`。
- 房间事件 `context.events` 产物是 `{pid, %Event{}}` 元组（非裸 `%Event{}`），断言/取 topic 要模式匹配元组。
- 多个事件共用同一 `data` 形状（如 team_swear 的 start/finalize 都用 `%{name, members}`）时，务必加 `phase` 字段区分 `call/2` 子句，否则后一个事件误入前一个分支。
- LPC `team form` 调用的 `form_array` 是死代码（`fanliangyi-dao.c:68-201` 注释 + `makearray.c:12` 注释），真实组阵走 `perform fanliangyi-dao/makearray`（EX 已移植）；EX `team form` 成功分支设 formation + 广播为有意扩展，不是缺口。
- PK_D：`pkd/*` 事件必须注册在 `Kantele.Character.Events` 首个 `scope(Kantele.Character)`；`meta.temp["pkd/in_competition"]` 是 LPC override 的 EX 等价；`PlayerMeta.delete_temp/2` 顺序 `(meta, key)`。
- PK_D 状态机是纯函数 + effects，公共 API 必须应用返回的 effects（`auto_check` reduce 要接回 `eff`；`check_out` 还要执行并落盘 `resolve_finish`）；LPC 夫妻判定是单向 `couple/id`，勿改双向。
- `PlayerMeta`/`Stats`/`Vitals` 不实现 Access，禁用 `get_in/2`；`NonPlayerMeta` 调 PlayerMeta 函数前必须 `match?(%PlayerMeta{}, meta)`。
- LPC 周日时刻测试按 UTC+8 起算：Local 周日 00:00 = UTC 周六 16:00；`ChineseNumber.to_chinese(2)` 是「二」不是「两」。

## 已知既有红（不计新增失败）
equipment 6 / carry_character 5 / inquiry_sect_masters 15–19 / honghua OOM / sect_master 2 / cross_zone_npc 1 / mingjiao 1 / lpc_condition 1 / ouyang 1 / veto 2 / wudu 1；`test/kantele/combat/` 基线 25 failures/2845 tests。判据：前后同数即 0 新增。

## 决策与已完结（历史）
- minimal_world 区 ❌ 永不做；NPC 商品迁移 vendor_goods→goods 已完。
- 私聊离线回落等标记永不做；8 项已研究（build 除外 7 项对齐），不得自动作待办；shanzheng 归 UG-10。
- chblk/unchblk 已按 LPC 全量补齐（#1865）。