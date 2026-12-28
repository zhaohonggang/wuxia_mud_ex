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
- `.comments.txt` 清理：#3–#58、#59 kaifeng、#63 jingzhou、#65 hengyang 完成；#55–#57 本地 `89133f3f`，#58 dali 与 #47 chengdu 待一并提交。
- Loader：77 UCL BAD=0；rooms=4410 zones=77 items=2190 chars=3438，0 unresolved。
- jingzhou 全完成并推送 `kalevala`：`99512831`（#1 valid_leave vetoes）+ `2520d29b`（#2 dingdian accept + #3 room_actions，455 insertions）。
- hengyang（#60，69 块）全完成待授权提交：17 个新 room_action + heishatan veto + 3 房带火折 init + 猎人 recognize_apprentice + UCL 补齐；`docs/comments/hengyang_comments.md`、`.comments.txt` 已清空；`hengyang_comments_test.exs` 17/0、`validate_ucl.py` ✅、`mix compile` EXIT 0、`mix format` ✅。

## 下一步（进行中）
- mingjiao → xiakedao → tulong → huashan → wudu（按顺序继续）；hengyang 待授权 commit/push（带 `character_metadata_backup.sql`）。

## 开发坑（最新）
- Elixir 1.13.4 formatter 不接受 `test "name",` 换行 `do ... end`；用 `test "name" do`。
- `RoomActionDispatcher` 传给 handler 的 `params.verb` 是玩家输入词（如 `"serve"`），不是 `do_*`；`Room.get_state_by_id` 返回 nil，`or` 直接运算抛 `BadBooleanError`，须先 `truthy?`。
- `RoomActions.Helpers.instance_item/1` 只有 `item.id` 非 nil 时才用 `inst.item`，否则退回 `fetch(item_id)`。
- `bing` 重复 engage 被 Elias 合并为数组，`parse_engage/1` 丢弃整块；需合并为单条。
- `Kantele.Npc.EngageRule`（小写 Npc）与 `Kantele.NPC.*`（大写 NPC）命名不一致。
- `{:deny, ""}` 是「静默拒收」合法返回；NPC 侧 `CallOut` 不能直接改玩家内存，须用 `npc/init/effects` 等事件投递到玩家 pid。
- `Kalevala.World.Item` 的别名在 `meta.aliases`，不是 struct 字段。
