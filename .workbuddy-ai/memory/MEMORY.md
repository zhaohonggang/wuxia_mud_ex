# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；缺口须报告 + Task + `docs/*移植计划*.md`，严禁简化。
- 禁自行全量回归；定向测试必跑。commit/push 需明确授权且带 `character_metadata_backup.sql`、排除 `test_simple.ucl`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8、LF-only。
- `.beam` 等构建产物移至 `c:\files\git\bak\<随机目录>`；禁 `rm -rf`/`del /F`/回收站。

## 环境
- Docker 首选（Elixir 1.13.4 / OTP 25）。测试：`docker compose -f docker-compose.dev.yml run --rm -e MIX_ENV=test -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test -e ERL_CRASH_DUMP_BYTES=0 -e DATABASE_URL= app sh -c 'unset DATABASE_URL; mix test ...'`。
- Windows 对齐工具链 `win_toolchain.cmd`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`。

## 进度
- `.comments.txt` 清理：#3–#58 全完成（#58 dali 1399 行/58 块，`docs/comments/dali_comments.md` 已写、`.comments.txt` 已清空、`mix format` 已过、定向测试 `dali_comments_test.exs` 24 + `room_action_handlers_test.exs` 8 = 32 tests, 0 failures）。
- 已本地提交 `89133f3f`（#55–#57，57 files，未 push）；#58 及 #47 chengdu 待一并提交。
- Loader：77 UCL BAD=0；rooms=4410 zones=77 items=2190 chars=3438，0 unresolved。

## 开发坑（最新 #58）
- `room.ex` `dynamic_long/3` 在 `Room.LookEvent` 内，无 `alias Kantele.Character.Combat`，须写全名 `%Kantele.Character.Combat{}`；`Room` 本身无 `dynamic_long/3`，`look2_command.ex` 需走 `LookEvent.dynamic_long/3`（或补 `Room` 委托）。
- `bing` 重复 6 条 engage 被 Elias 合并为数组，`parse_engage/1` 丢弃整块；已合并为单条。
- `Kantele.Npc.EngageRule`（小写 Npc）与 `Kantele.NPC.DaliBing`/`DaliDuanFamily`（大写 NPC）命名不一致。
- `{:deny, ""}` 是「静默拒收」合法返回（`room.ex:5418` 跳过空文案）。
- NPC 侧 `CallOut` 不能直接改玩家内存，须用 `character/meta_patch` 事件投递到玩家 pid。

## 下一批次
- #59 kaifeng → jingzhou → hengyang → mingjiao → xiakedao → tulong → huashan → wudu。
