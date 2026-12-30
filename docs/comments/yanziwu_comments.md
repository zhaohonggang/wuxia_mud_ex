# yanziwu_comments.md — .comments.txt 迁移记录（Zone: yanziwu）

源文件：`data/world/yanziwu.comments.txt`（526 行，27 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. cuixia.c — `valid_leave`（邓百川 east 盘查）

**LPC 源**：`d/yanziwu/cuixia.c::valid_leave`：`dir != "east"` 直放；`east` 时若 `present("deng baichuan")` 则 `guarder->permit_pass(me, dir)`。

**ex 实现（本次补齐）**：`yanziwu.ucl` `rooms.cuixia` 补 `behavior = "guarded_exit"` + `behavior_config.guard_directions = ["east"]`，`characters.deng` 补 `meta.guarder = { family = "慕容世家" msgs = {} }`；由 `room.ex::check_guarders_by_direction` + `Kantele.Npc.Guarder.permit_pass/1` 复刻 `feature/guarder.c` 默认拒绝文案。

**差异**：无。

---

## 2. huanshi.c — `do_move` / `reset`（书架暗格取少林指法秘籍）

**LPC 源**：`d/yanziwu/huanshi.c::create/do_move/reset`：三种少林指法单件随机选一（`random(3)`），`random(5)==0` 置 `can_creat_book`；`move jia` 判 `marks/move` 与 `can_creat_book`，成功取单件并 `set("marks/move",1)`；`reset()` 清 `marks/move`。

**ex 实现（既有，Task #1415）**：`lib/kantele/world/room_actions/lonely_book.ex::huanshi_move/4` 以房间 state 惰性播种同分布随机数，`SingletonItems.claim/2` 表达单件语义；本次验证 UCL `rooms.huanshi.actions.move = "do_move"` 与注册完好。

**差异**：`reset()` 的清标记由房间重生周期等价承担；随机数种子按房间 state 惰性落地。

---

## 3. lanyue.c — `do_knock` / `check_pass` / `end_whisper` / `do_say`（盆景暗语）

**LPC 源**：`d/yanziwu/lanyue.c`：`knock penjing` 置 `marks/pen`、4s `check_pass` 置 `can_whisper`、再 9s `end_whisper` 清两标记；`whisper 光复大燕` 入 `huanshi`。

**ex 实现（既有，本次校对 LPC 原文）**：
- `room_actions/yanziwu/lanyue/knock.ex`：完整复刻 4s/9s 两段 `:timer.apply_after` + `trap/effect` 事件链。
- `room_actions/yanziwu/lanyue/say.ex`：此前 docstring 依据简化版 LPC，`run/3` 仅对正确暗语生效；本次对照真实 `lanyue.c` 确认 `notify_fail("你自言自语不知道在说什么！")` 等价于 `:not_handled`，答错文案差异见下。

**差异**：答错暗语时 LPC 有 `write("你悄悄地说道：“<arg>”，却没什么反应。\n")`，ex 当前放行全局 `do_say` 而不输出该句；正确暗语的三段叙事文案在 ex 中由 `Helpers.move_to` 的房间描述呈现替代。

---

## 4. pindi.c — `valid_leave`（公冶乾 east 盘查）

**LPC 源**：`d/yanziwu/pindi.c::valid_leave`：`dir == "east"` 且 `present("gongye qian")` 时 `guarder->permit_pass`。

**ex 实现（本次补齐）**：`rooms.pindi` 补 `behavior_config.guard_directions = ["east"]`，`characters.gongye` 补 `meta.guarder = { family = "慕容世家" }`。

**差异**：无。

---

## 5. qinyun.c — `valid_leave`（包不同 east 盘查）

**LPC 源**：`d/yanziwu/qinyun.c::valid_leave`：`dir == "east"` 且 `present("bao butong")` 时 `guarder->permit_pass`，否则 `::valid_leave`。

**ex 实现（本次补齐）**：`rooms.qinyun` 补 `behavior_config.guard_directions = ["east"]`，`characters.bao` 补 `meta.guarder = { family = "慕容世家" }`；`characters.feng` 虽继承 F_GUARDER，但 LPC 本房只查包不同，故不额外配置守卫。

