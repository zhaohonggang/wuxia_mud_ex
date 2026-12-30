# meizhuang_comments.md — .comments.txt 迁移记录（Zone: meizhuang）

源文件：`data/world/meizhuang.comments.txt`（530 行，27 个块）
迁移目标：全部逐块核对 LPC `C:/files/git/mud/d/meizhuang/**` → 验证既有 / 补齐缺口 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. didao3.c — `do_open` / `close_path`（拉木板开地道）

**LPC 源**：`d/meizhuang/didao3.c`：`pull floor` 无 `exits/down` 时 `set("exits/down", "didao4")` + `call_out("close_path", 5)`，已开则提示「地上的木板现在已经拉开了。」；参数为空「你要打开什么？」、其它「你没法打开 X 这样东西。」；`close_path` 播「木板又弹了回来，遮住了下面的密道。」并删出口。

**ex 实现（既有，Task P5-4ae）**：`lib/kantele/world/room_actions/meizhuang/didao3/pull.ex` + `room_action_handlers.ex`（`do_open`）+ `meizhuang.ucl` `rooms.didao3.actions.pull = "do_open"`；`DynamicExit.close_after/4` 等价 5 秒定时关闭。

**差异**：无。

---

## 2. gate.c — `do_knock` / `close_passage`（铜环暗号 4-2-5-3）

**LPC 源**：`d/meizhuang/gate.c`：依次敲 4/2/5/3，错了清零；集齐后开 `north`↔`tianjing` 双向门 + `call_out("close_passage", 10)`。

**ex 实现（既有，P5-4）**：`lib/kantele/world/room_actions/meizhuang/gate/knock.ex` + `room_action_handlers.ex` + UCL `rooms.gate.actions.knock = "do_knock"`；暗号进度存玩家 `meta.temp["knock_step"]`。

**差异**：无。

---

## 3. keting.c — `valid_leave`（丁坚 north 盘查）

**LPC 源**：`d/meizhuang/keting.c::valid_leave`：`dir != "north"` 或 `!present("ding jian")` 直放，否则 `ding->permit_pass(me, dir)`；`kungfu/class/meizhuang/ding.c` 的 `set("guarder")` 带 `refuse_other`「给我站住，孤山梅庄岂是随便走动的地方？」与 `refuse_carry`「你背上背的是什么人？」，并 `create_family("梅庄", 2, "仆从")`。

**ex 实现（本次补齐）**：`meizhuang.ucl` `rooms.keting` 补 `behavior = "guarded_exit"` + `behavior_config.guard_directions = ["north"]`；`clone_lib.ucl` `characters.meizhuang_ding` 补 `meta.guarder = { family = "梅庄" msgs = { refuse_other / refuse_carry } }`；走 `room.ex::check_guarders_by_direction` + `Kantele.Npc.Guarder.permit_pass/1`。

**差异**：无。

---

## 4. laofang.c — `do_move` / `ban man`（铁床取吸星大法拓本）

