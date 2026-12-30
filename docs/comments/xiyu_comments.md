# xiyu.comments.txt 迁移记录（#54，904 行 / 57 块）

`data/world/xiyu.comments.txt` 共 904 行，57 个 LPC 源文件块（房间 26、NPC/沙虫壳 9、物品 22），已逐块对照 LPC 源码、UCL 数据和 Elixir 引擎核对。

## 一、房间（26 块）

### 1. 沙漠迷阵与天山脚下（16 块）

1. **`nanjiang.c` / `nanjiang1.c` / `nanjiang2.c` / `nanjiang3.c` `valid_leave`**：四份文件代码完全相同。新增 `Kantele.World.Trap.XiyuNanjiang`（`Trap.dispatch/3` 按 `xiyu_nanjiang(me, dir)` 分派），UCL 四房加 `valid_leave = [{ condition = "xiyu_nanjiang(me, dir)" direction = ~ message = "" }]`。逐条对齐 LPC：`!interactive(me)` 放行；`water == 0` → 「你已经感到不行了，冥冥中你觉得有人把你抬到天山脚下。\n」+ 强制送 `xiyu:shanjiao` + 昏迷 + 取消移动；`0 < water <= 20` → 「你过于缺水，眼冒金星。\n」+ `water = 0`；否则 `water -= 20`；随后 `random(2)` 为真时强制送到 `xiyu:nanjiang1..3` 之一并取消移动（迷路），否则正常移动并保留扣水副作用。
2. **`shamo.c` 及继承它的 `shamo1.c`、`shamo2.c`、`shamo3.c`、`shamo4.c`、`shamo5.c`、`shamo6.c`、`shamo7.c`、`shamo8.c`、`shamo9.c`、`shamo10.c` `valid_leave`**（11 块）：新增 `Kantele.World.Trap.XiyuShamo`（按 `xiyu_shamo(me, dir)` 分派），UCL 11 房全部挂 `valid_leave` 标记。基类 LPC：`water -= (random(2)+1)*water/20 + 5`、`food -= (random(2)+1)*food/20 + 5`（下限 0）；`qi_cost = max_qi*5/100 + random(10)`、`jing_cost = max_jing*5/100 + random(10)`；若 `qi < qi_cost || jing < jing_cost` → 不行了文案 + 送 `xiyu:shanjiao` + 昏迷 + 取消移动；否则扣 qi/jing、强制送到随机 `xiyu:shamo1..10`、播三句随机文案之一（`你顶着风沙走啊走...` / `你望着漫天遍野的黄沙...` / `你一步步的往前挪着...`）并取消移动。子房覆写：`shamo1` 走 `east` 时 `out_shamo + 1 >= 3` → `xiyu:silk4`；`shamo10` 走 `west` 时 `out_shamo - 1 <= -3` → `baituo:gebi`；达标播「你累得半死，终於走出了沙漠。\n」并强制出站，未达标计数仍保留且继续执行基类迷阵。
3. **`shanjiao.c` `valid_leave`**：新增 `Kantele.World.Trap.XiyuShanjiao`（按 `xiyu_shanjiao(me, dir)` 分派），UCL 挂标记。仅禁止**非玩家**往 `southwest` 走南疆沙漠，玩家不受限制。

### 2. 日月后洞与客店（3 块）

4. **`houdong.c` `do_move` / `do_pick` / `look_desk` / `look_pet`**：新增 `Kantele.World.RoomActions.Xiyu.Houdong`（注册为 `"xiyu:houdong"` 的 `do_move` / `do_pick`）：
   - `move desk`：非 `desk` → 「你想移动什么？」；已置 `temp("move")` → 「你已经将石桌移开了！」；未戴 `jinsi shoutao`（`combat.equipped[:hands].item_id == "xiyu:shoutao"`）→ 删 temp、播 `$N试图将石桌移开...一命呜呼了！` 并 `Break.die()`；佩戴成功置 `temp("move") = 1` 并播 `$N轻轻地将石桌移开！`。
   - `pick mu ding from desk`：参数不符 → 「你要拿什么？」；未移桌 → 「你要拿什么？桌子上没什么好拿的！」；`SingletonItems.taken?("clone_lib:swmuding")` 为真 → 「神木王鼎已经被人拿走了！看来你来晚了！」；未戴手套删 temp、播赤蝎咬死文案并 `Break.die()`；成功注册 singleton、删 temp、播取鼎文案并 `Helpers.give_item("clone_lib:swmuding")`。
   - `look_desk()`：新增 `Kantele.World.ItemDescHandlers.XiyuHoudongDesk`（UCL `item_desc.desk = { kind = "look_desk" }`），按 `temp("move")` 与 singleton 是否被取走拼接「底下露出木鼎」或「洞中空空如也」，再按 `poison` 技能 `< 160` 拼「头晕目眩，胸闷之极」或「不好，这桌子上竟涂有剧毒！」。
   - `look_pet()`：UCL 既有 `item_desc.pet` 的 `player_skill`（`family = "星宿派"`、`skill = "xingxiu-qishu"`、`min_level = 160`）已等价覆盖，无需新增。
