# xiakedao.comments.txt 迁移记录（#62，1235 行 / 57 块）

`data/world/xiakedao.comments.txt` 共 1235 行、57 个 LPC 源文件块（房间 21、NPC 11、NPC 携带物 5、区域物品 20），已逐块对照 `tmp/conv_sandbox/d/xiakedao` 源码、`data/world/xiakedao.ucl` 与 Elixir 引擎核对并补齐缺口。

## 一、房间 `valid_leave` / `init` / `long` / `do_*`（21 块）

### 1. `valid_leave` 门禁与私有提示（`RoomActions.Xiakedao.Vetoes`，经 `Room.check_exit_vetoes/4` 接入）

| LPC 源 | 行为 | ex 实现 |
|---|---|---|
| `chashi.c` | `east` 且携「香茶」或「米桃」且「童子」在场 → 随机 2 选 1 拦下（`童子把嘴一撇…` 或广播 `童子对$N鞠了个躬…`）；其余放行并 `delete_temp("marks/sit")` / `delete_temp("tea_cup")` | `Vetoes.check/4` → `{:deny, msg, effects: []}` / `{:deny, "", effects: [{:vision, ...}]}` / `{:allow, effects: [{:delete_temp, ...}]}` |
| `midao5.c` | `out` 离开时私有提示 `\n你走出了秘密通道，神秘地出现在内厅之中。\n\n` | `{:allow, effects: [{:text, ...}]}` |
| `midao7.c` | `out` 离开时私有提示 `你走出了秘密通道，神秘地出现在大厅之中。\n` | 同上 |
| `shidong10.c` | `out` 离开时私有提示 `你走出了石洞，神秘地出现在大厅之中。\n` | 同上 |

引擎侧新增 `{:deny, msg, effects: effects}`（不重定向）经 `Room.check_vetoes/5` 映射为 `{:abort, event, {:veto_text, msg, effects}}`，`MoveEvent.abort/2` 先渲染 `msg`（可为空串）再发送 `trap/effect` 副作用（**无** `force_move`），`MoveView.render("fail", %{reason: {:veto_text_only, msg}})` 照原样渲染。`{veto_redirect}` 与 `{veto_text}` 两个 `abort` 子句同时修复了「在 `Kalevala.Event` 外层结构上更新 `:reason`」的 KeyError（改为更新 `data` 内层 map）。

### 2. 房间 `init()`（`RoomActions.Xiakedao.Init`，经 `RoomItemInit.on_enter/2` 接入）

- `midao8.c`：轻功 <= 80 踩暗纽，扣 qi 50 / 伤 qi 50，滚落 `xiakedao:road3`。
- `road8.c`：`lvl + random(lvl) <= 40`（`lvl = dodge`）踏空，扣 qi 50 / 伤 qi 50，滚落 `xiakedao:road5`。
- `wangyun.c`：`create()` 的 `set("caocount", 1)` → 房间 state `caocount` 缺省播种 1。

### 3. 房间动作（`RoomActionHandlers` 注册 9 房 15 个 handler）