**差异**：无。

---

## 6. shangyu.c — `do_jump` 前向声明

**LPC 源**：`d/yanziwu/shangyu.c:5` 仅 `int do_jump(string);` 声明，无 `init()` 注册、无函数体、无出口目标。

**结论**：转换器把死声明列为未处理函数；无运行时行为可移植，**非缺口**。

---

## 7. tingyu.c — `do_tan` / `play` / `mantuo`（九弦瑶琴沉船暗道）

**LPC 源**：`d/yanziwu/tingyu.c::do_tan`：`tan|play qin` → 三段 vision + `tell_object`「掉入小船」→ `move("d/yanziwu/hu")` → `call_out("mantuo", 10, ob)`；`mantuo` 播「船来到了一个不知名的地方…」并移 `hupan`。

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/yanziwu/tingyu/tan.ex` 并在 `room_action_handlers.ex` 为 `"yanziwu:tingyu"` 注册 `"do_tan"`；10 秒延时用 `:timer.apply_after/4` + `trap/effect` 下发 `{:text, ...}` 与 `{:force_move_if_in, "yanziwu:hu", "yanziwu:hupan", ""}`；`trap_event.ex` 让 `force_move_if_in` 在空文案时不发空消息。既有 `do_break`（梅花镖）不变。

**差异**：无。

---

## 8. xiaoting.c + npc/susu.c — `do_sit` / `do_tap` / `delete_served` / `serve_tea` / `valid_leave`

**LPC 源**：
- `do_sit("chair")`：已坐拒、否则 `set_temp("marks/sit",1)` 与「你找了个空位座下，等着上茶。」；
- `do_tap("desk"|"table")`：素素不在场 / 未落座 / `marks/served` 三门 → 招呼 + `susu->serve_tea(me)` + `marks/served` 5s 清除；
- `serve_tea(who)`：`can_supply`（初值及 `reset()` 补满 15）<1 抱歉，否则扣 1、地上生成 `obj/cha` + `obj/gao` 并各播一句；
- `xiaoting.valid_leave`：任意方向清 `marks/sit` / `tea_cup`；
- `susu.init`/`greeting`（1s 延迟问候）与 `yahuan.init`/`greeting` 已由 UCL `init.greet_delay` + `greetings` 覆盖。`npc/yahuan.c` 已由 UCL `characters.yahuan` 静态配置承载。

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/yanziwu/xiaoting.ex` 并注册 `"do_sit"` / `"do_tap"`；`yanziwu.ucl` `rooms.xiaoting` 补 `state = { can_supply = 15 }`；`room_leave_handlers.ex` 注册 `"yanziwu:xiaoting"` 的 `delete_temp_on_exit`（north/south/east/west 清 `marks/sit` / `tea_cup`）；5s `delete_served` 由 `:timer.apply_after/4` 驱动。

**差异**：素素是晓寒厅唯一常驻 NPC，其 `marks/served` 与 `can_supply` 落在房间 state（`Room.get_state_by_id/2`）而非 NPC 进程 temp，运行期等价；单测可用 `conn.private` 覆盖。

---

## 9. npc/azhu.c — `inquiry_tanqin` / `ask_me` / `recognize_apprentice`

**LPC 源**：`弹琴` → 两段 `message_vision`（含 `RANK_D->query_respect`）；`易容`/`易容术` → `ask_me` 门派/年龄/性别四门并写 `can_learn/azhu/pretending`；`recognize_apprentice` 仅认该 temp 且只教 `pretending`（静默 `return 0`）。

**ex 实现（本次补齐）**：
- `ask_me` 既有 `lib/kantele/npc/me_inquiries.ex::run(:azhu)` 已覆盖四门；
- `弹琴` 由 UCL `{ kind = "lpc_say" say_mode = "raw" say = [...] }` 实现，并给 `LpcSay.render/3` 增加 `{respect}` 占位替换（`Helpers.respect(nil)`）；
- `recognize_apprentice` 新增 `SectMaster` 的 `"azhu"` profile（读 `meta.temp["can_learn/azhu/pretending"]`、`allowed_skills = ["pretending"]`），UCL `characters.azhu.teach.recognize` 配置；`sect_master.ex::ensure_lf/1` 与 `skills_event.ex::learn_result/2` 支持空拒绝文案静默返回，忠实 LPC `return 0`。

