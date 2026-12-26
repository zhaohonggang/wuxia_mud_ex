# Workspace Memory — wuxia_mud_ex

## 铁律
- LPC `C:\files\git\mud` → ex 完整移植、零信息丢失；真缺口须报告 + Task + `docs/*移植计划*.md`，严禁简化。ex 可多于 LPC，不可少于 LPC。
- 禁自行全量回归；定向测试必跑。commit/push 需用户明确授权且带 `character_metadata_backup.sql`，排除 `test_simple.ucl`。
- 全量回归仅用户授权后分批跑：`scripts/run_full_regression.py`，每批带 `unset DATABASE_URL; TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test; ERL_CRASH_DUMP_BYTES=0`。
- ex 改动 `mix compile` 必过；UCL 改动 `python scripts/validate_ucl.py <文件>` 必过；UTF-8、LF-only。
- 数据库迁移只进 dev 库 `ex_venture_dev`（`127.0.0.1:15432`），只增量加表/列/索引，禁删数据；必须删数据先告知确认；迁移后实查验证并记日志。
- 构建产物 `.beam` 不得直接删除，须移至 `c:\files\git\bak\<随机目录>`；禁 `rm -rf`/`del /F`/回收站。

## 环境
- Docker 首选（Elixir 1.13.4 / OTP 25，容器 `wuxia_mud_dev-app-1`）。测试铁律：`docker compose -f docker-compose.dev.yml run --rm -e MIX_ENV=test -e TEST_DATABASE_URL=postgresql://postgres:postgres@db:5432/ex_venture_test -e ERL_CRASH_DUMP_BYTES=0 -e DATABASE_URL= app sh -c 'unset DATABASE_URL; mix test ...'`。
- Windows 对齐工具链：`win_toolchain.cmd`；`MIX_BUILD_PATH=/c/files/git/wuxia_mud_ex/_build_win13`；`ERL_LIBS=$MIX_BUILD_PATH/lib`。

## 进度与状态
- `.comments.txt` 清理已完成 36 个（详见 `docs/comments/comments_cleanup_plan.zh-CN.md` 与 `docs/comments/*_comments.md`）：tangmen、wizard、qingcheng、motianya、hengshan、pk、songshan、jinshe、item、xuedao、huanggong、tianlongsi、xiaoyao、gaibang、register、taishan、lingzhou、foshan、village、gaochang、lingjiu、shenlong、huanghe、quanzhou、gumu、lanzhou、room、kunlun、sky、jueqing、xueshan、suzhou、zhongzhou、kunming 等（另有早期已清项）。
- 待处理（36 个）：guiyun、taohua、yanziwu、meizhuang、fuzhou、shenfeng、xiangyang、wuguan、wudang、lingxiao、chengdu、emei、guanwai、heimuya、tiezhang、baituo、wanjiegu、xiyu、luoyang、hangzhou、quanzhen、kaifeng、huashan、tulong、xiakedao、wudu、jingzhou、dali、hengyang、mingjiao、changan、shaolin、test、death、beijing、city。
- 任务 #285 丐帮 `fight.h:lost()` 链已完成（`combat_event.ex` + `gaibang_competition_lost_test.exs` 4/0）。
- Loader：77 UCL 全 Elias 解析 BAD=0，`Loader.load()` rooms=4410 zones=77 items=2189 chars=3438，0 unresolved refs。
- 定向/更广回归：#31 14/0、78/0；#32 19/0、89/0；#33 7/0、96/0；#34 7/0、126/0；#35 7/0、133/0；#36 6/0、150/0。注：`register_comments_test.exs:128` `RoomLeaveHandlers.rooms()` 精确列表断言因 #19–#34 累加入库房间已过期（回归剔除）；`room_action_handlers_test.exs:101` 精确列表已同步补 #35 的 3 间苗家房。
- 全量回归按 §0.4 未自行运行，已登记 `docs/待全量回归清单.zh-CN.md`。