5. **`kedian.c` `valid_leave`**：UCL `rooms.kedian.valid_leave` 两条 `rent_paid` 条件（未付房租禁止 `up`、已付房租禁止 `west`）已覆盖，本轮未改。
6. **`kedian3.c` `valid_leave`**：`RoomLeaveHandlers` 新增 `"xiyu:kedian3" => %{delete_temp_on_exit: %{"out" => ["rent_paid"]}}`，对应 `dir == "out"` 时 `delete_temp("rent_paid")`。

### 3. 丝路、天山与星宿海（7 块）

7. **`silk3.c` `do_climb`**：新增 `Kantele.World.RoomActions.Xiyu.Silk3.Climb`（注册 `"xiyu:silk3"` 的 `do_climb`，UCL 已有 `actions.climb = "do_climb"`）。`arg == "mount"` 时播 `{name}吭吃吭吃向沙山上爬去。\n`（排除行动者）、移动到 `xiyu:shashan`、再播 `{name}从沙山下爬了上来，粘了一身沙子。\n`；其它参数 `:not_handled`。
8. **`tianroad3.c` / `tianroad4.c` `do_jump`**（2 块）：新增 `Kantele.World.RoomActions.Xiyu.Tianroad.Jump`（注册 `"xiyu:tianroad3"` / `"xiyu:tianroad4"` 的 `do_jump`，UCL 已有 `jump` / `tiao` 两动词）。非 `valley` → 「你要往哪跳？」；否则播 `{npc}豫了一下，鼓气勇气，朝着对面的山崖跳了过去。\n`；`dodge < 150` → 送 `xiyu:shanjiao` + `Break.wound_qi(300)` + `Break.unconcious()` + 播坠崖 vision（排除行动者）；`dodge >= 150` → `tianroad3` 跳到 `tianroad4`、反向跳回 `tianroad3`，播 `{name}从对面的山崖上跳了过来。\n`（排除行动者）。
9. **`tianroad4.c` `create` 随机雪莲、`tianroad5.c` `create` 随机采药人、`npc/caiyaoren.c` `create` 随机雪莲**（3 块）：UCL `room_items.tianroad4`（`clone_lib:items.xuelian1`）、`room_characters.tianroad5`（`characters.caiyaoren`）、`characters.caiyaoren` 的 `loot` 已静态化，无行为缺口。
10. **`xxh2.c` `valid_leave` / `look_duilian`、`xxh6.c` `valid_leave`、`xxroad5.c` `valid_leave`**（3 块）：
    - `xxh2` / `xxroad5` 已由 UCL `behavior = "guarded_exit"` + `guard_npc = "xingxiu dizi"` / `"chuchen zi"` + `guard_directions` 覆盖；`xxh2` 对联 `look_duilian` 已由 UCL `item_desc.duilian` 静态文案覆盖。
    - `xxh6.valid_leave` 本轮重写为三条方向限定 `"in"` 的条件：非星宿派（`family/family_name != "星宿派"`）→ 「我的小妞可不是给你们邪派弟子准备的！」；`gender == "无性"` → 「您这小身板还想玩妞？」；`! query_temp("marks/花")` → 「喂，你总该意思意思吧？」。三条均按 LPC 加 `present('caihua zi', environment(me))` 前置，且 `marks/花` 由本轮 `NpcInit.Xiyu`（进屋清零）与 `XiyuCaihuaAccept`（送非钱币置 1）完整落地。