**差异**：`RANK_D->query_respect` 引擎统一取「大侠」。

---

## 10–13. `npc/bao.c` / `npc/deng.c` / `npc/feng.c` / `npc/gongye.c` — `attempt_apprentice`

**LPC 源**：四家臣均为 `command("say 我们跟随慕容公子，不收徒。"); return;`。

**ex 实现（本次补齐）**：`npc/bao.c`、`npc/deng.c`、`npc/feng.c`、`npc/gongye.c` 四人 UCL 均补 `apprentice = { deny_all = true deny_msg = "我们跟随慕容公子，不收徒。" }`；`Loader.parse_apprentice/1` + `NpcShopEvent` 的 `deny_all` 分支直接回绝，不误收徒。四人同时补 `meta.guarder`（见 §1/§4/§5）。`attempt_apprentice` 由 UCL `apprentice.deny_all` 直接承载，无独立 EX 模块。

**差异**：无。

---

## 14. obj/heiyugao.c — `do_effect`（黑玉断续膏）

**LPC 源**：`only_do_effect = 1`；`receive_curing("jing", 1000)` + `receive_curing("qi", 2000)` + 私发「你只觉一股热流…」+ `destruct(this_object())`。

**ex 实现（本次补齐）**：`lib/kantele/world/item_eats.ex` 新增 `YanziwuHeiyugao.eat/4`，走 `Kantele.Feature.Damage.receive_curing/3` 真实回补被创伤削低的 `max_jing`/`max_qi`（区别于普通丹药直接加当前值），私发原文并移除背包实例；UCL `items.heiyugao.meta` 补 `only_do_effect = true`。

**差异**：无。

---

## 15–27. 其余 13 个 `obj/*.c` + `npc/obj/*.c` — `create()` / `clonep()` 静态字段

对应 `obj/{cha,dodgebook,gao}.c` 与 `npc/obj/{changjian,cloth,flower_shoe,goldring,green_cloth,necklace,pink_cloth}.c`。LPC 的 `if (clonep()) set_default_object(__FILE__); else { ... }` 中原型属性由 UCL 单份 `items.*` 承担。

**ex 实现（本次补齐字段）**：`cha.liquid_type = "water"`、`gao.food_remaining = 4`、`flower_shoe.female_only = true`、`green_cloth` / `pink_cloth` 补 `female_only = true` 与 `armor_prop = { personality = 3 }`（对应 `armor_prop/personality`）。其余 `value` / `weight` / `unit` / `material` / `armor` / `messages` / `liquid` / `book` / `medicine` 此前已在 UCL 对齐。

**差异**：ANSI 色码剥离；`clonep()` 继承语义由 `Loader` 统一实例化承担。

---

## 验收

- `mix compile` exit 0，无 yanziwu / xiaoting / tingyu / item_eats 相关警告或错误。
- `python scripts/validate_ucl.py data/world/yanziwu.ucl` 通过。
- 77 个 UCL 全量 Elias 解析：`TOTAL=77 GOOD=77 BAD=0`；`Loader.load()`：`LOAD_OK rooms=4410 zones=77 items=2189 chars=3438`，0 unresolved refs。
- 定向测试 `test/kantele/world/yanziwu_comments_test.exs`：`9 tests, 0 failures`。
- 更广回归（分批，不含已知过期 `register_comments_test.exs:128`）：comments 测试 108 tests 0 failures + handler/dispatcher 测试 73 tests 0 failures = `181 tests, 0 failures`。
- `room_action_handlers_test.exs` 精确房间列表已同步补 `yanziwu:xiaoting`。
- `data/world/yanziwu.comments.txt` 已清空；未 commit/push（待用户授权）。
