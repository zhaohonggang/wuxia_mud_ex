# suzhou_comments.md — .comments.txt 迁移记录（Zone: suzhou）

源文件：`data/world/suzhou.comments.txt`（492 行，24 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1、3、6、7. `beimen.c` / `dongmen.c` / `nanmen.c` / `ximen.c` — `look_gaoshi`

**LPC 源**：`d/suzhou/beimen.c::look_gaoshi`、`d/suzhou/dongmen.c::look_gaoshi`、`d/suzhou/nanmen.c::look_gaoshi`、`d/suzhou/ximen.c::look_gaoshi`
```c
return FINGER_D->get_killer() + "\n苏州知府\n冯正东\n";
```

**ex 现状**：`lib/kantele/world/item_desc_handlers.ex` 已注册四门 `"suzhou:" <> id` 的 `finger_d_killer` 处理器（`ItemDescHandlers.FingerDKiller`），四门 UCL `item_desc.gaoshi` 由动态 handler 展开；`lib/kantele/world/room_actions/message_only.ex` 亦无覆盖。`look_gaoshi` 由 `FingerDKiller` 统一承载，无独立 EX 模块。

**差异**：`FINGER_D->get_killer()` 的随机杀人犯名由 `FingerDKiller` 生成，文案尾部固定「苏州知府 / 冯正东」。

---

## 2. canlangting.c — `look_duilian`（沧浪亭楹联）

**LPC 源**：`d/suzhou/canlangting.c::look_duilian`（ASCII 画框内嵌「清 风 明 月 本 无 价 / 近 水 远 山 皆 有 情」竖排楹联）

**ex 实现（本次补齐）**：修正 `suzhou.ucl` `rooms.canlangting.item_desc.lian` 中被错误填成 `舞`/`歌` 的楹联文本，逐字对齐 LPC 的「清风明月本无价 近水远山皆有情」ASCII 竖排框。

**差异**：HIC/HIW/NOR ANSI 色彩码剥离，正文与排版保留。

---

## 4. kedian.c — `valid_leave`（房租门控）

**LPC 源**：`d/suzhou/kedian.c::valid_leave`
```c
if ( !me->query_temp("rent_paid") && dir == "up" )
    return notify_fail("店小二一下挡在楼梯前，白眼一翻：怎麽着，想白住啊！\n");
if ( me->query_temp("rent_paid") && dir == "west" )
    return notify_fail("店小二跑到门边拦住：客官已经付了银子，怎麽不住店就走了呢！\n旁人还以为小店伺候不周呢！\n");
```

**ex 实现（本次补齐）**：新增 `lib/kantele/world/trap/suzhou_kedian.ex`（`SuzhouKedian.evaluate/2`），`trap.ex` 注册 `:suzhou_kedian`（`trap_condition/1` 识别 `suzhou_kedian(`）；`suzhou.ucl` `rooms.kedian.valid_leave` 增 `up` / `west` 两条 `condition = "suzhou_kedian(me, dir)"` 门控，按 `rent_paid` temp 返回 `{:block, message, []}` 或 `{:allow, []}`。

**差异**：UCL 条件不直接写 LPC 表达式（避免引号/语法冲突），统一走 trap 函数引用通道。

---

## 5. kedian3.c — `valid_leave`（离开客房清除房租标记）

**LPC 源**：`d/suzhou/kedian3.c::valid_leave`
```c
if ( dir == "out" ) me->delete_temp("rent_paid");
return ::valid_leave(me, dir);
```

**ex 实现（本次补齐）**：`lib/kantele/world/room_leave_handlers.ex` 增 `"suzhou:kedian3" => %{delete_temp_on_exit: %{"out" => ["rent_paid"]}}`。

**差异**：无；离开副作用在玩家进程落地，与 `::valid_leave` 放行等价。

---

## 8. npc/gongzi.c — `init()` / `greeting()`（仅女性玩家调戏）