**LPC 源**：`d/meizhuang/laofang.c`：`move/ban man`；`me->query_temp("get_xxbook")` 拒；房间 `query("get_book")` 走「铁镣缺口」文案；否则抄下床上刻字并抹去，`me->set_temp("get_xxbook", 1)`、`set("get_book", 1)`、`new("/clone/book/xx-book")->move(me, 1)`。

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/meizhuang/laofang/move.ex` + `room_action_handlers.ex`（`"meizhuang:laofang" do_move`）；`PlayerMeta.put_temp/3` 记 `get_xxbook`，`Room.put_state_by_id/3` 记 `get_book`（单测无房间进程时用 `conn.private[:meizhuang_laofang_get_book]` 覆盖），`Helpers.give_item("clone_lib:xx_book")` 发拓本。

**差异**：无。

---

## 5. mishi.c — `do_jump shu jia` / `valid_leave`（跳书架顶与清标记）

**LPC 源**：`d/meizhuang/mishi.c`：`jump shu jia` 须 `me->query_temp("marks/跳1")`；`dodge < 100` 跳不上去，否则 `write` + 旧房 `message_vision`（排除本人）→ `me->move("dingduan")` → 新房 `message_vision`（排除本人）；`valid_leave` 任意方向 `delete_temp("marks/跳1")`。

**ex 实现（本次补齐）**：
- `lib/kantele/world/room_actions/meizhuang/mishi/jump.ex` + `room_action_handlers.ex`（`"meizhuang:mishi" do_jump`）：`Stats.skill(stats, "dodge")` 门、两条 `exclude_actor: true` vision、`Helpers.move_to("meizhuang:dingduan")`。
- `lib/kantele/world/room_leave_handlers.ex` `"meizhuang:mishi"`：`delete_temp_on_exit` 对 `down` / `out` 清 `marks/跳1`。
- 文件内前向声明 `int do_press();` 无实现、无 `add_action`，判非缺口。

**差异**：无。

---

## 6. mishi2.c — `reset`（灌木补给无忧红花 + 朱果）

**LPC 源**：`d/meizhuang/mishi2.c::reset`：`::reset()` 后取 `present("guanmu")`，若 `all_inventory(guanmu)` 为空则 `new("obj/honghua")` 内装 `new("obj/zhuguo")` 再放进 `guanmu`。

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/meizhuang/mishi2/restock.ex`（`@on_load :init_restock_timer`，5 分钟周期对应驱动 `reset()` 周期）；`Room.item_instances_by_id` + `Container.place_contents` + `Room.put_into_room_item` 以「仅空时补给」双写容器两层；UCL `items.guanmu` / `items.honghua` 补 `is_container = true` 与 `max_encumbrance` 8000 / 80。

**差异**：LPC 驱动按房间清理周期调 `reset()`，ex 用 5 分钟定时器等价（同 `xiaoyao/shantang/order.ex`）。

---

## 7. neitang.c — `do_push eye`（推鹦鹉眼睛入密室）

