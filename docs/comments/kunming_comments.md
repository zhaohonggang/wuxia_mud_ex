# kunming_comments.md — .comments.txt 迁移记录（Zone: kunming）

源文件：`data/world/kunming.comments.txt`（500 行，24 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. kedian.c — `valid_leave`（未付房钱不得上楼）

**LPC 源**：`d/kunming/kedian.c::valid_leave`
```c
if (! me->query_temp("rent_paid") && dir == "westup")
    return notify_fail(CYN "元财对你赔笑道：这位客官，请先这里"
                       "付了钱再上楼住店。\n" NOR);
```

**ex 实现（本次补齐）**：UCL `rooms.kedian.valid_leave` 的 LPC 原文条件替换为 `kunming_kedian(me, dir)`；新增 `lib/kantele/world/trap/kunming_kedian.ex` 并在 `trap.ex` 注册 `:kunming_kedian`，按 `dir == "westup"` 与 `meta.temp["rent_paid"]` 判定。`rent_paid` 由元财收钱写入。

**差异**：ANSI 色码剥离；`$N`/`$n` 无涉及。

---

## 2. kedian1.c — `valid_leave`（下楼清除房租标记）

**LPC 源**：`d/kunming/kedian1.c::valid_leave`
```c
if (dir == "eastdown") me->delete_temp("rent_paid");
```

**ex 实现（本次补齐）**：`RoomLeaveHandlers.@specs` 增 `"kunming:kedian1" => %{delete_temp_on_exit: %{"eastdown" => ["rent_paid"]}}`，经 `MoveEvent.commit/2` 调用，与 `taishan:kedian2` / `huanghe:kedian3` / `suzhou:kedian3` 同构。

**差异**：无。

---

## 3–4. wangfu.c / xizoulang1.c — `valid_leave`（王府亲兵拦阻）

**LPC 源**：
```c
// wangfu.c
if (dir == "north" && objectp(present("qin bing", environment(me))))
    return notify_fail("亲兵拦住你说道：王府大院，闲杂人等一律回避。\n");
// xizoulang1.c
if (dir == "west" && objectp(present("qin bing", environment(me))))
    return notify_fail("亲兵拦住你说道：王爷吩咐了，没有他的允许，任何人不得进入打扰。\n");
```

**ex 实现（本次补齐）**：两间房 UCL `condition` 替换为 `kunming_qinbing_guard(me, dir)`；新增 `lib/kantele/world/trap/kunming_qinbing_guard.ex` 并在 `trap.ex` 注册 `:kunming_qinbing_guard`，按房间 id 取方向与文案，按 `present("qin bing", ...)` 检查在场 NPC（`name` / `aliases` / `meta.aliases`）。

**关键修复**：`lib/kantele/world/room.ex::check_traps/4` 原先只把房间 data struct 交给 `Trap.dispatch`，而运行期 NPC 列表挂在 `context.characters`（`Kalevala.World.Room.Private`），导致所有依赖 `room.characters` 的守卫 trap（含 #23/#33/#35 既有 trap）在真实房间进程中恒判定「亲兵不在场」。本次把带 `characters` 的只读视图传给 trap，原 room struct 仍供门/出口判定使用。

**差异**：亲兵不 `inherit F_GUARDER`，故走 trap 通道而非 `meta.guarder`，避免误激活 `check_enemy` / `kill_enemy`。

---

## 5. npc/chaxiaoer.c — `greeting` / `init`

**LPC 源**：`inherit KNOWER; inherit F_DEALER;`；`init()` 注册 `buy` / `list` 并 `call_out("greeting", 1, ob)`；`greeting()` 按 `random(2)` 两句 `RANK_D->query_respect(ob)` 台词。

**ex 实现**：`kunming.ucl` `characters.chaxiaoer` 已有 `nickname = "消息灵通"`、`goods = [yan, wan]`、`init.add_actions = ["buy", "list"]`、`init.greet_delay = 1` 及两句含 `{respect}` 的 `greetings`；`MoveEvent.greet/2` 的 `render_greeting/3` 按性别/身份/年龄展开 `{respect}`。

**差异**：`!ob || environment(ob) != environment()` 由引擎房间订阅保证；`call_out` 1 秒同步化为 `greet_delay`。

---

## 6. npc/laoban.c — `accept_object`（付 5000 文上楼）

**LPC 源**：`d/kunming/npc/laoban.c::accept_object`
```c
if (ob->query("money_id") && ob->value() >= 5000) {
    tell_object(who, CYN "元财一哈腰，说道：多谢客官，楼上请。\n" NOR);
    who->set_temp("rent_paid",1);
    return 1;
}
return 0;
```