## 开发坑（按主题合并，勿再踩）
- **UCL/Elias**：数组元素间必须逗号、无尾随逗号、map key 不能 `""`（用 `inquiries = [ { key = "" value = ... } ]`）；`"` 与 `'` 都是字符串定界符，condition 严禁混引号，复杂 LPC 条件走 `trap` 函数引用；`validate_ucl.py` 禁裸 `$N`，自定义广播写 `{npc}` 并由消费端展开字面 `\\n`（Elias 把 `\n` 存成反斜杠+n）；`full_text` 不要写 `\\n`；`room_exits` 内不可放 `actions`。
- **Elixir 1.13**：无 `elsif`；`not` 只接受严格布尔（用 `!` / `is_nil`）；`and/or` 两侧须 boolean；`if/else` 变量不逃逸；模块属性匿名 fn 用 `&__MODULE__.fun/1`；`Enum.each/for` 内重绑定外层累加器无效；`assert {:done, c2} = ...` 返回 `true` 而非元组。
- **Loader/数据**：`world.characters[].id` 非 `zone:key`，按 `name` 找；常驻 NPC 运行时 id 为 `Character.generate_id()` 随机 8 位串，`NpcGreeting` 需同时配 `handler("zone:key")` 与 `alias_handler("alias")`；`Loader.load()` 不灌 `Items` ETS，测试发物前须 `Items.put/2`；物品 id 为 `zone:key`（非 `zone:items.key`）；`NonPlayerMeta` / `Conn.Private` 是 struct 不实现 `Access`，用 `Map.get/2`；`greetings`/`init`/`guarder`/`death_msg` 在 `c.meta` 下；`room.ex` state key 须字符串；`world.rooms[].exits` 是 `[%Exit{}]` 列表；`room.update_item/3` 须传 binary 实例 id；`KItem.currency_amount/1` 读 `meta["amount"]`；`parse_item_meta` 只从 `meta` 读 `only_do_impact/can_drink/remaining/drink_supply/food_remaining/amount/effect` 等；`parse_accept_rules/1` 白名单须含自定义 kind，且 `give_event.match_accept_rule/2`/`rule_hit/2` 同步短路；`data/verbs.ucl` 无 `drink` 动词，靠 `DrinkCommand` 的 `Liquid.state/2` 或 `only_do_effect`+`can_drink`；`ItemDrinks.apply_drink/5` 已返回 `{:done, conn}` 时不可再包一层。
- **#35 坑**：`PlayerMeta.put_mark/3` 在 `Kantele.Character.PlayerMeta` 而非 `Kantele.Character`；`%Vitals{}` 各字段为 nil（算术会炸），测试须用 `Vitals.new()`；`NonPlayerMeta.carry` 是 id 字符串列表、`coagents` 在 `meta`、`chats` 编译为 brain 的 `ChatChance`+`ChatAction` 节点；`NpcActions.Helpers.family_name/1` 读 `meta.family.name`；`RoomActions.Helpers.broadcast_vision/3` 会把 `$N` 归一为 `{npc}`；`Item.Meta` 新增 `:finish_eat_to`（吃尽后原地换 item_id，保留实例 id）与 `:rigidity`。
- **#36 坑**：`room.ex::movement_request/4` 的 `room` 是房间 data struct，运行期 NPC 列表在 `context.characters`（`Kalevala.World.Room.Private`），所有读 `room.characters` 的 trap 必须经 `check_traps/4` 注入只读视图；区域 NPC 一律 hash id，`NpcGreeting` 用 `alias_handler` 按唯一别名（如 `"wu sangui"`）派发；`greet/2` 三参 `{:say, lines, {:trap_effects, ...}}` 可下发 `{:text, ...}`/`{:wound, :qi, 90}`；物品私有动词须在 UCL 块顶层写 `actions = [{verb = "..." handler = "..."}]` 并在 `item_action_handlers.ex` 注册；`ItemActionDispatcher` 经 `Item.instance_item/1` 读 ETS，测试必须 `Items.put/2` 对应物品定义。
- **通用**：`put_character/2` 只写 `private.update_character`，落盘用 `Records.save/1`；`render/text/2` 返回新 conn 必须接住；命令路由先注册先匹配（`look2` 在前）；ETS 公共命名表（`:w3_objects`/`:kantele_carried`）owner 竞态，先 `ensure_table()` 再 try/rescue；`Kalevala.Character` 无 `is_player`，用 `match?(%PlayerMeta{}, char.meta)`；`LT_MON` 0-based、`GameTime` 1-based，先 `to_lpc_localtime/1`；`improve_skill(s,N)` N 单次最多 +1 级；`Kantele.Character.CombatEvent` 模块名不带 `Events.` 前缀。

## 已完结历史（精简）
- `records.ex save/1` nil 守卫（ee5d64d4 / 4aac21ee / a80ae00d）；Shop DB mojibake `safe_message/1`（d755166d）；carry.ex GenServer 化；`config/test.exs` pool_size 25；中文 IO.puts → Logger（96762d70 / 8c46ad0c）；47 个 character/commands 既有失败修复。
- `clone_lib.ucl` 101 处无区前缀物品引用改为 `<定义区>.items.<key>.id`（49 key）+ CRLF→LF，0 warning；`lingzhou.ucl` 启动失败两处已修（jiangjungate trap + yipinjieyin `actions` 归位）。
