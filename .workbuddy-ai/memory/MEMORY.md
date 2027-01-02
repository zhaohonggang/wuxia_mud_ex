# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；缺口须报告 + Task + `docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；定向测试必跑。commit/push 需明确授权且带 `character_metadata_backup.sql`、排除 `test_simple.ucl` 等 scratch。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8、LF-only。
- `.beam` 等构建产物移至 `c:\files\git\bak\<随机目录>`；禁 `rm -rf`/`del /F`/回收站。
- 语法真源：`docs/UCL语法参考.zh-CN.md`、`docs/Elixir语法参考.zh-CN.md`。

## 环境
- Docker 首选（Elixir 1.13.4 / OTP 25）。测试带 `unset DATABASE_URL; TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test; ERL_CRASH_DUMP_BYTES=0`。
- Windows 工具链 `win_toolchain.cmd`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`。

## 进度
- `.comments.txt` 清理：#3–#72 全完成（#70 death→`death_comments.md` 已清空，审查脚本验证 0 missing files、0 missing functions，Task #81 已完成；#71 beijing→`beijing_comments.md` 已清空；#72 city 4187 行→`city_comments.md` 已全部实现并清空，新增 City.Daxiao/City.Leitai/City.Underlt + DaxiaoGame 纯逻辑 + PigRules item_desc；#61 mingjiao 与 #62 xiakedao 已在 `421f2506` 提交推送，`.comments.txt` 均已清空）；#58 kaifeng.comments.txt 残余 151 行 / 33 UNHANDLED 全实现→`kaifeng_comments.md`（新增 hh_xiaozhu do_move RoomAction；catcher 捕快处理器已覆盖 zhanglong/zhaohu；`.comments.txt` 已清空）；#63 jingzhou.comments.txt 75 块/114 UNHANDLED 全实现→`jingzhou_comments.md`（新增 RoomAction 6 个：houyuan unlock、tiesuo jump、shikuang1/2 zha、luan2 move+look_bei；DingdianAccept 专属处理器；valid_leave 11 处 UCL+room.ex jingzhou_vetoes；`.comments.txt` 已清空）。
- Loader：77 UCL BAD=0；rooms=4410 zones=77 items=2190 chars=3438，0 unresolved。
- jingzhou 推送 `kalevala`：`99512831` + `2520d29b`；hengyang 已提交 `a74d55d7`。

## 下一步（进行中）

- 全量回归 §0.4 已于 2026-12-29 完成（提交 `d8f36bc0`，0 failures），待全量回归清单已归档至 `docs/archived/待全量回归清单-2026-12-29-archived.zh-CN.md`，原位置新建空清单作为下一次待办入口。如后续有新增改动需全量回归，按 `docs/待全量回归清单.zh-CN.md` 登记并等待用户授权。
- `.comments.txt` 清理：#3–#72 全完成，无残余。（Task #79 beijing、#80 city、#81 death 均已完成，审查脚本均显示 0 missing files、0 missing functions）
- Task #73 `non_recruit_gates_test`（`nil.deny_all`）：已修复并推送 `6d098d3b`。修复了 `shaolin.ucl` `random_items` 多行裸词 UCL 语法错误（改为单行引用串数组）和 `clone_lib.ucl` 一灯大师缺少 `apprentice = { deny_all = true }` 块。
- Task #74 `gumu_masterd_random_test`（flaky 随机测试）：已修复并推送 `6d098d3b`。修复了 `sect_master.ex` `masterd_maxed_text/1` 返回文案缺少尾部 `\n`，与 `cond` 块中其它错误文案保持一致。
- **Phase 5 测试重整完成（提交 `d93f2639`）**：按源码模块聚合测试，118 个源文件合并为 5 个核心文件，删除 118 个源测试文件。所有合并文件单独/组合运行均 0 failures（1409 tests 总计）。已登记至 `docs/待全量回归清单.zh-CN.md` 待用户授权全量回归。
- **`scripts/run_full_regression.py` 已升级（2026-12-31）**：扫描整个 `test/`（排除 `test_helper.exs`），按「加权行数(6000，含 `Loader.load()` 文件 ×3) + 文件数(40) + Loader 密度(≤4/批)」三预算分片，>=5000 行大文件独立成批；`combat` 与 `character/commands` 移出固定基础批次。`--verify-only` 验证 **74 批覆盖全部 1048 个 `.exs`**，无重复遗漏。
- **`test/kantele/world/room_actions_test.exs` 已按地区拆分**（2026-12-31）：12,921 行单文件拆分为 `test/kantele/world/room_actions/` 下的 41 个小文件（13 个地区子目录 + 18 个 shared 处理器类型文件）。原文件已 `git rm`。`knock_pull_test.exs` 6 个 failures 已修复（FakeRoom 经 `Loader.load()` 加载真实 UCL `action_config`）；`mix compile` 通过。
- **`test/kantele/world/npc_actions_test.exs` 已按 NPC 地区拆分**（2026-12-31）：5,157 行 / 30 模块拆分为 `test/kantele/world/npc_actions/` 下 31 个 `.exs`（19 个地区文件 + 3 个顶层共享 + 9 个 `shared/` 跨地区）。两个 `FakeRoom` 合并进 `hangzhou/kneel_test.exs` 和 `tulong/yitian_test.exs` 保持嵌套；原文件已 `git rm`，清理 5 个残留重复/截断文件。全部 LF-only，`mix compile --force` 通过、0 redefining warnings，`mix test test/kantele/world/npc_actions/` → 466 tests, 0 failures。
- **ETS 缓存 Loader.load()（提交 `4aa107d5`，已推送 `kalevala`）**：
  - `test/support/test_world.ex`：`Kantele.World.TestWorld.load()` 经 ETS 表 `:kantele_test_world` 缓存 world 数据，整个测试会话仅加载一次（~500 MB BEAM），避免多次 `Loader.load()` 导致 Docker 容器 OOM（exit 137）。
  - `test/test_helper.exs`：`ExUnit.start()` 前创建 `:kantele_test_world` ETS 表（`[:named_table, :public]`，OTP 25 不支持 `:read_concurrency`）。
  - 批量替换测试文件 `Loader.load()` → `Kantele.World.TestWorld.load()`（258 处，`loader_test.exs` 除外）；修复重复前缀 `Kantele.World.Kantele.World.TestWorld.load()`（73 处，57 个文件）。
  - `mix.exs`：临时移除 `test` 别名（Ecto URL 间歇不可用）；`db_available = false` 临时绕过。
  - 定向验证：`inquiry_sect_masters_test_3_part1.exs` 8/0、`lingxiao_teaching_test_part1/2/3` + `loader_test.exs` 27/0、`mix compile --warnings-as-errors` 通过、`mix format --check-formatted` 通过。
  - **待授权**：全量回归待用户明确指示，按 `docs/待全量回归清单.zh-CN.md` 执行（§0.4，不自行执行）。

## 开发坑（最新）
- Elixir 1.13.4 formatter 不接受 `test "name",` 换行 `do ... end`；用 `test "name" do`。
- `RoomActionDispatcher` 传给 handler 的 `params.verb` 是玩家输入词（如 `"serve"`），不是 `do_*`；`Room.get_state_by_id` 返回 nil，`or` 直接运算抛 `BadBooleanError`，须先 `truthy?`。
- `RoomActions.Helpers.instance_item/1` 只有 `item.id` 非 nil 时才用 `inst.item`，否则退回 `fetch(item_id)`。
- `bing` 重复 engage 被 Elias 合并为数组，`parse_engage/1` 丢弃整块；需合并为单条。
- `Kantele.Npc.EngageRule`（小写 Npc）与 `Kantele.NPC.*`（大写 NPC）命名不一致。
- `{:deny, ""}` 是「静默拒收」合法返回；NPC 侧 `CallOut` 不能直接改玩家内存，须用 `npc/init/effects` 等事件投递到玩家 pid。
- `Kalevala.World.Item` 的别名在 `meta.aliases`，不是 struct 字段。
- #61 坑：`Combat.busy?/1`/`fighting?/1` 只吃 `%Combat{}`；`ItemEats.eat/4` 第四参是角色 struct；`Room.snapshot/1` 要求房间进程 `private` 含 `characters`/`item_instances`；全局名是 `{Kalevala.World.Room, id}` 非 `Kantele`；`jmqjiguan` 步数存玩家 temp 而非房间 state；UCL 数组元素间须逗号。
- #62 坑：容器内 `MIX_ENV=dev`，跑测试须 `-e MIX_ENV=test -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test`；`MoveEvent.abort` 外参 `event` 是 `%Kalevala.Event{}`，更新 `:reason` 必须 `%{event | data: %{data | reason: ...}}`；`MoveView` 是 `Kantele.Character.MoveView`；`ConditionEvent.grant` 写 `conn.session["conditions"]`；`Item.matches?` 只读 `meta.aliases`（atom key）和 `name`。
- UCL 词法坑：Elias `Word` 含逗号不含空白，随机书池 `[a.id, b.id]` 逗号后空格会吞掉逗号导致 Kickoff 崩溃；必须写成 `[a.id,b.id]`（Loader 按 `String.split(choice, ",")` 拆候选）。`scripts/validate_ucl.py` 已加检测。
