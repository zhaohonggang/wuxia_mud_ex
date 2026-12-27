# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；缺口须报告 + Task + `docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；定向测试必跑。commit/push 需明确授权且带 `character_metadata_backup.sql`、排除 `test_simple.ucl`。
- 获授权全量回归用 `scripts/run_full_regression.py` 分批跑，每批 `unset DATABASE_URL; TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test; ERL_CRASH_DUMP_BYTES=0`；跑完归档清单并同步记忆。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8、LF-only。
- 数据库迁移只进 dev 库 `ex_venture_dev`（`127.0.0.1:15432`），增量加表/列/索引，禁删数据；必须删数据先告知确认；迁移后实查记日志。
- `.beam` 等构建产物移至 `c:\files\git\bak\<随机目录>`；禁 `rm -rf`/`del /F`/回收站。

## 环境
- Docker 首选（Elixir 1.13.4 / OTP 25）。测试：`docker compose -f docker-compose.dev.yml run --rm -e MIX_ENV=test -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test -e ERL_CRASH_DUMP_BYTES=0 -e DATABASE_URL= app sh -c 'unset DATABASE_URL; mix test ...'`。
- Windows 对齐工具链 `win_toolchain.cmd`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`。

## 进度
- `.comments.txt` 已完成 51 个；明细见 `docs/comments/comments_cleanup_plan.zh-CN.md`，逐区记录见 `docs/comments/*_comments.md`。下一：#52 `baituo.comments.txt`（821 行）。
- #50 `heimuya.comments.txt`（796 行，已推送，含 `character_metadata_backup.sql`，排除 `test_simple.ucl`）：新增 `shanya1.valid_leave`（`data/world/heimuya.ucl`）、`shanya3.do_float/do_enter`、`up1.do_float`（`lib/kantele/world/room_actions/heimuya/shanya3/` + `up1/`）、`up4.do_insert`（`vehicle_trigger.ex` + `room_action_handlers.ex`）。`mix compile` exit 0，`validate_ucl.py` 通过，`.comments.txt` 已清空。
- #51 `tiezhang.comments.txt`（813 行，42 块）：新增 `trap/tiezhang_thorns.ex`、`trap/tiezhang_guards.ex`、`item_actions/tiezhang_{haigu,shanshui_jiao,wumu_yishu_du,ycj_jian,zhangpu_du}.ex`、`room_actions/tiezhang/{hhyuan_3/cross,lgfang/cha,mzfeng/caiqi,shishi/qian}.ex`；`room_item_init.ex` 补密室瀑布冲出 + haigu1/haigu2 容器装填；`npc_init.ex` 补 dizi/dizi1；`trap.ex` 新增 tiezhang trap 识别 + `dispatch/3` 按 `direction` 过滤（`nil`/`*`/`~` 放行）；`helpers.ex` 公开 `current/1` 并加 `broadcast_except/3`；`data/world/tiezhang.ucl` 物品 actions 列表化、guangchang/shanmen valid_leave、paizi 清理。`.comments.txt` 已清空；`tiezhang_comments_test.exs` 11 tests 0 failures；`validate_ucl.py` 通过。
- 最近提交 `5e815fe6`（#44–#46：wuguan/wudang/lingxiao，已推送，含 `character_metadata_backup.sql`，排除 `test_simple.ucl`，scratch 文件未提交）；`#47 chengdu` 已落地（新增 `kedian2` valid_leave `dir == "out"`，`.comments.txt` 已清空，`mix compile` exit 0，`validate_ucl.py` 通过，待与本批次一并提交）；#43 `xiangyang` 定向测试待补。
- Loader：77 UCL BAD=0；`Loader.load()` rooms=4410 zones=77 items=2190 chars=3438，0 unresolved（#41 增 `clone_lib:kuihua3`）。
- 定向/更广回归：#38 8/0、172/0；#39 9/0、181/0；#40 11/0、241/0；#41 9/0、331/0；#42 12/0（定向，更广回归待跑）（分批防 OOM）。
- 陈旧断言：`register_comments_test.exs:128` 精确列表过期（回归剔除）。全量回归按 §0.4 未自行运行；`kickoff_test.exs`/`trap_*_runtime_test.exs` Docker OOM。

## 开发坑（语法真源见 docs/*语法参考.zh-CN.md）
- **UCL/Elias**：数组逗号无尾随；`"`/`'` 皆定界符，condition 禁混引号，复杂条件走 trap 函数；`validate_ucl.py` 禁裸 `$N`（写 `{npc}`）、禁行首 `} }`（内联 map 收尾 `] } },`）；`full_text` 不写 `\\n`；`room_exits` 禁放 `actions`；`parse_recognize` 用 `allowed_skills`。**Elias 无法 lex 双引号字符串内紧跟数字的逗号（如 `present('zhang songxi', environment(me))`），`loader.ex` `preprocess_ucl/1` 在 `Elias.parse()` 前将字符串内逗号置换为 U+E001 占位符，解析后 `restore_commas_in_strings/1` 还原；三处调用点（`load_data_file`/`load_verbs`/`load_help_file`）均已加预处理。**
- **Elixir 1.13**：无 `elsif`；`not` 仅严格布尔（用 `!`）；`Map.get/2`；`Enum.each/for` 内重绑定外层累加器无效；`mix compile --force` 触发 2666 文件全量重编（勿用）。
- **Loader/数据**：NPC 按 `name` 找（id 非 `zone:key`）；常驻 NPC 运行时 hash id，`NpcGreeting` 需 `alias_handler`；`Loader.load()` 不灌 `Items` ETS，测试须 `Items.put/2`；物品 id `zone:key`；struct 用 `Map.get/2`；`greetings`/`init`/`guarder`/`deny_vision` 在 `c.meta`；房间 state key 须字符串；`world.rooms[].exits` 为 `[%Exit{}]`；`Room.update_item/3` 第三参 binary 实例 id；`KItem.is_currency?` 读 `meta["is_money"]`、`currency_amount` 读 `meta["amount"]`；自定义 accept/inquiry 同步白名单与 `give_event`；`Item.Meta` 已含食物/液体/布丁等扩展字段；`find_character_for_room/3` 支持跨区兜底。
- **运行期**：`put_character/2` 仅写 `private.update_character`，链式须接 `current(conn)`（含 `RoomItemInit.on_enter` 等入口也须读 `current(conn)` 而非 `conn.character`）；LPC `me->query_dex()` 用 `Stats.dex/2`，`Stats.skill/2` 查的是技能表；落盘 `Records.save/1`；`render/text/2` 返回新 conn 须接住；`check_traps/4` 注入 `context.characters`；延时 `call_out` 用 `:timer.apply_after/4` + `%Event{topic: "trap/effect"}`；`TrapEvent` 含 `{:force_move_if_in, expected, dest, text}`；`Room.tell_room/2` 适合 NPC 侧广播；`Kantele.Feature.Damage.die/1`；`PlayerMeta.get_temp` 读 `meta.temp`；`RoomLeaveHandlers` 支持 `"*"` 通配方向；单测假房间用 `Agent` + `:global.register_name({Kalevala.World.Room, room_id}, pid)`（返回 `:yes`），物品实例用 `Kalevala.World.Item.Instance`。
