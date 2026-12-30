# taohua_comments.md — .comments.txt 迁移记录（Zone: taohua）

源文件：`data/world/taohua.comments.txt`（518 行，27 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. chufang.c — `do_serve`（桃花岛弟子领桃花糕与醉仙茶）

**LPC 源**：`d/taohua/chufang.c::create/init/do_serve`
```c
set("ricewater", 5);
if (me->query("family/family_name") != "桃花岛")
    return notify_fail("程英微笑着说道：对不起，你不是岛上的弟子，我不能供饭。\n");
if (present("gao", this_player()))
    return notify_fail("程英笑着对你说道：喂！你吃完了再拿呀，可别浪费食物。\n");
if (present("zuixian cha", this_object()))
    return notify_fail("程英笑着对你说道：喂！你吃完了再拿呀，可别浪费食物。\n");
if (query("ricewater") > 0) {
    message_vision("程英将热气腾腾的饭菜递到$N手中，笑道：你慢用。\n", me);
    food = new("/d/taohua/obj/gao"); water = new("/d/taohua/obj/cha");
    food->move(me); water->move(me); add("ricewater", -1);
} else
    message_vision("程英对$N歉声道：对不起，吃的喝的都没了。\n", me);
```

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/taohua/chufang.ex` 并在 `room_action_handlers.ex` 注册 `"taohua:chufang"`；`taohua.ucl` `rooms.chufang` 补 `state = { ricewater = 5 }`。持物检查分别为玩家背包 `gao` 与房间地上 `zuixian cha`（`ItemDef.matches?`），成功后 `Helpers.give_item/2` 发 `taohua:gao` + `taohua:cha` 并扣房间 state。

**差异**：ANSI 色码剥离；房间 state 与 LPC 房间属性等价。

---

## 2. damen.c — `do_ride` / `taohua`（白雕飞桃花岛 → 中原）

**LPC 源**：`d/taohua/damen.c::init/do_ride/taohua`
```c
if (! arg || arg != "diao") return notify_fail("你要骑什么？\n");
if ((int)query("sb_ride")) return notify_fail("现在白雕已经被人骑走了，等会儿再来吧。\n");
if (ob->query("family/family_name") != "桃花岛") { /* 摔个鼻青脸肿 */ return 1; }
add("sb_ride", 1); /* 飞向 /d/taohua/lantian */ call_out("taohua", 1, ob);
void taohua(object ob) {
    ob->move("/d/guiyun/qianyuan");
    tell_object(ob, "\n你终于飞到了中原，白雕落了下来。\n\n");
    add("sb_ride", -1);
}
```

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/taohua/damen.ex` 并注册 `"taohua:damen"`；`taohua.ucl` `rooms.damen` 补 `state = { sb_ride = 0 }`。`call_out("taohua", 1, ob)` 由 `:timer.apply_after/4` + `trap/effect` 事件实现，落 `guiyun:qianyuan` 并释放本房 `sb_ride`；与 `guiyun:qianyuan` 构成双向航线且各自维护 `sb_ride`。

**差异**：无。

---

## 3. daojufang.c — `create()` 随机道具房摆设

**LPC 源**：`d/taohua/daojufang.c::create` 三段骰子分支（`random(5)>3` / `random(4)>2` / else），共通 `npc/yapu: 2` + `obj/zhuxiao: 1`，另随机追加 `bagua` / `xiang`。

**ex 实现（既有）**：`Loader` 对 `daojufang` 的分组掷骰已按 LPC 分支处理（`lib/kantele/world/loader.ex` §`parse_room_items` 相关注释）；`taohua.ucl` 中 `bagua` / `xiang` / `zhuxiao` 与 `yapu` 定义齐全。本次补齐 `bagua` / `xiang` 私有动词动作。

**差异**：无机制缺口。

---

## 4. dating.c — `valid_leave`（黄药师盘查）与 `item_desc["poem"]`

**LPC 源**：`d/taohua/dating.c::valid_leave`：`south`/`east` 由 `present("huang yaoshi")` 调 `guarder->permit_pass(me, dir)`；`item_desc["poem"]` 为桃花影落/碧海潮生对联 ASCII 图。