## 二、NPC 与沙虫壳（9 块）

11. **`afanti.c` `accept_object`**：UCL `characters.afanti.accept` 改为 `[{ kind = "xiyu_maolv" }]`；`Loader.parse_accept_rules/1` 白名单加入 `"xiyu_maolv"`；`GiveEvent` 注册 `{:xiyu_maolv}` → 新增 `Kantele.World.XiyuAfantiAccept`。`Room.GiveRequestEvent` 透传 `from_score`；收 `"mao lv"` 时播致谢 + `respect`，`score < 100` 加 `15 + random(15)` 阅历并私发「你的江湖阅历提高了。\n」。**原版不可达分支**：全 LPC 树无 id 为 `"mao lv"` 的对象，仍忠实实现。
12. **`bing.c` `init` / `accept_fight`**：`accept_fight` 已由 UCL `engage.fight = { accept = true msg = "大爷我正想找人杀呐，今天算你倒霉。" retaliate = true }` 覆盖；`init()` 带 `killer` 条件的玩家开战由 `Kantele.World.NpcInit.Xiyu` 实现（`CallOut.schedule(npc, ..., 1, [player_ref])` → `NpcAttack.kill_ob/2`），并在 `NpcInit.init/3` 接入 `xiyu_init?/2`。
13. **`caihua.c` `accept_object` / `greeting` / `init` / `attempt_apprentice`**：`greeting` 已由 `NpcGreeting.XiyuCaihua` 覆盖；`NpcInit.Xiyu` 补齐 `marks/花 = 0` 重置（原实现注明从略，本轮因门禁需要补全）；`attempt_apprentice` 属拜师通道既有覆盖。UCL `characters.caihua.accept` 改为 `[{ kind = "xiyu_caihua" }]`；`Loader` 白名单加入 `"xiyu_caihua"`；`GiveEvent` 注册 `{:xiyu_caihua}` → 新增 `Kantele.World.XiyuCaihuaAccept`：非星宿派播「少跟我套近乎。」；星宿派送非钱币按性别播 `kiss`/`bow` + 「想不到师姐也有这个爱好。」/「多谢师兄。」+ 两句洞内台词并置 `temp("marks/花") = 1`；送钱币播 `thank` + 「钱我有的是，你还是给我点别的什么吧。」；全分支 `return 1`。
14. **`shaonv.c` `accept_object` / `greeting` / `init`**：`greeting` 两条随机问候已由 UCL `greetings` 覆盖；`accept_object` UCL 改为 `[{ kind = "xiyu_shaonv_rent" min = 5000 }]`，`Loader` 白名单加入 `"xiyu_shaonv_rent"`，`GiveEvent` 注册 `{:xiyu_shaonv_rent}`（`rule_hit/2` 判 `is_currency?` 且 `currency_amount >= min`）→ 新增 `Kantele.World.XiyuShaonvAccept`：达标私发「多谢您啦！请上楼歇息吧。」并置 `rent_paid = 1`，其余拒收。
15. **`maimaiti.c` `greeting` / `init`**：UCL 已有 `init.greet_delay = 1`、`add_actions = ["buy", "list"]` 与两条 `greetings` 随机文案，已等价覆盖。
16. **`shachong.c` `die`**：UCL 既有 `loot = [{ id = xiyu.items.shachongke.id }]` 与 `death_msg = "{npc}冒出一股绿水，死了。\n"`，对应 LPC `message_vision` + `new(shachongke)->move(environment())`，无缺口。
17. **`shachongke.c` `create`**（`inherit ITEM`）、**`wujiang.c` `accept_fight`**（UCL `engage.fight = { accept = false msg = "老夫从不枉杀无名之人。" }`）：均已等价覆盖。

## 三、物品（22 块）