**ex 实现（本次补齐）**：UCL `characters.laoban.accept` 首条规则由通用 `kind = "money"`（只收钱发文案、不写 temp）改为 `kind = "kunming_laoban"`；新增 `lib/kantele/world/kunming_laoban_accept.ex`，经 `loader.ex` 白名单 + `give_event.ex` 三处分发/短路/`rule_hit` 接入，回执 `%{ok: true, instance_id: ..., message: ..., temp_set: %{"rent_paid" => 1}}`，与 `KunmingKedian` / `RoomLeaveHandlers` 闭环。不足 5000 或非钱币拒收。

**差异**：`tell_object` 私发文案经 `give_character_object/result` 的 `message` 渲染，不向房间广播。

---

## 7. npc/liu.c — `unconcious` / `die` / `redeem`

**LPC 源**：`void unconcious() { die(); }`；`void die() { message_vision("\n$N死了。\n", this_object()); destruct(this_object()); }`；`int redeem(string arg);` 仅前向声明。

**ex 实现（本次补齐）**：`kunming.ucl` `characters.liu` 增 `unconcious = "die"`、`death_msg = "\n{npc}死了。\n"`（沿用 #34 的 `NonPlayerMeta.death_msg` + `CombatEvent.death_broadcast/1`）。

**差异**：`redeem` 为 LPC 空声明，无行为可移植。

---

## 8. npc/wusangui.c — `greeting` / `unconcious`

**LPC 源**：`d/kunming/npc/wusangui.c::greeting`
```c
if (stringp(startroom = query("startroom")) && find_object(startroom) == environment()) {
    say(CYN "吴三桂喝道：“什么人！居然敢擅闯本王府！”\n\n" NOR +
        HIR "只见吴三桂举手一抬，听得“轰”的一声，一团火焰从枪口窜出。\n" NOR);
    tell_object(ob, HIR "你躲避不及，只觉胸口一阵剧疼，鲜血狂涌而出！\n" NOR);
    ob->receive_wound("qi", 90);
} else
    say(CYN "吴三桂瞪着你，磨了磨牙。\n" NOR);
```
`void unconcious() { die(); }`。

**ex 实现（本次补齐）**：`npc_greeting.ex` 增 `KunmingWusangui` 模块并注册 `alias_handler("wu sangui")`（loader 给区域 NPC 生成 hash id，不能按 `"kunming:wusangui"` 命中）；默认分支 `{:say, ["吴三桂瞪着你，磨了磨牙。"]}`，`startroom` 分支返回三参 `{:say, lines, {:trap_effects, [{:text, ...}, {:wound, :qi, 90}]}}`，由 `MoveEvent.run_greeting_action/2` 下发。UCL `characters.wusangui` 增 `unconcious = "die"`。

**差异**：LPC 原文件未给吴三桂 `set("startroom")`，故实际恒走「瞪着你，磨了磨牙」，与 #26 `QuanzhouHongmao` 同；开枪分支保留在数据条件满足时自动生效。静态 `greetings` 两条保留作文档参考，运行期由 `KunmingWusangui` 接管。

---

## 9. npc/xiaoer.c — `greeting` / `init`

**LPC 源**：`init()` 注册 `buy`/`list` 并 `call_out("greeting", 1, ob)`；`greeting()` 两句 `RANK_D->query_respect(ob)` 台词。

**ex 实现**：`kunming.ucl` `characters.xiaoer` 已有 `nickname`、`goods`、`init.add_actions`、`init.greet_delay = 1`、两句含 `{respect}` 的 `greetings`。

**差异**：`call_out` 1 秒同步化为 `greet_delay`。

---

## 10–23. npc/obj/*.c — 13 件静态物品与 `yantong.c::do_fire`