**ex 实现（既有）**：`taohua.ucl` `rooms.dating` 已配 `behavior = "guarded_exit"`、`guard_npc = "huang yaoshi"`、`guard_directions = ["south", "east"]`、`permit_module/permit_function`；对联已在 `description` 与 `item_desc` 中保留（ANSI 与换行压行属转换器呈现差异）。

**差异**：仅 ASCII 对联排版压行。

---

## 5. haitan.c — `do_enter` / `rtaohua`（乘大船回中原）

**LPC 源**：`d/taohua/haitan.c::init/do_enter/rtaohua`
```c
if (arg != "chuan") { tell_object(this_player(), "你要 enter 哪儿？\n"); return 1; }
message_vision("船夫一见有人上船，忙叫了一声：开船喽！\n", ob);
message_vision("船夫升起帆，船就向西方航行。\n", ob);
ob->move(__DIR__"dahai");
tell_object(ob, "你在海上航行了很久很久.......\n");
call_out("rtaohua", 5, ob); ob->start_busy(5);
void rtaohua(object ob) {
    if (!objectp(ob) || find_object(__DIR__"dahai") != environment(ob)) return;
    tell_object(ob, "大船终于抵达了中原的一个繁华城市。你走下船来。\n");
    ob->move("/d/quanzhou/jiaxinggang");
}
```

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/taohua/haitan.ex` 并注册 `"taohua:haitan"`；5 秒延时回调用通用 effect `{:force_move_if_in, "taohua:dahai", "quanzhou:jiaxinggang", text}`（新增于 `Kantele.Character.TrapEvent.apply_effect/3`）忠实复刻「必须仍在 `dahai`」的守卫。

**差异**：无。

---

## 6. mudi.c — `do_push` / `check_trigger` / `close_passage` / `reset`（墓碑机关）

**LPC 源**：`d/taohua/mudi.c::init/do_push/check_trigger/close_passage/reset`
- `!arg || arg == ""` → `return 0`
- 墓门已开 `exits/down` →「墓门都已经开了，你还推墓碑干嘛。」
- `arg == "bei"` →「你试著推动墓碑，发现它可以左右推动。」
- `max_neili < 1000` →「你试著推动墓碑，可怎么也推之不动。」
- `sscanf(arg, "bei %s", dir)`：`right`/`left` 各 `add("<dir>_trigger", 1)` 并调 `check_trigger()`；其余「你要将墓碑推向那个方向？」
- `check_trigger()`：左右各 3 且未开 → 开 `mudi.down → mudao`、`mudao.up → mudi`，广播阶梯开启，清计数，30 秒后 `close_passage()`
- `close_passage()`：若仍开 → 广播合拢并删两侧出口
- `reset()`：清 `left_trigger` / `right_trigger`

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/taohua/mudi.ex` 并注册 `"taohua:mudi"`；`taohua.ucl` `rooms.mudi` 补 `state = { left_trigger = 0 right_trigger = 0 }`。出口操作走 `Room.set_exit/3` / `delete_exit/2`，房间广播走 `Room.tell_room/2`，30 秒关闭由 `:timer.apply_after/4` 驱动。

**差异**：无。

---

## 7. mushi.c — `create()` 随机值

**LPC 源**：`d/taohua/mushi.c::create` 四段 `random(10)>8` / `random(100)>97` / `random(100)>98` / `random(1000)>998` 骰子分支。

**ex 实现（既有）**：`Loader` 已按 LPC 骰子处理 `mushi` 的分组生成（见 `loader.ex` §`parse_room_items` 关于 mushi 的注释）。

**差异**：无机制缺口。

---

## 8. tao0.c — `valid_leave`（桃花迷阵）

**LPC 源**：`d/taohua/tao0.c::valid_leave`：桃花岛弟子或 `qimen-wuxing >= 150` 一步出阵；否则每步 `receive_damage("qi", 15)` + `receive_wound("qi", 15)` 并播桃花瓣袭人；`north` +1、`south` -1 `taohua/steps`，达 `±30` 传送 `tao_in` / `tao_out` 并清计数。

**ex 实现（既有）**：`taohua.ucl` `rooms.tao0.valid_leave` 已用 `condition = "taohua_maze(me, dir)"` 绑定 `lib/kantele/world/trap/taohua_maze.ex`（`trap.ex` 注册 `:taohua_maze`），完整复刻分支与效果。

**差异**：无。

---