18. **`dongbula.c` `do_play`**：UCL `items.dongbula.actions = [{ verb = "play" handler = "do_play_dongbula" }]`；`ItemActionHandlers` 注册 → 新增 `Kantele.World.ItemActions.XiyuDongbula`。id 不符 `:not_handled`；未手持（`combat.equipped[:handing]`）→ 「你必须把冬不拉拿在手中。」；`Combat.busy?` → 「你现在正忙着呢。」；否则 `Combat.start_busy(..., 1)` 并随机播三段歌词之一。
19. **`horse.c` `do_ride` / `setup`**：UCL `items.horse.actions = [{ verb = "ride" handler = "do_ride_horse" }]`；注册 → 新增 `Kantele.World.ItemActions.XiyuHorse`。id 不符 `:not_handled`；已置 `marks/骑` → 「你已经骑在马上了。」；否则置 `marks/骑 = 1`、私发「你战战兢兢爬上马背。还好，别人没看出来。」、广播 `{name}翻身上马。\n`（排除行动者）。`setup()` 空实现无行为。
20. **`fire.c` `do_light`**（动词 `dian` / `light`）：UCL `items.fire.actions` 两条 verb 指向 `"do_light_fire"`，并补 `no_light = "点火折？到了黑暗的地方使用(use)就可以了。"`；注册 → 新增 `Kantele.World.ItemActions.XiyuFire`。无参 → 「你要点什么东西？」；背包/房间均无目标 → 「你身上和附近没有这样东西啊。」；目标无 `fire_to` → 「这东西看上去没什么好点的。」；否则调 `FireCommand.run(%{"item_name" => arg})`，消费实例 `fire_count` 自减，`< 1` 时移除火折并播「你把火折用完，随手扔到了一边。\n」。
21. **`shedan.c` `do_eat`**：UCL `items.shedan.actions = [{ verb = "eat" handler = "do_eat_shedan" }]`；注册 → 新增 `Kantele.World.ItemActions.XiyuShedan`。id 匹配即播「你找死啊。」并拒绝，不匹配 `:not_handled`。
22. **`sanxiaosan.c` `do_effect`**：UCL `items.sanxiaosan.name` 从占位 `"Item"` 改为 `"三笑逍遥散"`，meta 补 `poison_type = "sanxiao_poison"`、`can_pour = 1`、`can_drug = 1`、`only_do_effect = 1`；`ItemEats.handler/1` 增加 `"xiyu:sanxiaosan"` 与 `"xiyu:items.sanxiaosan"` → 嵌套模块 `XiyuSanxiaosan`。播 `{npc}仰头咽下一包{name}。\n`、置 `die_reason = "服下三笑逍遥散，死的异常幸福"`、移出物品并 `Damage.die/1`。
23. **`xxqingxin-san.c` `do_effect`**：UCL `items.xxqingxin_san.meta` 补 `only_do_effect = 1`；`ItemEats.handler/1` 增加 `"xiyu:xxqingxin_san"` 与 `"xiyu:items.xxqingxin_san"` → 嵌套模块 `XiyuQingxinSan`。播 `{npc}吃下一包{name}。\n`，若 session `conditions["xx_poison"] > 0` 则清除，移出物品。
24. 其余 17 个 `obj/*.c` 块（`bilinzhen`、`changpao`、`hamigua`、`hu`、`hulu`、`junfu`、`lianxindan`、`menghan_yao`、`nang`、`shoutao`、`tongbo`、`tonggu`、`tonghao`、`xxjiudai`、`yangrou`、`yaochu` 等）的 `# if (clonep()) → else` 全为蓝图/副本属性模板（`set_default_object(__FILE__)`），静态属性已由 UCL `items` 覆盖，无行为缺口。

## 已知差异（非缺口）

