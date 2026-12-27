# guiyun_comments.md — .comments.txt 迁移记录（Zone: guiyun）

源文件：`data/world/guiyun.comments.txt`（509 行，38 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. chufang.c — `do_serve`（桃花岛弟子领粽子与香茶）

**LPC 源**：`d/guiyun/chufang.c::create/init/do_serve`
```c
set("ricewater", 5);
if (me->query("family/family_name") != "桃花岛")
    return notify_fail("厨娘道：你不是桃花岛弟子，不能拿取食物。\n");
if (present("zongzi", me) || present("tea", me))
    return notify_fail("厨娘道：吃完了再拿，别浪费食物。\n");
if (query("ricewater") > 0) {
    message_vision("厨娘连声答应，递给$N一杯香茶和一个粽子。\n", me);
    food = new(__DIR__"obj/zongzi");
    water = new("/d/wudang/obj/xiangcha");
    food->move(me); water->move(me); add("ricewater", -1);
} else
    message_vision("厨娘对$N歉声道：嗨，吃的喝的都没了。\n", me);
```

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/guiyun/chufang.ex` 并注册 `room_action_handlers.ex` 的 `"guiyun:chufang" => %{"do_serve" => ...}`；`ricewater` 存房间 state `"ricewater"`（缺省 5），发 `guiyun:zongzi` + `wudang:xiangcha` 各一件。

**差异**：ANSI 色码剥离；房间 state 与 LPC 房间属性等价；测试可经 `conn.private[:guiyun_chufang_ricewater]` 注入余量。

---

## 2. damen.c — `valid_leave`（家丁拦外客）

**LPC 源**：`d/guiyun/damen.c::valid_leave`
```c
if ((!myfam || myfam["family_name"] != "桃花岛") &&
    !me->query_temp("marks/guiyun") && dir == "in" &&
    objectp(present("jia ding", environment(me))))
    return notify_fail("家丁做了个揖，说道：尊驾与敝庄素无往来，庄主不见外客，还是请回吧。\n");
```

**ex 实现（本次补齐）**：UCL `rooms.damen.valid_leave` 改为 `condition = "guiyun_damen_guard(me, dir)"`；新增 `lib/kantele/world/trap/guiyun_guards.ex` 的 `damen/3`（`trap.ex` 注册 `:guiyun_damen_guard`），按 `meta.family.name`、`meta.temp["marks/guiyun"]`、`dir == "in"` 与运行期房间内 `jia ding` 在场判定。家丁在场由 #36 修正后的 `room.ex::check_traps/4` 注入 `context.characters` 提供。

**差异**：无。

---

## 3. huating.c — `valid_leave`（外客禁住 + 男女分厢）与 `item_desc["poem"]`

**LPC 源**：`d/guiyun/huating.c::valid_leave`
```c
if ((!myfam || myfam["family_name"] != "桃花岛") && (dir == "east" || dir == "west"))
    return notify_fail("归云庄不留外客，你不能住在这里！\n");
if (me->query("gender") != "男性" && dir == "east")
    return notify_fail("男女有别，请到对面住！\n");
if (me->query("gender") != "女性" && dir == "west")
    return notify_fail("男女有别，请到对面住！\n");