## 9. npc/chuanfu.c — `chu_hai` / `accept_object` / `goto_taohua` / `unconcious`

**LPC 源**：`d/taohua/npc/chuanfu.c`
- `inquiry["出海"] = (: chu_hai :)`：桃花岛弟子直接登船 → `taohua:dahai` + 私有航行文案 + `call_out("goto_taohua", 5, ob)` + `start_busy(5)`；其余播打量/索一两金子文案并 `set_temp("出海", 1)`
- `accept_object(who, ob)`：`!query_temp("出海")` →「无功不受禄」拒收；`money_id && value() >= 10000` → 收金、删 temp、播敬称与开船文案、移 `dahai`、旧房广播「去桃花岛？送死的事情我可不干……」、5 秒 `goto_taohua`、`start_busy(5)`、`destruct(ob)`；否则「您给的也太少了吧？」
- `goto_taohua(ob)`：若仍在 `dahai` →「大船终于停在了一个小岛边。你走下船来。」并移 `taohua:haitan`
- `unconcious() { ::die(); }`

**ex 实现（本次补齐）**：
- 新增 `lib/kantele/world/inquiry_handlers/taohua_chu_hai.ex`，注册 `inquiry_handlers.ex` 的 `"taohua_chu_hai"`；UCL `"出海"` 由 `"(: chu_hai :)"` 改为 `{ kind = "taohua_chu_hai" }`
- 新增 `lib/kantele/world/taohua_chuanfu.ex` 的 `handle/5` 与 `goto_taohua/1`；`loader.ex::parse_accept_rules/1` 白名单、`give_event.ex`（dispatch / reduce 短路 / `rule_hit`）与 `give_command.ex`（`from_temp_chuhai`）同步接入；UCL `accept` 改为 `{ kind = "taohua_chuanfu" }`，并补 `unconcious = "die"`
- `goto_taohua` / `goto_dao`：`goto_taohua` 复用 `{:force_move_if_in, "taohua:dahai", "taohua:haitan", text}`；`goto_dao` 为 `goto_taohua` 的别名/关联跳转，由 `taohua_chuanfu.ex` 统一处理。

**跨区放置修复（本次发现）**：LPC `d/quanzhou/jiaxinggang.c` 的 `objects` 放置的是 `"/d/taohua/npc/chuanfu": 1`，但 `quanzhou.ucl` 的 `room_characters "jiaxinggang"` 误配为本区 `characters.chuanfu`（「船夫」，LPC 中从未被任何房间放置），导致桃花岛老船夫从未实例化。本次改为 `{ id = taohua.characters.chuanfu.id }`，并扩展 `loader.ex::find_character_for_room/3` 在「本区 → clone_lib」之后增加跨区兜底查找。Loader 实查：`quanzhou:jiaxinggang` 老船夫 `unconcious = "die"`、`inquiries["出海"] = %{"kind" => "taohua_chu_hai"}`、`accept = ["taohua_chuanfu"]`。

**差异**：`accept_object` 中含 `$N`（玩家）的房间文案走 `Room.tell_room` 以玩家名渲染，行动者看到自己姓名而非「你」（NPC 进程发出的 vision 无法按玩家 pid 分流 `$N`）；`destruct(ob)` 由 `give_character_object/result` 的 `instance_id` 移除等价实现。

---

## 10. obj/bagua.c — `create` / `do_break`（铁八卦破阵）

**LPC 源**：`d/taohua/obj/bagua.c::do_break`：`busy`/`pending/exercising`/`exit_blocked` → `skill < 1` → `skill < 80` → 房间无 `th_buzhen` → 布阵者离线/离房直接清阵 → 非布阵者三道精力门（`max_jingli<500`/`jingli<300`/`jing<200`）→ `skill < th_pozhen*3/4` 呕血 + `receive_wound("jing",100)` + busy 3 → 布阵者袍袖一拂 busy 2 / 他人凝思破阵 + `jing-100` + `jingli-150` + busy 3 → 清阵。

**ex 实现（本次补齐）**：新增 `lib/kantele/world/item_actions/taohua_bagua.ex` 并注册 `item_action_handlers.ex` 的 `"do_break"` / `"pozhen"`；UCL `items.bagua` 补 `actions = [{ verb = "break" handler = "do_break" }, { verb = "pozhen" handler = "do_break" }]`。门控与阵法共用 `Kantele.World.RoomActions.Taohua.Formation`。

