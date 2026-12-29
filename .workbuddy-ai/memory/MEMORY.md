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
- `.comments.txt` 清理：#3–#69 全完成（#70 death.comments.txt 3335 行：6 物品 handler + 8 房间 handler，`death_comments.md` 已写入，`.comments.txt` 已清空）；#71 beijing.comments.txt 3634 行→`beijing_comments.md` 已完成（BeijingDan ItemEats + 3 RoomAction handler + kediandayuan do_thrust handler + 12 valid_leave 门禁 + 2 guarded_exit）；`a74d55d7` 含 #58–#65 的 dali/kaifeng/jingzhou/hengyang；#72 city.comments.txt 4187 行→`city_comments.md` 已全部实现并清空（130+ UNHANDLED 块，新增 City.Daxiao/City.Leitai/City.Underlt + DaxiaoGame 纯逻辑 + PigRules item_desc；UCL 补齐 pig_rules kind；`.comments.txt` 已清空）；#61 mingjiao 与 #62 xiakedao 已落地未提交。
- Loader：77 UCL BAD=0；rooms=4410 zones=77 items=2190 chars=3438，0 unresolved。
- jingzhou 推送 `kalevala`：`99512831` + `2520d29b`；hengyang 已提交 `a74d55d7`。

## 下一步（进行中）

- city.comments.txt 已完成并清空 →`city_comments.md`；#67 shaolin 与 #68 test `.comments.txt` 已清空（0 行）、文档已写入（`shaolin_comments.md`、`test_comments.md`），待授权 commit/push（带 `character_metadata_backup.sql`，排除根目录 scratch）；mingjiao (#61) 与 xiakedao (#62) 亦待授权 commit/push；全量回归按 §0.4 待授权，已登记 `docs/待全量回归清单.zh-CN.md`。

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