- `XiyuNanjiang` / `XiyuShamo` 的强制移动与扣水/扣qi副作用通过 `{:block, "", effects}` + `TrapEvent` 落地，渲染层 `{:trapped, ""}` 不输出额外文字（等价 LPC `notify_fail("")` 返回 0）。
- `XiyuAfantiAccept` 的 `"mao lv"` 分支在原版不可达，按原版完整实现，不发明新物品。
- `XiyuCaihuaAccept` 中 `kiss` / `bow` / `thank` 的表情文案按 LPC `emoted.o` 语义内联，未走独立的 emote 命令解析。
- 沙漠 `out_shamo` 计数写 `meta.temp`，UCL 中所有请求均由 `TrapEvent` 的 `:set_temp` 落地，与 LPC `add_temp/delete_temp` 语义一致。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/xiyu.ucl` | `houdong.item_desc.desk`；`nanjiang*`/`shamo*`/`shanjiao` 的 `valid_leave` 陷阱标记；`xxh6.valid_leave` 重写；`afanti`/`caihua`/`shaonv` accept 规则；`shachong.death_msg`（已有核对）；`dongbula`/`horse`/`fire`/`shedan` 的 `actions`；`fire.no_light`；`sanxiaosan`/`xxqingxin_san` 的 `only_do_effect` 等 meta |
| 引擎 | `lib/kantele/world/trap/xiyu_nanjiang.ex`（新增） | `nanjiang*.c::valid_leave` |
| 引擎 | `lib/kantele/world/trap/xiyu_shamo.ex`（新增） | `shamo*.c::valid_leave` |
| 引擎 | `lib/kantele/world/trap/xiyu_shanjiao.ex`（新增） | `shanjiao.c::valid_leave` |
| 引擎 | `lib/kantele/world/trap.ex` | 识别并分派三个 `xiyu_*` 陷阱 |
| 引擎 | `lib/kantele/world/room_leave_handlers.ex` | `"xiyu:kedian3"` 出房清 `rent_paid` |
| 引擎 | `lib/kantele/world/room_actions/xiyu/houdong.ex`（新增） | `do_move` / `do_pick` |
| 引擎 | `lib/kantele/world/room_actions/xiyu/silk3/climb.ex`（新增） | `do_climb("mount")` |
| 引擎 | `lib/kantele/world/room_actions/xiyu/tianroad/jump.ex`（新增） | `tianroad3`/`tianroad4` `do_jump` |
| 引擎 | `lib/kantele/world/room_action_handlers.ex` | 注册 4 个 `xiyu:*` 房间 |
| 引擎 | `lib/kantele/world/item_desc_handlers/xiyu_houdong_desk.ex`（新增） | `look_desk()` |
| 引擎 | `lib/kantele/world/item_desc_handlers.ex` | 注册 `"look_desk"` |
| 引擎 | `lib/kantele/world/xiyu_afanti_accept.ex`（新增） | `afanti.c::accept_object` |
| 引擎 | `lib/kantele/world/xiyu_caihua_accept.ex`（新增） | `caihua.c::accept_object` |
| 引擎 | `lib/kantele/world/xiyu_shaonv_accept.ex`（新增） | `shaonv.c::accept_object` |
| 引擎 | `lib/kantele/world/npc_init/xiyu.ex`（新增） | `bing.c::init` / `caihua.c::init` |
| 引擎 | `lib/kantele/world/npc_init.ex` | 接入 `xiyu_init?/2` |
| 引擎 | `lib/kantele/world/room.ex` | `GiveRequestEvent` 透传 `from_score` |
| 引擎 | `lib/kantele/character/events/give_event.ex` | 注册 `{:xiyu_maolv}` / `{:xiyu_caihua}` / `{:xiyu_shaonv_rent}` |
| 引擎 | `lib/kantele/world/loader.ex` | `parse_accept_rules/1` 白名单加入三个新 kind |
| 引擎 | `lib/kantele/world/item_actions/xiyu_{dongbula,horse,fire,shedan}.ex`（新增） | 四个物品私有动词 |
| 引擎 | `lib/kantele/world/item_action_handlers.ex` | 注册四个 handler |
| 引擎 | `lib/kantele/world/item_eats.ex` | `XiyuSanxiaosan` / `XiyuQingxinSan` + `handler/1` |
| 测试 | `test/kantele/world/xiyu_comments_test.exs`（新增） | #54 定向回归 |
| 测试 | `test/kantele/world/room_action_handlers_test.exs` | 同步已注册房间清单（含 4 个 `xiyu:*`） |

## 验收

- `python scripts/validate_ucl.py data/world/xiyu.ucl` → ✅ All checks passed。
- `mix compile` → exit 0。
- 定向回归：`test/kantele/world/xiyu_comments_test.exs` + `room_action_handlers_test.exs` → **32 tests, 0 failures**；
  更广定向批（另含 `accept_rule_plumbing_test.exs`、`item_action_dispatcher_test.exs`、
  `accept_fight_dynamic_test.exs`、`trap_bagua_test.exs`、`trap_wuxing_test.exs`、
  `trap_shaolin_gate_test.exs`、`wanjiegu_comments_test.exs`、`baituo_comments_test.exs`）→ **162 tests, 0 failures**。