```

**ex 实现（本次补齐）**：UCL `rooms.huating.valid_leave` 三条内联 LPC 条件合并为 `condition = "guiyun_huating_guard(me, dir)"`；`GuiyunGuards.huating/2` 从 `meta.env["gender"]`（兼容 `meta.gender`）按原序三分支判定。`item_desc.poem` 已在 UCL 保留（转换器将 ASCII 诗行压成单行，属呈现排版差异）。

**差异**：诗词竖排换行被转换器压平；判定语义完全一致。

---

## 4. huayuan.c — `valid_leave`（外客禁入练功房）

**LPC 源**：`d/guiyun/huayuan.c::valid_leave`：非桃花岛且 `dir == "east"` →「归云庄不留外客，你不能往那里走！」。

**ex 实现（本次补齐）**：UCL `rooms.huayuan.valid_leave` 改为 `condition = "guiyun_huayuan_guard(me, dir)"`，`GuiyunGuards.huayuan/2` 判定。

**差异**：无。

---

## 5–6. matou.c / taihu.c — `do_yell` / `do_cross` / `do_shang` / `rjinbing` / 渡船触发链

**LPC 源**：`d/guiyun/matou.c`、`d/guiyun/taihu.c`
- `do_yell(arg)`：空参 `return 0`；`arg == "boat"` → `"船家"`；`age < 16` / `neili > 500` / 其它三条喊话分支；`arg == "船家"` 调 `check_trigger()`，否则广播回声「“<arg>~~~~~~”」。
- `do_cross()`：`dodge < 100` 随机两句拒绝；`neili < 100` 内力不足；否则扣 50 内力，广播「$N身形一晃，已然跃进太湖，只见$P脚踏清波，渐渐远去。」，私有「你顺利的到达了彼岸！」，matou→taihu / taihu→matou。
- `do_shang(arg)`（仅 matou）：`arg != "ship"` →「你要 enter 哪儿？」；否则两句群盗广播、移到 `guiyun:ship`、私有「你率船在湖上破浪前行，战旗猎猎.......」，`call_out("rjinbing", 10, ob)` 私有「战船在一阵阵喊杀声中撞上了另一艘大船。」并接通 `ship.exits.out = jinship`、`jinship.exits.out = ship`。
- `check_trigger` / `on_board` / `arrive` / `close_passage` / `reset`：四步定时渡船（15s / 20s / 20s）与 `yell_trigger` 清理。

**ex 实现（本次补齐）**：
- 新增 `lib/kantele/world/room_actions/guiyun/boat.ex`，`room_action_handlers.ex` 中 `guiyun:matou` / `guiyun:taihu` 的 `do_yell` / `do_cross` / `do_shang` 由此接管（替换此前无参数校验的 `Vehicle.Trigger` 直连）。
- `do_yell("船家")` 委托 `Vehicle.check_trigger/3`，配置取 `Vehicle.Trigger.config/1`（`guiyun:taihu` → `duchuan` → `guiyun:matou`，`guiyun:matou` → `duchuan` → `guiyun:taihu`，文案与定时逐字一致）。
- `rjinbing` 由 `:timer.apply_after(10_000, ...)` + `trap/effect` 事件下发私有文案，并 `Room.set_exit/3` 接通两船出口。
- `reset()` 清 `yell_trigger` 由 `Vehicle.close_passage/2` 删 `trigger_flag` 等价覆盖。

**差异**：`do_yell` 的 `call_out` 15/20/20 秒定时与 `Vehicle` 数据驱动一致；`$P` 在 `message_vision` 中等价 `$N`，归一为 `{npc}`；`on_board`/`arrive` 的房间广播通过 `tell_room` 下发，不依赖玩家进程。

---

## 7. qianyuan.c — `do_ride` / `taohua`（骑白雕回桃花岛）

**LPC 源**：`d/guiyun/qianyuan.c::do_ride/taohua`
```c
if (! arg || arg != "diao") return notify_fail("你要骑什么？\n");
if ((int)query("sb_ride")) return notify_fail("现在白雕已经被人骑走了，等会儿再来吧。\n");
if (ob->query("family/family_name") != "桃花岛") {
    message_vision("\n$N一跃身跨上了白雕。只见白雕仰天长唳，突然猛然一颠……\n结果$N摔了个鼻青脸肿，看来白雕对$N并不太感兴趣。\n", ob);
    return 1;
}
add("sb_ride", 1);
message_vision("\n$N一跃身跨上了白雕。只见白雕仰天长唳，突然展翅高飞。但\n看一雕一人身形渐渐缩小，终至不见。\n\n", ob);
ob->move("/d/taohua/lantian");
tell_object(ob, "\n你不断地飞呀飞，万水千山身下飘过……\n\n");
call_out("taohua", 1, ob);
// taohua: ob->move("/d/taohua/damen"); tell_object("\n你终于飞到了桃花岛，白雕落了下来。\n\n"); add("sb_ride", -1);
```

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/guiyun/qianyuan.ex` 注册 `"guiyun:qianyuan" => do_ride`；`sb_ride` 存房间 state `"sb_ride"`，`taohua()` 用 `:timer.apply_after(1000, ...)` + `trap/effect` 下发落岛文案与 `{:force_move, "taohua:damen"}` 并释放白雕。

**差异**：`call_out` 延时以定时器等价实现；`create()` 里的 `"/clone/board/guiyun_b"->foo()` 为留言板空操作，无对应 ex 行为。

---

## 8. npc/dabei.c — `check_body`（半血暴怒）与 create 随机携带

**LPC 源**：`d/guiyun/npc/dabei.c`：`chat_chance_combat = 120`、`chat_msg_combat = ({ (: check_body :) })`；`if (random(2) == 1) carry_object("/clone/book/18niou")`。`check_body()` 在 `eff_qi > max_qi * 2 / 3` 或无 `18 niou` 时返回；否则暴怒并设 `apply/attack=150`、`apply/defense=150`、`apply/armor=250`、`apply/unarmed_damage=250`、`qi/max_qi/eff_qi=4000`、`neili/max_neili=5000`、`jiali=200`、战斗台词切为 `perform strike.bei` / `recover`。

**ex 实现（本次补齐）**：UCL `characters.dabei` 补 `chat_msg_combat = ["check_body"]`；新增 `lib/kantele/npc/dabei.ex`，`combat_chat.ex` 在 `:check_body` 分支按 `character.name == "大悲老人"` 分派。`apply/*` 写入 `meta.combat.temp`，台词写入 `meta.chat_msg_combat`。