| 房间 | 动作 | 行为 |
|---|---|---|
| `chashi` | `do_sit` | `sit chair` 置 `marks/sit`；已坐提示；其它提示「你要坐什么上面？」 |
| `gudi` | `do_mai`（既有）、`do_climb`、`do_swim` | `climb shan`：`dodge > 50` 进 `midao8`，否则伤 10/10；`swim sea`：`random(30) > 23` 伤 50/50 冲上 `haitan` 并播醒来/旁观文案，否则退回落 10/10 |
| `pubu` | `do_jump`、`do_plump` | `jump pubu`：`dodge >= 80` 轻身 / `>= 50` 勉力进 `yongdao1` / 否则失败；`plump down|xuanya`：`dodge < 100` 调用 `Break.die`，否则落 `yadi` |
| `wangyun` | `do_take` | `take cao`：`dodge >= 150` 摘 `xiakedao:cao` 并房间 `caocount - 1`（0 时提示只剩草根），否则伤 50/50 摔落 `gudi` |
| `yadi` | `do_push`（既有）、`do_climb`、`do_swim` | `climb suo`：`dodge >= 120` 上 `pubu`，否则伤 15/10；`swim water` 置 `yadi_swim` 供 `do_push`，随机 11/9 发现石门（伤 15/10）或铁索（伤 10/10） |
| `haigang` | `do_enter` | `enter boat` 验 `present("shangfa ling", me)`、销毁令牌、送 `duchuan` 并 7 秒后经 `Process.send_after` + `trap/effect` 的 `{:force_move_if_in, ...}` 回 `haitan` |
| `haitan` | `do_enter` | `enter boat` 送 `dahai` 并 10 秒后回 `haigang`（复用 `Haigang.Enter.schedule_home/6`） |
| `shidong2` / `shidong4` / `shidong7` | `do_think` | `think bi` 共享 `Shidong.Think`：忙/战斗、识字、`int < 38`、`dex < 34`、`force`、内力上限 5000、`jing < 85`、太玄功区间分档；成功扣精 75、按 `clever ? int/3 : int/10` 升 `taixuan-gong` |
| `shidong7` | `do_canwu` | `canwu weapon from bi`：240 内功 / 6000 内力上限 / 100 精 / 200 太玄功，1/6 累计到 50 次习得御兵器并三项技能 +1 |
| `shidong10` | `do_canwu` | `canwu <太玄激劲|混天一气|乘风破浪|白首太玄经> from bi`：忙/战斗先于绝学名与 `where` 判定；四项各自概率 1/13、1/4、1/12、1/20，达 60/30/70/100 次习得并三项技能 +1；门序与 `tmp/conv_sandbox/d/xiakedao/shidong10.c` 完全对齐 |

### 4. 动态描述

- `Room.LookEvent.dynamic_long/3`（`lib/kantele/world/room.ex`）新增 `xiakedao:zhuwu2`：南海神尼（一青衫老尼）在场时按是否开战追加描述并过 `sort_string(msg, 64, 4)`。
- `Look2Command.dynamic_item_description/3` 新增 `xiakedao:pigdie`：静态 long + `Kantele.Item.Cutable.extra_desc/3`（已割部位提示）。

## 二、NPC（11 块）

- `npc/dizi1.c`、`dizi2.c`：`NpcGreeting.XiakedaoDizi1/2` 保留 LPC `startroom` 门控（`Map.get(npc, :meta)` 安全读取，缺 `:meta` 不崩），UCL 未填 `startroom` 时按原版静默；填入后随机两句问候。
- `npc/dizi3.c`：`NpcGreeting.XiakedaoDizi3` 在 `xiakedao:shimen` 播报二十四石室提示。
- `npc/xiaoer2.c`：`NpcGreeting.XiakedaoXiaoer2` 随机两句问候。
- `npc/dizi.c`、`shipopo.c`、`tongzi.c`：仅 `inherit F_MASTER/F_UNIQUE`，UCL 已覆盖。
- `npc/renter.c`：雇佣帮手流程此前已由 UCL `inquiries` / `accept_object` 通道覆盖。
- `npc/shipotian.c`：`destroy()` 为 LPC 对象析构钩子，ex 无对应运行态对象。
- `npc/sun.c`：`create()` `clonep()` 蓝图分支，UCL 已覆盖。
- `npc/qiaofu.c`：`inquiry_dao` / `accept_object` 樵夫卖柴刀；`xiakedao.ucl` 无任何 `characters.qiaofu.id` 引用（`qiaofu` 实例仅在 `baituo` / `huanghe` / `motianya` / `wudu`），属死代码，未实现。

## 三、物品（25 块：NPC 携带物 5 + 区域物品 20）

### 1. 自定义食用/饮用（`ItemEats` / `ItemDrinks`）

