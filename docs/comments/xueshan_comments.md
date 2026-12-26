# xueshan_comments.md — .comments.txt 迁移记录（Zone: xueshan）

源文件：`data/world/xueshan.comments.txt`（482 行，28 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. bieyuan.c — `valid_leave`（僧兵不得东出别院）

**LPC 源**：`d/xueshan/bieyuan.c::valid_leave`
```c
if (me->query("id") == "seng bing" && dir == "east")
        return 0;
return ::valid_leave(me, dir);
```

**ex 实现（本次补齐）**：`lib/kantele/world/trap/xueshan_bieyuan.ex` + `trap.ex` 注册 `:xueshan_bieyuan`；`xueshan.ucl` `rooms.bieyuan.valid_leave` 增 `{ condition = "xueshan_bieyuan(me, dir)" direction = "east" message = "" }`。按 `name`/`aliases` 识别 `seng bing` 与「守寺僧兵」，命中返回 `{:block, "", []}`（对应 LPC `return 0` 静默拦阻）。

**差异**：LPC 查 `id` 字段，ex 按 `name`/`aliases` 判定，运行期房间 NPC 等价。

---

## 2. cangjingge.c — `create()`（随机典籍 `COMPLEX MAPPING`）

**LPC 源**：`d/xueshan/cangjingge.c::create`
```c
string* books = ({ "/clone/book/mizong_book", "/clone/book/book-bamboo",
                   "/clone/book/book-silk", "/clone/book/book-stone",
                   "/clone/book/book-iron", "/clone/book/skin-hammer" });
set("objects", ([ books[random(sizeof(books))] : 1, ... ×3,
                   CLASS_D("xueshan")+"/daerba" : 1 ]));
```

**ex 实现（本次补齐）**：`xueshan.ucl` 增 `room_items "cangjingge"`，三条 `{ id = [clone_lib.items.mizong_book.id, clone_lib.items.book_bamboo.id, clone_lib.items.book_silk.id, clone_lib.items.book_stone.id, clone_lib.items.book_iron.id, clone_lib.items.skin_hammer.id] }` 随机选一；`Loader.parse_room_item` 每次加载各掷一次骰，与 LPC 三次独立 `random(6)` 等价；`daerba` 常驻由 `room_characters` 承载。

**差异**：LPC 允许三格重复抽到同一本书，ex 同样独立抽取，等价。

---

## 3–4. cedian1.c / cedian2.c — `valid_leave`（活佛门控）

**LPC 源**：`d/xueshan/cedian1.c`、`d/xueshan/cedian2.c::valid_leave`
```c
if ((! myfam || myfam["family_name"] != "大轮寺")
   && dir == "northup"
   && objectp(present("jiamu huofo", environment(me))))
        return notify_fail("嘉木活佛说道：尔非大轮寺弟子，不能入内。\n");
```

**ex 实现（本次补齐）**：`lib/kantele/world/trap/xueshan_family_guard.ex` + `trap.ex` 注册 `:xueshan_family_guard`；`xueshan.ucl` `rooms.cedian1` / `rooms.cedian2` 的 `valid_leave` 条件改为 `xueshan_family_guard(me, dir)`。按规则表分别校验 `northup`、门派非 `大轮寺`、房内 `jiamu huofo` / `samu huofo` 在场（别名匹配 `clone_lib.ucl` 中 `xueshan_jiamu` / `xueshan_samu`），命中返回对应 `notify_fail` 文案。

**差异**：活佛未 `inherit F_GUARDER`，故走 trap 通道而非 `meta.guarder`，避免误激活守卫杀敌/携带盘查。

---

## 5. chanshi.c — `do_turn` / `close`

**LPC 源**：`d/xueshan/chanshi.c::do_turn` / `close`