**差异**：ex `Vitals` 无 `eff_qi` 字段，以 `qi` 兼作当前气血；LPC `random(2)` 50% 携带十八泥偶简化为 UCL 静态携带（超集，保证 `check_body` 可达）。

---

## 9. npc/jiading.c — `accept_object`（书信入庄引荐）

**LPC 源**：`d/guiyun/npc/jiading.c::accept_object`：`ob->query("id") == "guiyun shuxin"` → `command("bow <id>")`、`set_temp("marks/guiyun", 1)`、「家丁说道：<敬称>原来是少庄主的朋友，快快请进。」

**ex 实现（本次补齐）**：新增 `lib/kantele/world/guiyun_jiading_accept.ex` 并接入 `Loader.parse_accept_rules/1` 白名单、`GiveEvent` 三处派发/短路/`rule_hit`；UCL `characters.jiading.accept` 改 `kind = "guiyun_jiading"`。收下 `guiyun:xin` 后回 `give_character_object/result`，写 `temp_set: %{"marks/guiyun" => 1}` 与 LPC 文案，供 `GuiyunGuards.damen/3` 放行。

**差异**：NPC `bow` 表情动作未单独建模；`RANK_D->query_respect(ob)` 对物品使用默认敬称（与 UCL 既有文案一致）。

---

## 10. npc/xiaolu.c — `ask_me` / `do_decide`（书信流程入口）

**LPC 源**：`d/guiyun/npc/xiaolu.c`：`inquiry["归云庄"] = (: ask_me :)`，`ask_me()` 置 `me->set_temp("guiyun/decide", 1)` 并返回「归云庄就是在下居处，如果<敬称>有意(decide)，我可修书一封代为引荐。」；`do_decide()` 消费标记删之、发 `npc/obj/xin` 并播 4 条文案。

**ex 实现（本次补齐）**：新增 `lib/kantele/world/inquiry_handlers/guiyun_ask_me.ex` 并注册 `inquiry_handlers.ex` 的 `"guiyun_ask_me"`；UCL `characters.xiaolu.inquiries` 改为 `{ key = "归云庄" value = { kind = "guiyun_ask_me" } }`。`do_decide` 已由 `Kantele.World.NpcActions.Decide.xiaolu/3` 实现（发 `guiyun:xin` 与四条文案）。

**差异**：无。

---

## 11–12. npc/obj/*.c 与 obj/zongzi.c — 静态物品字段

**LPC 源**：`axe.c` / `biandan.c` / `gancheng.c` / `jiandao.c` 均 `set("rigidity", 100)`；`zongzi.c` `food_remaining = 3`、`food_supply = 20`；`shortblade.c` `set_amount(18)`、末次 `value = 1000` / `material = "steel"` / `unit = "把"` / `base_unit = "柄"` / `base_weight = 300`。

**ex 实现（本次补齐）**：`guiyun.ucl` 四件武器补 `rigidity = 100`；`zongzi` 补 `food_remaining = 3`；`shortblade` 修正 `value/material/unit` 并补 `base_weight = 300` / `amount = 18`。`Item.Meta` 新增 `:base_weight` 字段，`Loader.parse_item_meta/2` 同步读取。

**差异**：`green_cloth` / `red_cloth` 的 ANSI 色码在 UCL 剥离；`xin` 的 `no_drop` 字段在 LPC 中已注释、UCL 保留（超集）。

---

## 13. 其余 F_MASTER / F_UNIQUE / F_VENDOR NPC

`fanyifei.c` / `fengliang.c` / `gaosan.c` / `hanbaoju.c` / `hanxiaoyin.c` / `kezhene.c` / `luzhengping.c` / `nanxiren.c` / `quanjinfa.c` / `seller.c` / `zhangasheng.c` / `zhucong.c` 全部继承 `F_MASTER` / `F_UNIQUE` / `F_VENDOR`，`guiyun.ucl` 已落 `characters.*` 属性、技能、问询、装备、商品与守卫配置；差异仅为转换器固有呈现层（ANSI 色码、文案压行等），无机制缺口。

---

## 验收

- `mix compile` exit 0；`python scripts/validate_ucl.py data/world/guiyun.ucl` 通过
- 77 个 UCL 全 Elias 解析 + `Loader.load()`：`TOTAL=77 GOOD=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2189 chars=3438`
- 定向测试 `test/kantele/world/guiyun_comments_test.exs`：`7 tests, 0 failures`
- 更广回归（见计划表）：`0 failures`（不含已知过期的 `register_comments_test.exs:128` 精确列表断言）
- `data/world/guiyun.comments.txt` 已清空
