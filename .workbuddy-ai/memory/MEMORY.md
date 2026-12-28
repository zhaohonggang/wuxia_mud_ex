# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；缺口须报告 + Task + `docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；定向测试必跑。commit/push 需明确授权且带 `character_metadata_backup.sql`、排除 `test_simple.ucl`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8、LF-only。
- `.beam` 等构建产物移至 `c:\files\git\bak\<随机目录>`；禁 `rm -rf`/`del /F`/回收站。

## 环境
- Docker 首选（Elixir 1.13.4 / OTP 25）。测试带 `unset DATABASE_URL; TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test; ERL_CRASH_DUMP_BYTES=0`。
- Windows 工具链 `win_toolchain.cmd`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`。

## 进度
- `.comments.txt` 清理：#3–#58 全完成（#58 dali 已清空、`mix format` 已过）。
- 已本地提交 `89133f3f`（#55–#57，57 files，未 push）；#58 及 #47 chengdu 待一并提交。
- Loader：77 UCL BAD=0；rooms=4410 zones=77 items=2190 chars=3438，0 unresolved。
- #59 kaifeng 全完成（#6 valid_leave、#7 jianlou/mishi、`#8 NPC engage/greeting`、#9 obj handling）；38 tests 0 failures；`validate_ucl.py` ✅、`mix compile` EXIT 0、`mix format` ✅。
- jingzhou #1 valid_leave vetoes 已完成（`lib/kantele/world/room.ex` `jingzhou_vetoes/4` + 9 veto 函数；`test/kantele/world/jingzhou_comments_test.exs` 24 tests 0 failures；commit `99512831` 已推送 `kalevala` 分支）。
- jingzhou #2 dingdian accept（绿菊花→神照经书）：`DingdianAccept` + 注册 kind，已落地。
- jingzhou #3 room_actions：`tiesuo/jump.ex`、`shikuang1/zha.ex`、`shikuang2/zha.ex`、`luan2/look_bei.ex` 已创建；`RoomActionHandlers` 注册已加；`jingzhou.ucl` `actions` 已加 `look = "look_bei"`；`jingzhou.comments.txt` 已清空；`validate_ucl.py` ✅、`mix compile` EXIT 0、`mix format` ✅、`jingzhou_comments_test.exs` 24 tests 0 failures。⏳ 待 commit/push（需授权，带 `character_metadata_backup.sql`、排除 `test_simple.ucl`）。

## 下一步（进行中）
- jingzhou #3 commit/push（需明确授权，带 `character_metadata_backup.sql`、排除 `test_simple.ucl`）。
- 之后：hengyang → mingjiao → xiakedao → tulong → huashan → wudu。

## 开发坑（最新）
- Elixir 1.13.4 formatter 不接受 `test "name",` 换行 `do ... end`，需改为 `test "name" do ... end`。
- `RoomActions.Helpers.instance_item/1` 只有 `item.id` 非 nil 时才用 `inst.item`，否则退回 `fetch(item_id)`。
- `bing` 重复 engage 被 Elias 合并为数组，`parse_engage/1` 丢弃整块；需合并为单条。
- `Kantele.Npc.EngageRule`（小写 Npc）与 `Kantele.NPC.*`（大写 NPC）命名不一致。
- `{:deny, ""}` 是「静默拒收」合法返回；NPC 侧 `CallOut` 不能直接改玩家内存，须用 `character/meta_patch` 事件投递到玩家 pid。
- shuanghua ask_handler 已由 `Kantele.NPC.MeInquiries` 处理（`ask_specs` 包含 `{"凌霜华","丁典/丁大哥"}` → 置 `jinboxunhua` temp 标记），无需新增 inquiry handler kind。