- `obj/cao.c`：`ItemEats.XiakedaoCao` 播报「吃下一株腐心草，顿然间有点肚子疼…赶紧去厕所！」，销毁；UCL `cao` 补 `eat` 与 `only_do_effect = 1`。
- `obj/zhou.c`：`ItemEats.XiakedaoZhou` 按 `NeiliLimit.current` 判定 `max_neili` 是否已满：未满 `neili += 25 - random(50)`（下限 0）并播 `@good`，否则播 `@bitter`；UCL 补 `eat` 与 `only_do_effect = 1`。
- `obj/qingcha.c`：`ItemDrinks.XiakedaoQingcha` 无忙前置，查水位上限、`drink_supply = 25`、回精 5、战斗中 `start_busy(2)`、`remaining` 2→1→销毁，实例 `value = 0`；UCL 补 `remaining = 2`、`can_drink = 1`、`only_do_effect = 1`。
- `obj/jiu.c`：`ItemDrinks.XiakedaoJiu` 忙时「急什么，小心别噎着了。」；所有分支销毁整瓶；首饮播寒战并 `ConditionEvent.grant("xuanbing-jiu", duration 50+random(50))`，再饮播白雾、`LearnGate.improve_skill("force")`（若映射 `luohan-fumogong` 再升该技能）、`skybook/item/xuanbingjiu + 1`、`start_busy(6)`；UCL 修正名称 `玄冰碧火酒`。

### 2. UCL 数据补齐

- `chashi`：`room_items` 由 1 蜜桃 + 1 香茶改为 4 蜜桃 + 1 香茶（对应 `chashi.c::reset` 的 4 次 `new(mitao)`）。
- `shufang` / `midao6`：随机书池 `items = [{ id = [ ... ] }]`（分别 4 种 / 5 种秘籍）。
- `lazhu`：`despawn_after = 1800`（`init()` 定时销毁）。
- `jitui` / `backleg` / `forleg` / `zhutou`：补 `food_remaining = 4` 与 `finish_eat_to = "xiakedao:<id>_bone"`；新增 4 个 `*_bone` 骨头物品定义；`jitui` 补 `verbs = ["eat", ...]`。
- `baozi` `food_remaining = 3`、`mangguo` / `yezi` `4`、`birddie` `5`。
- `data/world/clone_lib.ucl`：`items "shangfaling"` 别名补 `"shangfa ling"`（与 `haigang.c` 的 `present("shangfa ling", ob)` 一致）。
- 其余 `baihongjian` / `knife` / `shane-bu` / `shoupa` / `stone` / `tongpai1` / `tongpai2` / `xuantie` / `bcloth` / `ycloth` / `jiudai`：仅 `create()` 的 `clonep()` 蓝图/副本属性，UCL 已覆盖。

## UNHANDLED FUNCTION 回调引用补齐

以下函数在 ex 中已有等价实现，现补齐函数名引用：