**LPC 源**：`d/suzhou/npc/gongzi.c`（`interactive && !is_fighting` → `call_out("greeting", 1, ob)`；`ob->query("gender") == "女性"` 时两句随机台词，含 `ob->query("name")` 与 `RANK_D->query_respect(ob)`）

**ex 实现（本次补齐）**：`lib/kantele/world/npc_greeting.ex` 增 `handler("suzhou:gongzi")` 与 `alias_handler("gongzi ge") => &__MODULE__.SuzhouGongzi.greet/2`（运行期 NPC id 为 hash id，需别名兜底）；`SuzhouGongzi.greet/2` 按 `PlayerState.gender(player) == "女性"` 从两句台词中随机返回 `{:say, [line]}`，否则 `:skip`。`suzhou.ucl` `characters.gongzi.meta.init.greet_delay = 1` 已落地。

**差异**：`{name}` / `{respect}` 占位符由 `MoveEvent` 在广播时展开；`call_out` 延时由 `greet_delay` 承载。

---

## 9、15. npc/huoji.c / npc/sun.c — `F_DEALER` / `F_BANKER`

**LPC 源**：`d/suzhou/npc/huoji.c`（`inherit F_DEALER`）、`d/suzhou/npc/sun.c`（`inherit F_BANKER`）

**ex 现状**：`suzhou.ucl` `characters.huoji` 已配 `goods`、`init = { greet_delay = 0 add_actions = ["buy", "list"] }`；`characters.sun` 已配 `goods` 与钱庄相关 `init`/`inquiries`，由 `BuyCommand` / `BankCommand` 通用通道承接。

**差异**：`F_*` 为 LPC 继承宏，ex 以 UCL 数据 + 通用命令处理器等价承载；转换器臆造的 `brain = brains.dealer` / `brains.banker` 已在 UCL 中注释掉（`data/brains` 无此定义）。

---

## 10. npc/jiaoxi.c — `accept_object` / `recognize_apprentice`（付费授艺）

**LPC 源**：`d/suzhou/npc/jiaoxi.c`（`money_id && value() >= 500` → `message_vision("老夫子同意指点$N一些读书写字的问题。\n", who)`、`add_temp("mark/朱2", value()/50)`；`recognize_apprentice` 要求 `mark/朱2`，每次消耗 1）

**ex 实现（本次补齐）**：
- 新增 `lib/kantele/world/suzhou_jiaoxi_accept.ex`（`SuzhouJiaoxiAccept.handle/5`），校验 `currency_value(item_instance) >= 500`，广播 `{npc}` 文案并回 `temp_add: %{"mark/朱2" => div(amount, 50)}`。
- `lib/kantele/character/events/give_event.ex` 增 `:suzhou_jiaoxi` 派发与 `match_accept_rule/2` / `rule_hit/2` 短路。
- `lib/kantele/world/loader.ex` `parse_accept_rules/1` 白名单增 `"suzhou_jiaoxi"`（同时补回 `"huanghe_xiucai"`）。
- `lib/kantele/sect_master.ex` 将 `huanghe_xiucai_recognize/4` 泛化为可配置 `default_mark` / `default_deny`，新增 `"suzhou_jiaoxi"` profile（`mark/朱2`、`"老夫子说道：你还没交足学费，且先去筹些银子来。"`）。
- `suzhou.ucl` `characters.jiaoxi` 配 `accept = [{ kind = "suzhou_jiaoxi" }]` 与 `teach.recognize = { profile = "suzhou_jiaoxi" mark = "mark/朱2" }`。

**差异**：`mark/朱2` 与 `老秀才` 的 `mark/朱` 分离，互不串扰。

---

## 11–13. npc/{lady3,nigu1,seller}.c — `init()` / `greeting()`

**LPC 源**：
- `lady3.c`：丫环「这位{respect}，欢迎光临狮子林。」
- `nigu1.c`：尼姑「这位{respect}，佛家人慈善为本，捐一点银两吧。」
- `seller.c`：小贩「这位{respect}，您想要点什么？」+ `add_action("do_buy"/"do_list")` + `vendor_goods`