**ex 现状**：`lib/kantele/world/room_actions/xueshan/chanshi/turn.ex` 已实现 `turn lunpan` 参数校验（`你要转动什么？`）、广播「{npc}使劲转动轮盘，地面忽然「喀喀喀」现出一个洞口。」、开 `down` → `xueshan:midao`、`Trigger.reveal/7` 8 秒后广播闭洞文案并撤除出口；`room_action_handlers.ex` 已注册 `"xueshan:chanshi" => %{"do_turn" => ...}`。

**差异**：`call_out("close", 8)` 改引擎 `:timer.apply_after`，语义等价。

---

## 6. shanmen.c — `valid_leave`（葛伦布把守 north）

**LPC 源**：`d/xueshan/shanmen.c::valid_leave`
```c
if (dir != "north" || ! objectp(glb = present("ge lunbu", this_object())))
        return ::valid_leave(me, dir);
return glb->permit_pass(me, dir);
```

**ex 实现（本次补齐）**：`xueshan.ucl` `rooms.shanmen` 增 `behavior = "guarded_exit"` + `behavior_config = { guard_npc = "ge lunbu" guard_directions = ["north"] permit_module = "Kantele.Npc.Guarder" permit_function = "permit_pass" }`；`clone_lib.ucl` `characters.xueshan_gelunbu`（葛伦布）增 `meta.guarder = { family = "大轮寺" msgs = { refuse_other = "..." refuse_carry = "..." } }`，对应 `kungfu/class/xueshan/gelunbu.c` 的 `inherit F_GUARDER` 自定义拒绝文案。

**差异**：`guard_npc` 为描述性字段，运行期 `Room.check_guarders_for_dir/3` 扫描房间内带 `meta.guarder` 的 NPC，效果等价。

---

## 7. shenghu.c — `valid_leave`（圣湖迷阵）

**LPC 源**：`d/xueshan/shenghu.c::valid_leave`（本门/血刀 1 步，外门 5 步 + 扣精 5 创精 5 + 迷乱 vision；`east` +1、`south` -1；到 `±total_steps` 时 `move` 到 `hubian1`/`tulu3` 并返 `-1`）

**ex 实现（本次补齐）**：`lib/kantele/world/trap/xueshan_shenghu.ex` + `trap.ex` 注册 `:xueshan_shenghu`；`xueshan.ucl` `rooms.shenghu.valid_leave` 增 `{ condition = "xueshan_shenghu(me, dir)" direction = ~ message = "雾气散开，你的眼前豁然开朗起来。" }`。副作用用 `{:damage, "jing", 5}`、`{:wound, "jing", 5}`、`{:vision, ...}`、`{:set_temp/delete_temp, "taohua/steps", ...}`、`{:force_move, ...}` 经 `trap/effect` 落地，越界返回 `{:block, @escape_msg, effects}` 阻断常规移动。

**差异**：LPC `!userp(me)` 分支不涉及玩家；`message_vision` 的 `{npc}` 占位符由 `Helpers.broadcast_vision` 展开。

---

## 8. npc/seng-bing1.c — `init()`（三级警告与开战）

**LPC 源**：`d/xueshan/npc/seng-bing1.c::init`
```c
if (interactive(ob) && ! environment(ob)->query("no_fight")
   && ((fam=ob->query("family")) && fam["family_name"] != "大轮寺"))
{
    if (! ob->query_temp("warned")) { say 你是谁？…; say 快给我速速离开…; ob->set_temp("warned", 1); }
    else if (ob->query_temp("stay") < 30) { say 喂，叫你离开…; ob->add_temp("stay", 1); }
    else { say 天堂有路你不走…; me->set_leader(ob); remove_call_out("kill_ob"); call_out("kill_ob", 1, ob); }
}
```

**ex 实现（本次补齐）**：`lib/kantele/world/npc_init.ex` 增 `seng_bing1_init?/2`、`trigger_seng_bing1_init/2`、`schedule_seng_bing1_kill/2`、`seng_bing1_kill_ob/2`：以 `warned`/`stay` temp 计数驱动三次台词，`CallOut.schedule(..., 1, [NpcAttack.ref(player)])` 1 秒后 `kill_ob`；门派 `大轮寺` 或 `no_fight` 房间直接 `:skip`。

