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
- `.comments.txt` 清理：#3–#58 全完成（#58 dali，`.comments.txt` 已清空、`mix format` 已过、定向测试 32 tests 0 failures）。
- 已本地提交 `89133f3f`（#55–#57，57 files，未 push）；#58 及 #47 chengdu 待一并提交。
- Loader：77 UCL BAD=0；rooms=4410 zones=77 items=2190 chars=3438，0 unresolved。
- #59 kaifeng 全完成：`hh_chufang do_serve`；#7 jianlou/mishi `do_zou`/`do_think`（21 tests）；#6 valid_leave 防御（hh_damen north / hh_xiaozhu down / hh_zhengting east/west/north / kaifeng west，17 tests）；#8 NPC engage/greeting（oldwomen、zhike，clone_lib.ucl 补别名 + npc_greeting.ex 注册）；#9 obj handling（所有 NPC obj 物品 baicai/bibohu/caidao/caikuang/chaihe1/cheng_cloth/chuihuo/ciwan/dao_cloth/dayu/fozhu/guanyin/guanyu/jindi/jing1-4/jinzhen/luowenhai/milexiang/qingcai/rulaixiang/sanqingxiang/tiebian/tiefutu/tiejiang/xuan_cloth/yudixiang/zaopeng + room items rice/soup 已在 kaifeng.ucl 定义；`kaifeng.comments.txt` 已从 1143 行清理为约 200 行，仅保留 close_passage/accept_fight/F_VENDOR/F_DEALER/zhanglong/zhaohu AI 未处理条目）。
- `validate_ucl.py` ✅、`mix compile` EXIT 0、`mix format` 无 kaifeng 文件问题；kaifeng_comments_test 17 tests + kaifeng_test 21 tests = 38 tests 0 failures。
- 下一：jingzhou → hengyang → mingjiao → xiakedao → tulong → huashan → wudu。

## 开发坑（最新）
- Elixir 1.13.4 formatter 不接受 `test "name",` 换行 `do ... end`，需改为 `test "name" do ... end`（与 repo 现有测试文件一致）。
- `RoomActions.Helpers.instance_item/1` 只有 `item.id` 非 nil 时才用 `inst.item`，否则退回 `fetch(item_id)`；测试里的道具实例须给 `item.id`，否则 `carries?` 会拿到占位物品而命中失败。
- `room.ex` `dynamic_long/3` 在 `Room.LookEvent` 内，无 `alias Kantele.Character.Combat`，须写全名 `%Kantele.Character.Combat{}`；`Room` 本身无 `dynamic_long/3`，`look2_command.ex` 需走 `LookEvent.dynamic_long/3`。
- `bing` 重复 engage 被 Elias 合并为数组，`parse_engage/1` 丢弃整块；需合并为单条。
- `Kantele.Npc.EngageRule`（小写 Npc）与 `Kantele.NPC.*`（大写 NPC）命名不一致。
- `{:deny, ""}` 是「静默拒收」合法返回；NPC 侧 `CallOut` 不能直接改玩家内存，须用 `character/meta_patch` 事件投递到玩家 pid。