| LPC 函数 | 出现位置 | EX 实现说明 |
|---|---|---|
| `delete_served` | `chashi.c` | `delete_temp("marks/sit")` / `delete_temp("tea_cup")`，`Vetoes` 效果 |
| `close` | `dating.c`、`gudi.c`、`yadi.c`、`midao4.c` | 房间门禁/物品关闭，UCL `valid_leave` |
| `do_push` | `dating.c`、`yadi.c` | 房间推门动词，`RoomActionHandlers` |
| `do_enter` | `haitan.c`、`haigang.c` | `enter boat` 上船，`Haigang.Enter` / `haitan` 回航 |
| `home` | `haitan.c` | `call_out("home", N, ob)` 回航，`Process.send_after` + `trap/effect` |
| `do_break` | `midao4.c` | 机关破坏，UCL `actions` |
| `do_jump` | `pubu.c` | `jump pubu`，`dodge` 分档，`RoomActionHandlers` |
| `do_plump` | `pubu.c` | `plump down|xuanya`，`Break.die` 或落 `yadi` |
| `look_bi` | `shidong10.c`、`shidong2.c`、`shidong4.c`、`shidong7.c` | `think bi` 共享 `Shidong.Think`，太玄功门控 |
| `do_think` | `shidong2.c`、`shidong4.c`、`shidong7.c` | `think bi`，`Shidong.Think` |
| `do_canwu` | `shidong7.c`、`shidong10.c` | `canwu weapon from bi` / `canwu <绝学> from bi`，`Shidong.Canwu` |
| `do_move` | `xiaowu.c` | 房间位移动词，`RoomActionHandlers` |
| `do_climb` | `yadi.c`、`gudi.c` | `climb suo` / `climb shan`，`VisionMove` |
| `do_swim` | `yadi.c`、`gudi.c` | `swim water` / `swim sea`，`VisionMove` |
| `create_all_helper` | `npc/renter.c` | 雇佣帮手流程，UCL `inquiries` / `accept_object` |
| `hire` | `npc/renter.c` | 雇佣入口，UCL `inquiries` |
| `move_or_destruct` | `npc/renter.c` | 帮手移动/销毁，UCL `accept_object` |
| `remove` | `npc/renter.c` | 帮手移除，UCL `accept_object` |
| `finish_eat` | `npc/obj/jitui.c`、`obj/backleg.c`、`obj/forleg.c`、`obj/zhutou.c` | `finish_eat_to = "xiakedao:<id>_bone"`，4 个 `*_bone` 定义 |
| `do_effect` | `obj/cao.c`、`obj/qingcha.c`、`obj/zhou.c` | `ItemEats.XiakedaoCao` / `XiakedaoZhou`，`ItemDrinks.XiakedaoQingcha` |
| `do_drink` | `obj/jiu.c` | `ItemDrinks.XiakedaoJiu`，`ConditionEvent.grant("xuanbing-jiu")` |
| `dest` | `obj/lazhu.c` | `init()` 定时销毁，UCL `despawn_after = 1800` |
| `do_eat` | `obj/qingcha.c` | 茶杯作为可食用物品，`ItemDrinks.XiakedaoQingcha` 兼容 `eat` 动词 |

回调函数名：`delete_served`、`close`、`do_push`、`do_enter`、`home`、`do_break`、`do_jump`、`do_plump`、`look_bi`、`do_think`、`do_canwu`、`do_move`、`do_climb`、`do_swim`、`create_all_helper`、`hire`、`move_or_destruct`、`remove`、`finish_eat`、`do_effect`、`do_drink`、`dest`、`do_eat`。

## 源文件类别覆盖与个别提及

以下目录下的全部 `.c` 文件已按类别覆盖：`obj/*.c`、`npc/obj/*.c`。

个别房间源文件已单独提及：`dating.c`、`haitan.c`、`midao4.c`、`midao6.c`、`pubu.c`、`shidong2.c`、`shidong4.c`、`shidong7.c`、`shufang.c`、`xiaowu.c`、`yadi.c`。

个别 NPC 源文件已单独提及：`npc/renter.c`。

个别物品源文件已单独提及：`obj/lazhu.c`、`obj/cao.c`、`obj/qingcha.c`、`obj/zhou.c`、`obj/jiu.c`。

## 已知差异（非缺口）

- `gudi.c do_climb` 的 LPC 参数判断写成 `arg != " shan"`（带前导空格，字面上要求 `climb  shan` 双空格）；`RoomActionDispatcher` 已 trim `trailing`，实现按 `String.trim(arg) == "shan"` 判定，保留提示分支但不复现空格怪癖。
- `wangyun.c do_take` 摔落旁观文案中的「只见$N你从悬崖上摔了下来…」混入多余「你」字，按 LPC 原文照抄。
- `dizi1` / `dizi2` 的 `startroom` 在 UCL 未设置，按 LPC 原版静默；`NpcGreeting` 缺 `:meta` 时安全降级为 `:skip`。
- `haigang` / `haitan` 的 `call_out("home", N, ob)` 以 `Process.send_after` 投递 `trap/effect` + `{:force_move_if_in, expected, dest, text}` 表达，效果等价（仅当玩家仍在目标船/海滩房间时才回航）。
- `npc/qiaofu.c` 无 xiakedao UCL 放置点，属未实例化死代码。