**差异**：`call_out("kill_ob", 1, ob)` 改 `CallOut.schedule` + `NpcAttack.kill_ob`，语义等价。

---

## 9. npc/turou.c — `create()`（野兔肉 `F_FOOD`）

**LPC 源**：`d/xueshan/npc/turou.c`（`food_remaining = 4`、`food_supply = 50`）

**ex 实现（本次补齐）**：`xueshan.ucl` `items.turou.meta` 补 `food_remaining = 4`（原有 `food = 50`），由 `EatCommand.eat_food/5` + `Consumable.count/3` 逐口扣减、4 口后销毁实例。

**差异**：`clonep()` / `set_default_object` 由 UCL 静态定义 + 实例化承载。

---

## 10. npc/xiaoer2.c — `init()` / `greeting()`

**LPC 源**：`d/xueshan/npc/xiaoer2.c`（`interactive && !is_fighting` → `call_out("greeting", 1)`；`switch(random(2))` 两句欢迎词 + `RANK_D->query_respect`；`add_action("do_buy"/"do_list")`）

**ex 现状**：`xueshan.ucl` `characters.xiaoer2` 已落地 `init = { greet_delay = 1 add_actions = ["buy", "list"] }`、`greetings` 两句（以 `{respect}` 承接称谓），`goods = [niupidai, qingke_m]`、`carry = [cloth]`。

**差异**：`call_out` 延时由 `greet_delay` 承载；`{respect}` 由引擎称谓槽位展开。

---

## 11–25、27–28. obj/{b-jiasha, c-jiasha, falun, gangchu, gushan, jinlun, mugun, nailao, niupidai, p-jiasha, qingke-m, r-jiasha, senggun, sengmao, y-jiasha, yinlun}.c — `create()` / `clonep()`

**LPC 源**：`d/xueshan/obj/*.c`（16 个静态物品 + `clonep()` 分支）

**ex 现状**：`xueshan.ucl` `items.*` 16 项全部落地（名称/别名/描述/重量/价值/单位/装备或液体属性）；`niupidai` 的 `F_LIQUID` 落为 `max_liquid = 10`、`liquid = { type = "suyou cha" name = "酥油茶" remaining = 10 drunk_supply = 20 }`。

**差异**：`clonep()` / `set_default_object` 无独立克隆去重层，由 UCL 静态定义 + `Helpers.give_item/2` 实例化承载。

---

## 13. obj/cha.c — `do_effect`（奶茶五口饮尽）

**LPC 源**：`d/xueshan/obj/cha.c::create` / `do_effect`（`remaining = 5`、`drink_supply = 60`、`only_do_effect = 1`、`can_drink = 1`；水满拒服；`set("value", 0)`、`add("water", 60)`、`receive_heal("qi", 50)`、`add("remaining", -1)`；有剩余播「端起奶茶…」、归零播「一饮而尽」并 `destruct`）

**ex 实现（本次补齐）**：`lib/kantele/world/item_drinks.ex` 增 `XueshanCha.drink/4`（派发键 `xueshan:cha` / `xueshan:items.cha`），`xueshan.ucl` `items.cha.verbs` 增 `"drink"`，`meta` 补 `remaining = 5` / `drink_supply = 60` / `only_do_effect = true` / `can_drink = true`。`DrinkCommand` 先走 `ItemDrinks.drink/4`，水满返回「你已经喝太多了，再也灌不下一滴水了。」；其余分支经 `Damage.receive_heal(:qi, 50)` 回气、`Consumable.put_count/3` 扣余量、`< 1` 时移除背包实例并播最后一口 vision。

**差异**：`LPC only_do_effect` 依赖 `DrinkCommand` 自定义派发键；ex 通过 `ItemDrinks` 按物品定义 id 精确派发。

