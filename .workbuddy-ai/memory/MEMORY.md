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
- HEAD `777b6faa`（已推 origin/kalevala），工作树有未提交的结构性修复 + UCL 项引用警告修复 + jinshe comments 迁移（待用户授权 commit/push）。
- `mix compile` exit 0；`validate_ucl.py data/world/clone_lib.ucl` / `guanwai.ucl` 全部通过。
- Loader 运行后 **0 条 unresolved refs**（此前 112：93 global_fallback / 19 ambiguous，均已清零）。
- `test/kantele/world/room_action_handlers_test.exs`：8 tests, 0 failures（已补 `motianya:mtyadi` 到 expected list；`jinshe:shandong` do_think/do_pull 已注册并通过断言）。

## .comments.txt 清理进度
- 第 12 个 `xuedao.comments.txt`（155 行，7 块）→ `docs/comments/xuedao_comments.md`，sroad7 雪崩 valid_leave 缺口已补齐，`.comments.txt` 已清空，计划表已标记已完成。
- 第 13 个 `huanggong.comments.txt`（159 行，8 块）→ `docs/comments/huanggong_comments.md`，3 缺口已补齐（inwell do_climb/do_jump → `room_actions/huanggong/inwell.ex` + `room_action_handlers.ex`；shiwei/shiwei2 init → `npc_init.ex` + `move_event.ex` 传 conn；yuchanda do_effect → `eat_command.ex` + `huanggong.ucl` `only_do_effect`+`effect`），shufang do_press（空目标 mishi.c 缺失，跳过）、zoulang1 look_writing（未引用，跳过），`.comments.txt` 已清空，计划表已标记已完成，下一是 #14 `tianlongsi.comments.txt`（177 行）。
- 已完成：tangmen、wizard、qingcheng、motianya、hengshan、pk、songshan、jinshe、item、xuedao、huanggong（共 11 个文件）。
- 待处理：tianlongsi、xiaoyao、gaibang、register、taishan、lingzhou、foshan、village、gaochang、lingjiu、shenlong、huanghe、quanzhou、gumu、lanzhou、room、kunlun、sky、jueqing、xueshan、suzhou、zhongzhou、kunming、guiyun、taohua、yanziwu、meizhuang、fuzhou、shenfeng、xiangyang、wuguan、wudang、lingxiao、chengdu、emei、guanwai、heimuya、tiezhang、baituo、wanjiegu、xiyu、luoyang、hangzhou、quanzhen、kaifeng、huashan、tulong、xiakedao、wudu、jingzhou、dali、hengyang、mingjiao、changan、shaolin、test、death、beijing、city（共 52 个文件）。

## UCL 项引用警告修复（本次）
- **根本原因**：`clone_lib.ucl` 中的商品/装备引用使用未加区前缀的 `items.<key>.id`，但对应物品定义在别的区（非 clone_lib）。loader 的 `global_item_fallback` 扫描全区，唯一命中时 warn `item_ref_global_fallback`，多区同名时 warn `item_ref_ambiguous`。
- **修复**：把 `clone_lib.ucl` 中 101 处 `items.<key>.id` 改为 `<定义区>.items.<key>.id`（49 个不同 key，涉及 beijing/city/quanzhen/xueshan/heimuya/taohua/changan/huanghe/hangzhou/baituo/gaochang/tulong/death/meizhuang/guanwai/xiakedao/lanzhou 等区）。对 ambiguous item（bottle/egg/stick 定义相同；shoes/baicai/tudou 定义不同）选定一个规范区作为回退目标。
- `guanwai.ucl` 已全为区前缀引用，无需改动。
- `clone_lib.ucl` CRLF → LF（Elias 解析器对混合换行敏感）。

## 已完结历史（精简）
- records.ex save/1 nil 守卫：max_neili \| 200、equipment 空 map、8 处 Stats \| 0、skills/mapped \| {}（commits ee5d64d4 / 4aac21ee / a80ae00d）
- Shop DB mojibake：safe_message/1（shop.ex + analecta/board/news_service，commit d755166d）
- rideto 测试 fixture：player/1 helper 加 carrying 字段（commit ee5d64d4）
- carry.ex GenServer 化 + 监督树加入；w3_object_engine.ex read_state/0 Map.new bug 修复
- config/test.exs pool_size:25 / checkout_timeout:30_000
- 中文 IO.puts → Logger.info/warning（commit 96762d70 / 8c46ad0c）
- 47 个 character/commands 既有失败全部修复；baseline 已知红归零

## 易错项（勿再踩）
- put_character/2 只写 private.update_character；落盘用 Records.save/1；禁 get_in/2，用 struct / Map.get。Repo 是 ExVenture.Repo。
- render/text/2 返回新 conn 必须接住；prompt(CommandView, "prompt", %{})；命令路由先注册先匹配，look2 须注册在前。
- ETS 公共命名表 owner 竞态（:w3_objects、:kantele_carried）：表 owner 是创建进程，测试进程退出后表被回收。所有 :ets.lookup/insert/delete 必须先 ensure_table()，再 try/rescue ArgumentError 兜底。
- Command.Router：先注册先匹配；短命令 optional(text(:arg)) 须 lookahead_not(...)；spaces/1 需传参 spaces(NimbleParsec.empty())。
- Elixir：and/or 两侧必须 boolean；if/else 变量不逃逸；模块属性匿名 fn 用 &__MODULE__.fun/1；Enum.each/for 内重绑定外层累加器无效（用 Enum.map/reduce）。
- LPC `mapp()` 接受空 map；静态任务 ID map key 要 to_string/1 归一化，condition.op 用 String.to_atom/1。
- `Kalevala.Character` 无 `is_player`；房间快照区分玩家/NPC 用 `match?(%PlayerMeta{}, char.meta)`。
- LPC `LT_MON` 0-based、EX `GameTime` 1-based，先 `to_lpc_localtime/1` 再算键；`improve_skill(s,N)` N 单次最多 +1 级。