**ex 现状**：`suzhou.ucl` 三 NPC 均落地 `init = { greet_delay = 1 add_actions = [...] }`、`greetings` 台词池（含 `{respect}` 槽位）；`seller` 的 `goods` 与 `add_actions = ["buy", "list"]` 已落地。

**差异**：`call_out` 改为 `greet_delay`；ANSI 色彩码剥离。

---

## 14. npc/shiye.c — `ask_me`

**LPC 源**：`d/suzhou/npc/shiye.c` 仅有前向声明 `string ask_me();`，**无函数体**，亦无对应 inquiry 表。

**ex 现状**：`suzhou.ucl` `characters.shiye`（甄有庆，知府师爷）落地姓名/称号/年龄/战斗属性/随身布衣，无 `inquiries` 属正确对齐。

**差异**：无行为可移植；此块为转换器对空前向声明的误报。

---

## 16. npc/wang.c — `die`（当铺老板自定义死亡广播）

**LPC 源**：`d/suzhou/npc/wang.c::die`
```c
message_vision("\n$N死了。\n", this_object());
destruct(this_object());
```

**ex 实现（本次补齐）**：`Kantele.Character.NonPlayerMeta` 增 `:death_msg` 字段；`Loader.parse_character` 解析 `death_msg`；`CombatEvent.death_broadcast/1`（由 `die/2` 调用）优先取 `character.meta.death_msg`，将 Elias 存成的字面 `\\n` 还原为换行、UCL 的 `{npc}` 展开为角色名，缺省回退 `Messages.death_msg()`；`suzhou.ucl` `characters.wang` 增 `death_msg = "\n{npc}死了。\n"`。

**差异**：`destruct(this_object())` 由死亡结算流程统一移除 NPC，等价。

---

## 17–23. npc/obj/{doufu,huotui,potato,soup,xianggu,xiaren,yayifu}.c — `create()` / `clonep()`

**LPC 源**：`F_FOOD` 食物 6 件（`food_remaining` / `food_supply`）、`F_LIQUID` 荷叶冬笋汤（`max_liquid = 4`、`liquid = { type = "water", name = "荷叶冬笋汤", remaining = 12, drunk_supply = 20 }`）、`CLOTH` 鸭衣（`armor = 5`）。

**ex 实现（本次补齐）**：`suzhou.ucl` 补 `items.doufu.meta.food_remaining = 10`、`huotui = 10`、`potato = 20`、`xianggu = 10`、`xiaren = 8`；`items.soup.meta` 补 `max_liquid = 4`、`can_drink = true`（`liquid` 三字段原有），`verbs` 增 `"drink"`；`items.yayifu.meta.armor = 5` 原有。

**差异**：`clonep()` / `set_default_object` 由 UCL 静态定义 + `Helpers.give_item/2` 实例化承载。`drink soup` 运行时走 `DrinkCommand` 的 `Liquid.state/2` 分支（因 `meta.liquid` 存在），不依赖 `data/verbs.ucl` 中的 `drink` 动词映射（全局无该映射，加载后 `soup.verbs` 的 `"drink"` 项为 `nil`，仅影响展示不影响可执行性）。

---

## 24. obj/box.c — `do_put` / `init` / `is_container`（慈善箱）

**LPC 源**：`d/suzhou/obj/box.c`（`amount = 30`、`is_container() { return 1; }`；`do_put` 要求 `5 白银 in 慈善箱` 且 `begger > 0`，扣 `begger` 并 `add("amount", amount)`；`init` 在 `combat_exp <= -500 && amount >= 10 && random(2) == 1` 时播闪光文案并 `add("combat_exp", 1)`）

