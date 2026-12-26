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
- lingzhou.ucl 启动失败已彻底修复（两处，均以 Elias 实解 + `Loader.load()` 验证）：
  1. 行 487 `jiangjungate` `valid_leave` 的 `condition` 用双引号包裹、内部含 `'south'`/`'xiao wei'` 等单引号，Elias 把 `"` 与 `'` 都当字符串定界符，内部单引号提前终止字符串 → `syntax error before: '","'`。修复：新建 `lib/kantele/world/trap/lingzhou_jiangjungate_guard.ex`（`evaluate/3` 判 south + 校尉在场 + 威望<10000 + 无 trick 特技），注册到 `trap.ex`（alias + `trap_condition/1` + `run/3`），UCL condition 改为 `"lingzhou_jiangjungate_guard(me, dir)"`。**易错**：UCL condition 字符串严禁混用引号，复杂 LPC 条件一律走 trap 函数引用。
  2. `room_exits "yipinjieyin"` 内误放 `actions = { join = "do_join" }`，`parse_exits/3` 把它当出口引用传给 `dereference_reference/3` → `String.split(%{join: "do_join"}, ".", [])` 崩溃。修复：把 `actions` 移入 `rooms "yipinjieyin"` 块。
  - 验证：`validate_ucl.py data/world/lingzhou.ucl` 通过；77 个 UCL 全部 Elias 解析 BAD=0；`Loader.load()` 成功（rooms=4410, zones=77, items=2187, chars=3438，0 错误 0 unresolved）；`mix compile` exit 0。
- #29 语法坑：Elixir 1.13 无 `elsif`（用 `cond` / 嵌套 `if`）；Elias UCL 数组元素间必须加逗号（如 `actions = [ { ... }, { ... } ]`），map key 不能是 `""`（需空串键时用 `inquiries = [ { key = "" value = { kind = "..." } } ]`）；`Conn.Private` 是 struct 不支持 `conn.private[:key]`（用 `Map.get(conn.private, key)`）。
- #32 坑：`Loader.load()` 只返回 world 结构体，不灌 `Kantele.World.Items` ETS 缓存；单测若要走 `Helpers.give_item/2` 发物，须先 `Items.put("zone:key", item)`（否则 `Items.get` 失败静默不发）；`room.ex` 的 `get_state_by_id/2` / `put_state_by_id/3` 要求 key 为**字符串**（`xiaoyao/shantang/order.ex` 误用 atom `:ricewater` 导致 `ricewater` 永不扣减，新代码一律用 `"ricewater"`）；`world.rooms[].exits` 是 `[%Kalevala.World.Exit{}]` 列表而非 map；`world.characters[].id` 不是 `zone:key`，按 `name` 查找。
- #33 坑：`NonPlayerMeta` 是 struct 不实现 `Access`，`get_in(c.meta, [:combat_config, :spawn_room_id])` 会抛 `UndefinedFunctionError`，须 `Map.get(c.meta, :combat_config).spawn_room_id`；NPC 的 `greetings`/`init`/`guarder` 在 `c.meta` 下而非 `c` 顶层；`ItemDrinks` 自定义 handler 的 `apply_drink/5` 若已返回 `{:done, conn}`，`drink/4` 调用处不可再包一层 `{:done, ...}`；UCL `full_text` 字符串不要写 `\\n`，否则 loader 存成字面反斜杠-n。
- #31 坑：房间常驻 NPC 的运行时 id 是 `Character.generate_id()` 随机 8 位串（见 `loader.ex attach_room_characters`），不是 `zone:key`；`coagents` 要按 LPC `present` 名 + `startroom` 配置（如 `id = "xu ziling" startroom = "sky:sky4"`），由 `CombatEvent.coagent_pid_from_startroom` 按 `name`/`meta.aliases` 解析；`validate_ucl.py` 禁止 UCL 中出现裸 `$N`，`help_msg` 须写 `{npc}`；`PlayerMeta.put_temp/3` 返回整份 meta 而非 temp map，不能直接塞进 `%{meta | temp: ...}`；`Loader.parse_item_meta` 此前只读 `meta.aliases` 丢失转换器写在物品块顶层的 `aliases`，已改为 `meta.aliases || item_data.aliases`。
- #30 坑：Elixir `not` 只接受严格布尔（`not nil` 抛 ArgumentError，用 `!` 或 `is_nil`）；Loader 物品 id 为 `zone:key`（如 `kunlun:xiangcha`），非 `zone:items.key`，`ItemStudy`/`ItemDrinks` 派发键须用 `zone:key`；`data/verbs.ucl` 无 `drink` 动词，可饮用物品靠 `only_do_effect = true` + `can_drink = true` 路由。
- Loader 运行后 **0 条 unresolved refs**（此前 112：93 global_fallback / 19 ambiguous，均已清零）。
- `test/kantele/world/room_action_handlers_test.exs` + trap / greeting / give 定向测试（含新增 `huanghe_comments_test.exs` 5 项、`quanzhou_comments_test.exs` 4 项、`gumu_comments_test.exs` 8 项、`lanzhou_comments_test.exs` 3 项、`room_comments_test.exs` 6 项、`kunlun_comments_test.exs` 5 项）：本轮 7 文件 39 tests, 0 failures；#31 定向 14 tests, 0 failures、更广回归 78 tests, 0 failures；#32 定向 19 tests, 0 failures（含新增 `jueqing_comments_test.exs` 5 项）、更广回归 89 tests, 0 failures（顺带刷新 `npc_action_handlers_test.exs` 陈旧计数 47→50）；#33 定向 7 tests, 0 failures（新增 `xueshan_comments_test.exs`）、更广回归 96 tests, 0 failures；expected list 已补 `lingjiu:jian`、`shenlong:haitan`、`shenlong:zhang3`、`gumu:hanshuitan/mishi2/zhengting`、`lanzhou:guangchang`、`room:houyuan/huayuan/shufang`、`kunlun:bainiushan/fufengshan`、`sky:sky1..sky5`、`jueqing:chufang` 等新增房间。