| 文件 | LPC 关键属性 / 行为 | ex 落地 |
|---|---|---|
| `armor.c` | `CLOTH`、`armor 25`、weight 28000 | UCL 已有 |
| `baozi.c` | `food_remaining 3`、`food_supply 20` | **本次补齐** `meta.food_remaining = 3` |
| `changjian.c` | `init_sword(25)`、wield/unwield msg | UCL 已有 |
| `gangdao.c` | `init_blade(20)`、wield/unwield msg | UCL 已有 |
| `guanfu.c` | `CLOTH`、`armor 3`、value 5000 | UCL 已有 |
| `huasheng.c` | `food_remaining 1`、`food_supply 30` | **本次补齐** `meta.food_remaining = 1` |
| `huoqiang.c` | `init_hammer(30)`、wield/unwield msg | UCL 已有（文案含历史字面 `\n`） |
| `jitui.c` | `food_remaining 4`、`food_supply 15`、`init_hammer(1)`、`finish_eat()` → 「啃得精光的鸡腿骨头」(aliases `bone`, weight 150) | **本次补齐** `meta.food_remaining = 4`、`finish_eat_to = "kunming:jitui_bone"`、新增 `items.jitui_bone`；复用 #35 通用 `EatCommand` 变身通道 |
| `jiudai.c` | `max_liquid 15`、`liquid = alcohol/米酒/15/drunk_apply 3` | **本次补齐** `meta.max_liquid = 15` |
| `niurou.c` | `food_remaining 3`、`food_supply 60` | **本次补齐** `meta.food_remaining = 3` |
| `wan.c` | `max_liquid 4`、`liquid = tea/茶水/4/drunk_supply 0` | **本次补齐** `meta.max_liquid = 4` 与 `liquid` 块 |
| `yan.c` | `ITEM`、value 10、aliases `shui yan` | UCL 已有 |
| `yantong.c` | `STAFF`、`add_action("do_fire","fire")`、`do_fire("yan")` | **本次补齐** `actions = [{verb = "fire" handler = "do_fire_yantong"}]`；新增 `lib/kantele/world/item_actions/kunming_yantong.ex` 并注册 `item_action_handlers.ex` |

**`yantong.c::do_fire` 门序逐条对齐**：
1. `arg != "yan"` → 「你要干什么？\n」
2. `me->is_busy()` → 「慢慢吸，小心别呛着了。\n」
3. `present("shui yan", me)` 不存在 → 「你已经没有烟了。\n」
4. 广播 `$N拿起水烟筒咕咕的吸了几口，缓缓的吐出烟雾，只觉的精神好多了。\n`
5. `jing + 50`，若 `jing > max_jing * 2` 则钳到 `max_jing * 2`
6. `start_busy(2)`、`destruct(ob)`（从背包移除 `kunming:yan` 实例）

**差异**：`clonep()` / `set_default_object` 为 LPC 原型-克隆机制，ex 由 UCL 物品定义 + 实例 `item_id` 等价覆盖。

---

## 24. obj/book14_1.c — `do_tear`（撕四十二章经一取羊皮图）

**LPC 源**：`d/kunming/obj/book14_1.c::do_tear`
- 无参 → `return 0`；`arg == "book1"` → 广播「$N一下把经书撕得粉碎。\n」并 `destruct()`
- `sscanf(arg, "book1 %s", dir) == 1`：
  - `dir == "binding"`：`hasgot` 为真 → 「$N将封皮撕开,发现羊皮已经被取走了。\n」；否则依次播「$N将封皮撕开，几块羊皮掉了下来。\n」「$N先将羊皮上的地图记了下来，然后把它们烧掉了。\n」，置 `me->set("huanggong/haspi1", 1)`、实例 `hasgot = 1`
  - 其它 `dir` → 「$N一下把经书撕得粉碎。\n」并 `destruct()`

**ex 实现（本次补齐）**：UCL `items.book14_1` 增 `actions = [{verb = "tear" handler = "do_tear_book14_1"}]`；新增 `lib/kantele/world/item_actions/kunming_book.ex` 并注册 `item_action_handlers.ex`。`hasgot` 存实例 `meta["hasgot"]`，`huanggong/haspi1` 存 `PlayerMeta.put_mark/3`，撕毁分支从背包或房间移除实例。

**差异**：`huanggong/haspi1` 在 LPC 全库仅此一处写入、无下游消费端，仍按零信息丢失原则落地。

---

## 25. obj/pingfeng.c — 静态物品

**LPC 源**：`ITEM`、weight 500000、value 5000000、unit 座、大理石屏风。

**ex 实现**：`kunming.ucl` `items.pingfeng` 已有全部字段。

**差异**：`clonep()` 分支无额外逻辑。

---

## 验收

- `mix compile` exit 0；`python scripts/validate_ucl.py data/world/kunming.ucl` 通过
- 77 个 UCL 全 Elias 解析 + `Loader.load()`：`TOTAL=77 GOOD=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2189 chars=3438`
- 定向测试 `test/kantele/world/kunming_comments_test.exs`：`6 tests, 0 failures`
- 更广回归（见计划表）：`0 failures`（不含已知过期的 `register_comments_test.exs:128` 精确列表断言）
- `data/world/kunming.comments.txt` 已清空