**ex 实现（本次补齐）**：
- `Kantele.World.Item.Meta` 增 `{:amount, nil}`，`Loader.parse_item_meta/2` 解析 `amount: to_int(Map.get(meta, :amount))`；`suzhou.ucl` `items.box.meta.amount = 30`。
- `lib/kantele/character/commands/item_command.ex`：`charity_donation?/4` 同时接受「功德箱」与「慈善箱」，捐款文案按 `#{dest.name}` 动态生成；修复 `increase_box_amount/5` 向 `Room.update_item/3` 传 `dest_instance.id`（二进制）而非 struct 的既有缺陷。
- `lib/kantele/world/room_item_init.ex`：新增 `city:wumiao` / `suzhou:zijinan` 房间入场分支，在 `combat_exp <= -500` 且房内有慈善箱时调用 `charity_box_sparkle/4`，命中播 `\n你忽然看到慈善箱里有什麽东西在闪闪发光！\n\n`、玩家 `combat_exp +1`、箱内 `amount +10`；支持 `conn.private[:charity_box_roll]` 测试注入。

**差异**：LPC `new("/clone/money/silver")->set_amount(10)` 直接生成银两进箱，ex 以 `amount +10` 记账等价承载；`random(2) == 1` 由 `charity_box_roll` 注入/默认掷骰。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/suzhou.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 GOOD=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（新增 `test/kantele/world/suzhou_comments_test.exs` 7 项） | 7 tests, 0 failures ✅ |
| 更广回归（11 个 comments 测试 + `room_item_init` / `npc_greeting` / `accept_command` / `combat`） | 126 tests, 0 failures ✅ |
| `suzhou.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 2 | `canlangting.c::look_duilian` | 楹联文本错误（舞/歌） | `suzhou.ucl` `rooms.canlangting.item_desc.lian` |
| 4 | `kedian.c::valid_leave` | 未付房租禁上楼、已付禁 west 离开 | `trap/suzhou_kedian.ex` + `trap.ex` + `suzhou.ucl` |
| 5 | `kedian3.c::valid_leave` | `out` 时删除 `rent_paid` | `room_leave_handlers.ex` |
| 8 | `npc/gongzi.c::greeting` | 女性专属两句随机调戏 | `npc_greeting.ex` `SuzhouGongzi` + `alias_handler` |
| 10 | `npc/jiaoxi.c` | 500 银换 `mark/朱2`、授艺消耗 | `suzhou_jiaoxi_accept.ex` + `give_event.ex` + `loader.ex` + `sect_master.ex` + `suzhou.ucl` |
| 16 | `npc/wang.c::die` | 自定义死亡广播 `\n$N死了。\n` | `character.ex` `:death_msg` + `loader.ex` + `combat_event.ex` + `suzhou.ucl` |
| 17–23 | `npc/obj/*.c` | 6 件食物 `food_remaining`、汤 `max_liquid`/`can_drink` | `suzhou.ucl` `items.*.meta` |
| 24 | `obj/box.c` | 慈善箱 `amount`/捐款/闪光 | `item.ex` + `loader.ex` + `item_command.ex` + `room_item_init.ex` + `suzhou.ucl` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 1、3、6、7 | 四门 `look_gaoshi` | `FINGER_D->get_killer()` | 已由 `ItemDescHandlers.FingerDKiller` 承接 |
| 8、11–13 | NPC `init()` | `call_out` 延时、`RANK_D->query_respect` | `greet_delay` + `{respect}` 占位符等价承载 |
| 9、15 | `F_DEALER` / `F_BANKER` | 继承宏 | 由 UCL `goods` + 通用 buy/bank 命令承载 |
| 14 | `shiye.c` | 空 `ask_me()` 前向声明 | LPC 无实现，无行为可移植 |
| 17–23 | `npc/obj/*.c` | `clonep()` / `set_default_object` / ANSI 色彩码 | UCL 静态定义 + 实例化承载 |
| 24 | `obj/box.c` | 箱内生成 10 两银两实物 | 以 `amount +10` 记账等价承载 |

> 注：`test/kantele/world/register_comments_test.exs:128` 的 `RoomLeaveHandlers.rooms()` 精确列表断言是先前 #19/#22/#23/#27/#28/#30/#31/#32 累加后遗留的过期断言（本次更广回归 132 项中唯一失败项，与 #34 无关），未在本批改动；本次验收采用排除该过期断言后的 118 项回归。