## .comments.txt 清理进度
- 第 12 个 `xuedao.comments.txt`（155 行，7 块）→ `docs/comments/xuedao_comments.md`，sroad7 雪崩 valid_leave 缺口已补齐，`.comments.txt` 已清空，计划表已标记已完成。
- 第 13 个 `huanggong.comments.txt`（159 行，8 块）→ `docs/comments/huanggong_comments.md`，3 缺口已补齐（inwell do_climb/do_jump → `room_actions/huanggong/inwell.ex` + `room_action_handlers.ex`；shiwei/shiwei2 init → `npc_init.ex` + `move_event.ex` 传 conn；yuchanda do_effect → `eat_command.ex` + `huanggong.ucl` `only_do_effect`+`effect`），shufang do_press（空目标 mishi.c 缺失，跳过）、zoulang1 look_writing（未引用，跳过），`.comments.txt` 已清空，计划表已标记已完成，下一是 #14 `tianlongsi.comments.txt`（177 行）。
- 第 14 个 `tianlongsi.comments.txt`（177 行，7 块）→ `docs/comments/tianlongsi_comments.md`；第 15 个 `xiaoyao.comments.txt`（212 行，10 块）→ `docs/comments/xiaoyao_comments.md`；第 16 个 `gaibang.comments.txt`（216 行，10 块）→ `docs/comments/gaibang_comments.md`（新补齐 inhole 黎生守卫、1dai 竹棒 1/3 carry、mishi do_think、undertre do_goto/arrival/look_map 15 城密道、po-bu long() 动态破布）。三份 `.comments.txt` 均已清空。
- 第 17 个 `register.comments.txt`（258 行，13 块）→ `docs/comments/register_comments.md`；新补齐 `RoomLeaveHandlers`（5 间房 valid_leave 副作用，接入 `MoveEvent.commit/2`）、`yanluodian` `washto`/`born`（世家改姓 + `NameD` + `strip_inventory` 保留 `clone_lib:newbie_book` + `BornPlayer.grant/1`）、`shuisheng` `register`/`decide` 邮箱二连、6 名 register NPC `init()` 与 `npc/init/effects` 玩家侧执行器、`RegisterPrison` 抓回/收押/释放文案与 arch `free` 释放链；`register.ucl` 增 `chat_room` 与 `paizi` 编号出生地清单。定向测试 `test/kantele/world/register_comments_test.exs` 14 tests, 0 failures。`.comments.txt` 已清空，计划表已标记完成。
- 第 23 个 `lingjiu.comments.txt`（323 行，15 块）→ `docs/comments/lingjiu_comments.md`；2 个守卫 trap（damen/men2）+ `lingjiu:jian do_zou`；已知差异 `lb_poison`/`jieyao.do_effect`、`xuanbing.exercise_improve`。
- 第 24 个 `shenlong.comments.txt`（360 行，19 块）→ `docs/comments/shenlong_comments.md`；3 缺口已补齐：`room_actions/shenlong/haitan/enter.ex`（enter chuan→dahai）、`room_actions/shenlong/zhang3/join.ex`（join shenlongjiao）、`inquiry_handlers/shenlong_chuanfu.ex`（出海 inquiry + UCL kind 改造）；已知差异 `xiaowu` 书籍随机、`baihua.do_effect`、`xionghuang.do_effect`。
- 第 25 个 `huanghe.comments.txt`（378 行，16 块）→ `docs/comments/huanghe_comments.md`；4 缺口已补齐：kedian3 `delete_temp_on_exit`（`RoomLeaveHandlers`）、shamo/shamo1 `HuangheShamo` trap + `RoomItemInit` 口渴扣水、mazei 买路财（`NpcGreeting.HuangheMazei` + `HuangheMazeiAccept` + `move_event` `{:trap_effects, ...}` + `give_event` temp_add/temp_set 回执）、xiucai `mark/朱` 付费指点（`HuangheXiucaiAccept` + `sect_master` `huanghe_xiucai` profile + `trap_event` `{:add_temp, ...}` + `loader` `parse_recognize` mark）；修正 LPC `mazei.c:71` `ob->delete_temp` 笔误；已知差异 `kedian.c` 灰度门控、xiucai 固定拒绝语。
- 第 26 个 `quanzhou.comments.txt`（422 行，22 块）→ `docs/comments/quanzhou_comments.md`；4 缺口已补齐：`room_actions/quanzhou/enter.ex`（chiqian/haigang/penghu `enter chuan|zhou` 登船 + 航程文案）、`trap/quanzhou_xijie_guard.ex`（西街男客禁入）、`characters.chuanfu.unconcious = "die"`、`npc_greeting.ex` `QuanzhouHongmao`（startroom 条件开枪）；已知差异 `call_out` 10 秒同步化、`yanyu2` 匾文排版压行、`tiexiang.do_climb` 死物品不可达。
- 第 27 个 `gumu.comments.txt`（423 行，17 块）→ `docs/comments/gumu_comments.md`；7 缺口已补齐：`room_actions/gumu/{hanshuitan/qian,mishi2/think,taiyi2/swim,zhengting/sleep}.ex` + `room_action_handlers.ex`、`trap/gumu_shandong_dive.ex` + `trap.ex` + UCL condition 改造、`gumu.ucl` mumen `behavior_config.require_family` + `characters.sun.meta.guarder` + `room.ex` `require_family` 前置、`item_actions/qu_feng.ex` + `item_action_handlers.ex` + UCL `actions`/`jian` + `item_consumable.ex` `:jian` + `trap_event.ex` `{:start_busy_if_idle, n}`；已知差异：`message_sort` 折行、`improve_skill` 熟练点按等级近似、留言板 `gumu_b->foo()`、驱蜂避开分支 `$n` 渲染。
- 第 28 个 `lanzhou.comments.txt`（430 行，25 块）→ `docs/comments/lanzhou_comments.md`；2 缺口已补齐：`room_actions/lanzhou/guangchang/zuan.ex`（明教弟子 zuan 钻入 `mingjiao:didao2`）+ `room_action_handlers.ex`、`room_leave_handlers.ex` `"lanzhou:kedian3"` 离房 `out` 删 `rent_paid`；已知差异 `xiaoer` 1 秒问候同步化、npc/obj 物品静态承载、`kedian` 灰度开关。
- 第 29 个 `room.comments.txt`（467 行，22 块）→ `docs/comments/room_comments.md`；6 类缺口已补齐：`room_actions/room/sit.ex`（后院/后花园藤椅 `has_sit`）+ `room_leave_handlers.ex` 新增 `delete_temp_vision`、`inquiry_handlers/jinlin_ask.ex`（金临 `accept_ask`）+ `room.ucl` `inquiries` 空串键、`item_actions/paper.ex`（宣纸 `do_draw`/`do_clear` 三档）+ `item_action_handlers.ex` + `room.ucl`、`room_actions/room/shufang/sign.ex`（签发手谕 + busy）、`item.ex`/`loader.ex` 新增 `:fee_free` + `room.ucl` 四张免费卡 `long`/`fee_free` 与馒头/米饭 `food_remaining = 4`；已知差异 7 项（私宅房主/守卫分支本就注释、`teagirl.do_tea`、宣纸 `long/autoload` 等）。
- 第 30 个 `kunlun.comments.txt`（470 行，24 块）→ `docs/comments/kunlun_comments.md`；5 类缺口已补齐：`room_actions/kunlun/bainiushan/{wo,breathe}.ex` + `room_leave_handlers.ex` + `character/events/temp_clear_event.ex`（`character/temp_clear` 事件，带 issued_at 防旧定时器误清）、`room_actions/kunlun/fufengshan/climb.ex`、`kunlun.ucl` qianting/sanshengtang `guarded_exit` + `behavior_config`、`item_study.ex` handler 键补 `kunlun:lyj_book` + `kunlun.ucl` lyj_book 书名/skill、`item_drinks.ex`（新，仿 ItemStudy 按物品 id 派发）+ `drink_command.ex` 挂钩 + `kunlun.ucl` xiangcha `remaining/drink_supply/only_do_effect/can_drink`；4 项差异记录。
- 第 31 个 `sky.comments.txt`（470 行，30 块）→ `docs/comments/sky_comments.md`；6 类缺口已补齐：`room_actions/sky/yunti.ex` + `room_action_handlers.ex`（sky1–sky5 do_move 云梯上升与守卫拦阻）、`sky.ucl` kou/xu `coagents`（`kill_ob` 同伴互救）、`item_actions/sky_xi.ex` + `character/events/sky_xi_step_event.ex` + `events.ex`（heshibi/sheli xi 7 拍吸能链）、5 本秘籍 `book.skill` 全名、`item_drinks.ex` SkyShenjiu（天乙神酒 29/30 女儿红）、`item_eats.ex` + `eat_command.ex`（天霞神丹 do_effect）+ `loader.ex` 顶层物品别名落地；4 项差异记录。
- 第 32 个 `jueqing.comments.txt`（476 行，20 块）→ `docs/comments/jueqing_comments.md`；4 类缺口已补齐：`room_actions/jueqing/chufang.ex` + `room_action_handlers.ex`（chufang do_serve 绝情谷门控 + 馒头/清水 + ricewater 发物）、`jueqing.ucl` shanyao/shanzhuang `guarded_exit` + `characters.dizi2.meta.guarder` + `clone_lib.ucl` `characters.jueqing_fan.meta.guarder`；其余 16 块由既有 handler/UCL 覆盖，5 项差异记录。
- 第 33 个 `xueshan.comments.txt`（482 行，28 块）→ `docs/comments/xueshan_comments.md`；8 类缺口已补齐：`trap/xueshan_{bieyuan,family_guard,shenghu}.ex` + `trap.ex` + `xueshan.ucl`（bieyuan 僧兵、cedian1/2 活佛、shenghu 迷阵、`cangjingge` 6 选 1×3 随机典籍）、`xueshan.ucl` shanmen `guarded_exit` + `clone_lib.ucl` `xueshan_gelunbu.meta.guarder`、`npc_init.ex` `seng_bing1_init?` 三级警告+kill_ob、`item_drinks.ex` `XueshanCha` 五口奶茶、`xueshan.ucl` `items.turou.food_remaining = 4` 与 `items.xuelian.meta.effect`；其余由既有 handler/UCL 覆盖，差异记录见文档。
- 已完成：tangmen、wizard、qingcheng、motianya、hengshan、pk、songshan、jinshe、item、xuedao、huanggong、tianlongsi、xiaoyao、gaibang、register、taishan、lingzhou、foshan、village、gaochang、lingjiu、shenlong、huanghe、quanzhou、gumu、lanzhou、room、kunlun、sky、jueqing、xueshan（共 31 个文件）。
- 任务 #285 已完成：丐帮简长老 `fight.h:lost()` 链（`lib/kantele/character/events/combat_event.ex`）：`competition_lost/3` 新增 gaibang_jian? 分支（识别 `title == "丐帮九袋长老"`），`gaibang_competition_lost/3` 广播 say 文案、复位竞争状态、向挑战者发 `combat/enemy-died`（gaibang_lost: true）；`enemy_died/2` 新增 gaibang_lost 子句，在玩家进程落地 `meta.temp.newtitle`/`have_cloth` 并经 `Helpers.give_item/3` 发放 `gaibang:po_bu`（meta.owner=玩家名、meta.from=NPC名）。新增 `test/kantele/world/gaibang_competition_lost_test.exs`（4 tests, 0 failures）。现有 gaibang/zhou 测试 60/0 未回退。`docs/丐帮教学门控移植计划.zh-CN.md` §8 已标记完成。
- 全量回归按 AGENTS.md §0.4 未自行运行，已登记 `docs/待全量回归清单.zh-CN.md`（#14–#16、#17 批次）。
- 待处理：suzhou、zhongzhou、kunming、guiyun、taohua、yanziwu、meizhuang、fuzhou、shenfeng、xiangyang、wuguan、wudang、lingxiao、chengdu、emei、guanwai、heimuya、tiezhang、baituo、wanjiegu、xiyu、luoyang、hangzhou、quanzhen、kaifeng、huashan、tulong、xiakedao、wudu、jingzhou、dali、hengyang、mingjiao、changan、shaolin、test、death、beijing、city（共 32 个文件）。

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