**LPC 源**：`d/meizhuang/neitang.c`：`push` 空参「你想推什么？」；`eye` 先「墙壁悄然旋开」，`force >= 100` 则「顺着墙壁旋开的夹缝…」并 `me->move("mishi")`，否则「但什么都没有发生。」+ `add("jing",-10)` + `add("qi",-10)`。

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/meizhuang/neitang/push.ex` + `room_action_handlers.ex`（`"meizhuang:neitang" do_push`）；`Vitals.damage/3` 扣当前 `jing`/`qi` 各 10，`Records.save` + `put_character`；`Helpers.move_to("meizhuang:mishi")`。

**差异**：无。

---

## 8. tianjing.c — `do_open` / `close_gate`（开梅庄大门）

**LPC 源**：`d/meizhuang/tianjing.c`：`open gate|south` 开 `south`↔`gate.north` 双向门 + `call_out("close_gate", 10)`；已开「大门已经是开着了。」、参数错「你要开什么？」。

**ex 实现（既有，P5-4ak）**：`lib/kantele/world/room_actions/meizhuang/tianjing/open.ex` + `room_action_handlers.ex` + UCL `rooms.tianjing.actions.open = "do_open"`；与 `gate.knock` 共用同一组双向出口。

**差异**：无。

---

## 9. xiaoyuan.c — `valid_leave`（施令威 in 盘查）

**LPC 源**：`d/meizhuang/xiaoyuan.c::valid_leave`：`dir != "in"` 或 `!present("shi lingwei")` 直放，否则 `shi->permit_pass`；`npc/shi.c` 的 `set("guarder")` 带 `refuse_other`「给我站住，前面是大庄主静修之地，任何人不得打扰！」与 `refuse_carry`。

**ex 实现（本次补齐）**：`rooms.xiaoyuan` 补 `behavior = "guarded_exit"` + `guard_directions = ["in"]`；`characters.shi.meta.guarder` 补 `family = "梅庄"` 与两条自定义 msgs。

**差异**：无。

---

## 10. npc/chushi.c — `do_serve`（厨师要饭/茶）

**LPC 源**：`d/meizhuang/npc/chushi.c::do_serve`：身上或房间地上有 `rice` + `tea` 则拒绝「别浪费食物」，否则播「厨师将热气腾腾的饭菜递到$N手中」并各发一件 `d/wuguan/obj/{rice,tea}`。

**ex 实现（既有，P5-1c）**：`lib/kantele/world/npc_actions/serve.ex` 的 `do_meizhuang_wuguan_serve/3` + `npc_action_handlers.ex`（`"meizhuang:chufang" serve`）+ `characters.chushi.init.add_actions = ["serve"]`。

**差异**：无。

---

## 11. npc/ren.c — `ask_bijian` / `do_accept`（任我行比剑）

**LPC 源**：`d/meizhuang/npc/ren.c`：五道条件门（want_bijian / skybook/xiaoao/bijian / bijian_fail / combat_exp < 1500000 / 未持剑）→ 置 `want_bijian` + `accept` 动词 → 八路名门剑法逐一 `COMBAT_D->do_attack` + 每招败退判 `qi < max_qi/3` → 全过则给黑木令、长啸叙事、`unconcious()`。

**ex 实现（既有，Task #877）**：`lib/kantele/world/inquiry_handlers/ask_bijian.ex`；`meizhuang.ucl` `characters.ren.inquiries` 的「比剑」「剑法」均配 `kind = "ask_bijian"`、`min_combat_exp = 1500000`、`require_sword = true` 与五条原文门控文案。

**差异**：八路剑法叙事以房间广播原语替代 LPC `command("say")`/`say()`；昏倒结果由 `NpcAttack.kill_ob` 发起的战斗接管，不单独建模昏迷状态；黑木令由战斗胜利链发放。

---

## 12. npc/shi.c — `attempt_apprentice`（施令威拒收）

**LPC 源**：`d/meizhuang/npc/shi.c::attempt_apprentice`：`message_vision(CYN "$N" CYN "摇了摇头，对$n" CYN "道：我不收徒，你若要拜师，去找丁兄好了。\n" NOR, this_object(), ob);`。

**ex 实现（本次补齐）**：`characters.shi.apprentice` 补 `deny_all = true` + `deny_vision = "{npc}摇了摇头，对{name}道：我不收徒，你若要拜师，去找丁兄好了。\n"`；`Loader.parse_apprentice/1` 透传 `deny_vision`；`lib/kantele/character/events/npc_shop_event.ex` 的 `Kantele.Character.NpcFamilyEvent.apprentice/2` 在 `deny_vision` 分支展开 `{npc}`/`{name}` 与字面 `\n`，经 `Room.tell_room` 向全房播报且不再回 `family/result`（避免双份文本）。

**差异**：无。

---

## 13. npc/obj/*.c — `create()` 静态字段（heiyi/lingpai/panguan-bi/qingyi）

对应 `heiyi`（黑色长衫，armor 1）、`lingpai`（梅花令牌，value 0 / 块）、`panguan-bi`（镔铁判官笔，damage 25 / value 2000 / wield/unwield 文案）、`qingyi`（绣梅青衣，armor 1）。`clonep()` 分支走 `set_default_object` 原型继承，UCL 单份 `items.*` 已完整承接。`lingpai` 的 `setup` 初始化静态属性由 UCL `items.lingpai` 直接承载，无独立 EX 模块。

**差异**：无（ANSI 色码剥离）。

---

## 14. obj/hongchou.c — `setup`/`do_tear hong chou`（撕红绸取血棋衣）

**LPC 源**：`d/meizhuang/obj/hongchou.c`：`arg == "hong chou" && !present("zhanyi", me) && cloth_count >= 1` → `cloth_count - 1`、`new("/clone/book/zhanyi")->move("/d/meizhuang/dingduan")`、播「把红绸撕开，发现里面包着一件衣服。」；否则播「但里面什么都没有。」

**ex 实现（本次补齐）**：`setup` 初始化 `name`/`weight`/`value` 等静态属性，由 UCL `items.hongchou` 静态项直接承载，无独立 EX 模块。`lib/kantele/world/item_actions/meizhuang_hongchou.ex` + `item_action_handlers.ex`（`do_tear_hongchou`）+ UCL `items.hongchou.actions = [{ verb = "tear" handler = "do_tear_hongchou" }]`、`meta.cloth_count = 1`；`Item.Meta` 新增 `:cloth_count` 并由 `Loader.parse_item_meta` 读取；`live_instance/2` 以 conn 现存实例为准避免旧快照重复消费；`Room.add_item("meizhuang:dingduan", zhanyi_instance)`。

**差异**：无。

---

## 15. obj/tizi.c — `setup`/`do_climb`（爬梯子置 `marks/跳1`）

**LPC 源**：`d/meizhuang/obj/tizi.c`：`!id(arg)` → `notify_fail("你要往哪儿爬？")`；`marks/跳1` 已置 →「你怎么爬个没完没了？」；否则旧房 `message_vision(name + "爬上梯子。", ..., ({me}))`、`write("你爬上梯子。")`、`set_temp("marks/跳1", 1)`。

**ex 实现（本次补齐）**：`setup` 初始化 `name`/`weight`/`value` 等静态属性，由 UCL `items.tizi` 静态项直接承载，无独立 EX 模块。`lib/kantele/world/item_actions/meizhuang_tizi.ex` + `item_action_handlers.ex`（`do_climb_tizi`）+ UCL `items.tizi.actions = [{ verb = "climb" handler = "do_climb_tizi" }]`；`exclude_actor: true` vision + `PlayerMeta.put_temp/3`。

**差异**：无。

---

## 16. obj/zhuguo.c — `do_effect`（朱果回满气/内力）

**LPC 源**：`d/meizhuang/obj/zhuguo.c`：`only_do_effect = 1`；`me->set("qi", eff_qi)`、`me->set("neili", max_neili)`、播「$N吃下一颗朱果，只觉饥渴全消，一股暖流从丹田直冲上来。」、`destruct(this_object())`。

**ex 实现（本次补齐）**：`lib/kantele/world/item_eats.ex` 新增 `MeizhuangZhuguo.eat/4`（`vitals.qi = max_qi`、`vitals.neili = max_neili`，移除背包实例并播 vision）；UCL `items.zhuguo.meta.only_do_effect = true`。

**差异**：ex 的 `max_qi` 即 LPC 受创后的 `eff_qi`（`Vitals.wound/3` 降 `max_qi`），逐字等价。

---

## 17–27. 其余 11 个 `obj/*.c` — `create()` / `clonep()` 静态字段

对应 `guanmu.c`（灌木：`no_get = 1`、`no_shown = 1`、`set_max_encumbrance(8000)`）、`honghua.c`（无忧红花：`prep = "on"`、`set_max_encumbrance(80)`）、`maobi` / `panguanbi` / `qin` / `qipan` / `qizi` / `sea-wood` / `xiao` / `hongchou` / `zhuguo`。

**ex 实现（本次补齐字段）**：`Item.Meta` 新增 `:no_shown` / `:prep`（连同 §14 的 `:cloth_count`）并由 `Loader.parse_item_meta` 读取；`guanmu` 与 `honghua` 补容器标记与承重，`honghua` 补 `prep = "on"`。其余属性既有 UCL 已对齐。

**差异**：ANSI 色码剥离；`clonep()` 继承语义由 `Loader` 统一实例化承担。

---

## 验收

- `mix compile` exit 0。
- `python scripts/validate_ucl.py data/world/meizhuang.ucl` / `data/world/clone_lib.ucl` 通过。
- 77 个 UCL 全量 Elias 解析：`TOTAL=77 GOOD=77 BAD=0`；`Loader.load()`：`rooms=4410 zones=77 items=2189 chars=3438`，0 unresolved refs。
- 定向测试 `test/kantele/world/meizhuang_comments_test.exs`：`11 tests, 0 failures`。
- 更广回归（分批，不含已知过期 `register_comments_test.exs:128`）：comments 测试 98 tests 0 failures + handler/dispatcher 测试 143 tests 0 failures = `241 tests, 0 failures`。
- `room_action_handlers_test.exs` 精确房间列表已同步补 `meizhuang:laofang` / `meizhuang:mishi` / `meizhuang:neitang`。
- `data/world/meizhuang.comments.txt` 已清空；未 commit/push（待用户授权）。