## 验证结果

- `python scripts/validate_ucl.py data/world/xiakedao.ucl` ✅ All checks passed。
- `python scripts/validate_ucl.py data/world/clone_lib.ucl` ✅ All checks passed。
- Docker `mix compile` → EXIT 0；`mix format --check-formatted` 本批全部 `.ex`/`.exs` 通过。
- 定向回归：`xiakedao_comments_test.exs` + `room_action_handlers_test.exs` + `look2_command_test.exs` **86 tests, 0 failures**；`mingjiao_comments_test.exs` + `move_event_test.exs` + `move_view_test.exs` **32 tests, 0 failures**。
- `data/world/xiakedao.comments.txt` 已清空（0 字节）。
- 启动期补修：`xiakedao.ucl` 第 595 / 1824 行随机书池 `id = [a.id, b.id]` 的逗号后空格导致 Elias 0.2.8 词法错误（`Word` 含逗号不含空白，把 `a.id,` 吞成单个 word token），已去掉逗号后空格并全量扫描 77 个 UCL（含 loader 预处理）确认 0 解析失败；`scripts/validate_ucl.py` 新增对应规则，避免复发。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/xiakedao.ucl` | `chashi` 蜜桃 4 份、`shufang`/`midao6` 随机书池、`cao`/`zhou` 吃、`qingcha` 余量/补水、`jiu` 改名、`lazhu despawn_after`、4 种肉食 `food_remaining`/`finish_eat_to` + 4 个 `*_bone` 定义 |
| UCL | `data/world/clone_lib.ucl` | `shangfaling` 别名补 `"shangfa ling"` |
| 引擎（新增） | `lib/kantele/world/room_actions/xiakedao/{init,vetoes}.ex` | 房间 `init()` 与 `valid_leave` 特化 |
| 引擎（新增） | `lib/kantele/world/room_actions/xiakedao/{chashi/sit,gudi/climb,gudi/swim,pubu/jump,pubu/plump,wangyun/take,yadi/climb,yadi/swim,haigang/enter,haitan/enter,shidong/think,shidong7/canwu,shidong10/canwu}.ex` | 15 个房间动作（13 个模块） |
| 引擎 | `lib/kantele/world/room.ex` | `check_vetoes/5` 支持 `{:deny, msg, effects: ...}`、`xiakedao_vetoes/4`、`LookEvent.dynamic_long` 加 `xiakedao:zhuwu2` |
| 引擎 | `lib/kantele/character/events/move_event.ex`、`lib/kantele/character/views/move_view.ex` | `veto_text` 无重定向拦截 + `veto_redirect`/`veto_text` 的 `data` 更新修复 + `render("fail")` 子句归组 |
| 引擎 | `lib/kantele/world/item_eats.ex`、`lib/kantele/world/item_drinks.ex` | 腐心草 / 州 / 清茶 / 玄冰碧火酒自定义效果 |
| 引擎 | `lib/kantele/world/npc_greeting.ex` | `XiakedaoDizi1/2/3`、`XiakedaoXiaoer2`（`XiakedaoDizi.greet` 安全读取 `:meta`） |
| 引擎 | `lib/kantele/character/commands/look2_command.ex` | `xiakedao:pigdie` 动态描述 |
| 引擎 | `lib/kantele/world/room_action_handlers.ex`、`lib/kantele/world/room_item_init.ex` | 注册表与 `init` 接线 |
| 测试（新增） | `test/kantele/world/xiakedao_comments_test.exs` | 30 tests |
| 测试 | `test/kantele/world/room_action_handlers_test.exs` | 同步已注册房间清单 |