---

## 26. obj/xuelian.c — `do_effect`（天山雪莲）

**LPC 源**：`d/xueshan/obj/xuelian.c::do_effect`
```c
if ((int)me->query("eff_qi") >= (int)me->query("max_qi"))
        return notify_fail("你现在不用吃这宝贝！\n");
me->receive_curing("qi", 200);
message_vision("$N小心地吃下一株雪莲，顿时觉得神清气爽了不少！\n", me);
destruct(this_object());
```

**ex 实现（本次补齐）**：`xueshan.ucl` `items.xuelian.meta` 补 `only_do_effect = true`、`effect = { kind = "pill" full_vital = "qi" full_text = "你现在不用吃这宝贝！" vision_text = "{npc}小心地吃下一株雪莲，顿时觉得神清气爽了不少！\n" stack = true }`（原有 `medicine = { qi = 200 }` 保持），由 `EatCommand.eat_pill/5` + `Kantele.Item.Effect.Pill` 执行满状态拒服、回血 200、广播与销毁实例。

**差异**：LPC 满血判定用 `eff_qi`，ex `Vitals` 以 `qi` 承载；UCL 字符串不写 `\\n` 以避免字面反斜杠-n。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/xueshan.ucl` / `clone_lib.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 GOOD=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（新增 `test/kantele/world/xueshan_comments_test.exs` 7 项） | 7 tests, 0 failures ✅ |
| 更广回归（含 #27–#33、handler 注册表、serve、guarder） | 96 tests, 0 failures ✅ |
| `xueshan.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 1 | `bieyuan.c::valid_leave` | 僧兵不得东行（静默拦阻） | `trap/xueshan_bieyuan.ex` + `trap.ex` + `xueshan.ucl` |
| 2 | `cangjingge.c::create` | 6 选 1 ×3 随机典籍 | `xueshan.ucl` `room_items "cangjingge"` |
| 3–4 | `cedian1.c` / `cedian2.c::valid_leave` | 活佛门控与专属拒绝文案 | `trap/xueshan_family_guard.ex` + `trap.ex` + `xueshan.ucl` |
| 6 | `shanmen.c::valid_leave` | 葛伦布把守 `north` | `xueshan.ucl` `rooms.shanmen` + `clone_lib.ucl` `xueshan_gelunbu.meta.guarder` |
| 7 | `shenghu.c::valid_leave` | 圣湖 1/5 步迷阵、扣精创精与传送 | `trap/xueshan_shenghu.ex` + `trap.ex` + `xueshan.ucl` |
| 8 | `npc/seng-bing1.c::init` | 三级警告与 1 秒后 `kill_ob` | `npc_init.ex` |
| 9 | `npc/turou.c::create` | `food_remaining = 4` | `xueshan.ucl` `items.turou.meta` |
| 13 | `obj/cha.c::do_effect` | 奶茶 5 口补水 60 回气 50 | `item_drinks.ex` `XueshanCha` + `xueshan.ucl` `items.cha` |
| 26 | `obj/xuelian.c::do_effect` | 满血拒服 + 回血 200 + 广播 | `xueshan.ucl` `items.xuelian.meta.effect` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 1 | `bieyuan.c` | `id` 判定 → `name`/`aliases` | 运行期 NPC 无独立 `id` 字段，语义等价 |
| 5、8 | `chanshi.c` / `seng-bing1.c` | `call_out` 延时 | `:timer.apply_after` / `CallOut.schedule` 等价承载 |
| 7、26 | `shenghu.c` / `xuelian.c` | `!userp` / `eff_qi` | 玩家不必判 `userp`；`Vitals` 以 `qi` 承载 |
| 10–25、27–28 | `npc/xiaoer2.c`、`obj/*.c` | `clonep()` / `set_default_object` / ANSI 色彩码 | UCL 静态定义 + 实例化承载；色彩码剥离、正文保留 |