**差异**：`receive_wound("jing", 100)` 以 `jing` 扣减近似（engine `Vitals` 无独立 `eff_jing`）；`find_player` 以 `Kantele.Presence.characters()` 判定在线与同房间。

---

## 11. obj/xiang.c — `create` / `do_array` / `remove_effect`（布阵箱）

**LPC 源**：`d/taohua/obj/xiang.c::do_array`：11 道门控（busy / `skill<1` / `count<1` / `skill<120` / 无 env / `wiz_level<3` 特殊房 / `wiz_level<3` 室内 / 已有阵 / `max_jingli<800` / `jingli<500` / `jing<300`）；成功后 `count-1`、`jing-200`、`jingli-300`、busy 5、播布阵文案、保存 `org_desc/org_exits/org_cost`、写 `th_buzhen/th_zhen_owner/th_pozhen`、追加紫雾描述；按 `skill < 150` / `< 180` / 其余三档将出口改为 4 / 8 / 12 个指向自身的方向；`call_out("remove_effect", skill / 2, env)` 恢复。`remove_effect` 检查 `th_buzhen` 后恢复原描述/出口/消耗并播紫雾散去。

**ex 实现（本次补齐）**：新增 `lib/kantele/world/item_actions/taohua_xiang.ex` 与共用核心 `lib/kantele/world/room_actions/taohua/formation.ex`；`item_action_handlers.ex` 注册 `"do_array"` / `"buzhen"`；UCL `items.xiang` 补 `count = 5` 与 `actions`。

**差异**：`Room.put_state_by_id` 保存房间原字段；`message_sort` 归一为 `broadcast_vision`；`call_out` 由 `:timer.apply_after(div(skill,2)*1000, ...)` 实现。

---

## 12–27. 其余 16 件 `obj/*.c` — `create()` / `clonep()` 静态字段

对应 `baichou.c`、`baipao.c`、`baiyi.c`、`bupao.c`、`cha.c`、`cubupao.c`、`gao.c`、`huaban.c`、`jindai.c`、`mingzhu.c`、`ruanwei.c`、`shizi.c`、`shudai.c`、`taojian.c`、`yuxiao.c`、`zhuxiao.c`。LPC 的 `if (clonep()) set_default_object(__FILE__); else { ... }` 中，具体属性定义在原型上、克隆继承原型，UCL 单份 `items.*` 即对应原型。

**ex 实现（本次补齐字段）**：`taohua.ucl` 补 `cha.liquid_type = "water"`、`gao.food_remaining = 6`、`huaban.amount = 50 / base_weight = 1 / base_value = 0`、`shizi.amount = 10 / base_weight = 100 / base_value = 0`、`xiang.count = 5`；`zhuxiao.actions = [{ verb = "play" handler = "play_xiao" }]` 与既有 `item_actions/play.ex` 已连通。其余 `value` / `weight` / `unit` / `material` / `armor_prop` / `messages` / `liquid` 等此前已在 UCL 对齐。

**差异**：ANSI 色码剥离；`clonep()` 继承语义由 `Loader` 统一实例化承担。

---

## 验收

- `mix compile` exit 0，无 taohua / chuanfu 相关警告或错误。
- `python scripts/validate_ucl.py data/world/taohua.ucl`、`python scripts/validate_ucl.py data/world/quanzhou.ucl` 均通过。
- 77 个 UCL 全量 Elias 解析：`TOTAL=77 GOOD=77 BAD=0`；`Loader.load()`：`LOAD_OK rooms=4410 zones=77 items=2189 chars=3438`，0 unresolved refs。
- 定向测试 `test/kantele/world/taohua_comments_test.exs`：`8 tests, 0 failures`。
- 更广回归（分批，不含已知过期 `register_comments_test.exs:128`）：comments 测试 99 tests 0 failures + handler/dispatcher 测试 73 tests 0 failures = `172 tests, 0 failures`。
- `room_action_handlers_test.exs` 精确房间列表已同步补 `taohua:chufang` / `taohua:damen` / `taohua:haitan` / `taohua:mudi`。
- `data/world/taohua.comments.txt` 已清空；未 commit/push（待用户授权）。
