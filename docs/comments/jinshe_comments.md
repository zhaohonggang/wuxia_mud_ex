# jinshe 区 .comments.txt 迁移记录

来源文件：`data/world/jinshe.comments.txt`
Zone：`jinshe`

迁移说明：该文件共 8 个 LPC 源文件块（shanbi.c、shandong.c、yongdao2.c、obj/bigbox.c、obj/jinshe-jian.c、obj/jinshe-zhui.c、obj/skeleton.c、obj/smallbox.c）。全部已在 ex 中等价实现。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：shanbi.c（do_break，砸开堵住的山洞）

- **LPC 源文件**：`C:/files/git/mud/d/jinshe/shanbi.c`
- **原注释内容**：
  - `if (arg != "dong")` → 无后续（arg != "dong" 时返回失败提示）
  - `if (me->query("neili") < 100)` → `message_vision(HIY '结果只听一声闷哼，$N被土层的反弹力震得眼前一黑....\n'NOR, me);` —— 内力不足时砸墙失败，震晕玩家
- **UNHANDLED FUNCTION**：`close`、`do_break`
- **ex 实现位置**：
  - `data/world/jinshe.ucl` 第 5-23 行：`rooms "shanbi"` 块，`actions = { break = "do_break" }`
  - `lib/kantele/world/room_actions/jinshe/shanbi/break.ex`：`Kantele.World.RoomActions.Jinshe.Shanbi.Break` 实现 `do_break`，基于 `Break` 共享原语（内力门控、砸开出口、定时关）
  - `lib/kantele/world/room_action_handlers.ex` 第 326-328 行：`"jinshe:shanbi" => %{"do_break" => {Kantele.World.RoomActions.Jinshe.Shanbi.Break, :run}}`
- **判定**：`do_break` 已全部实现 ✅

---

## 块 2：shandong.c（do_think 领悟金蛇剑法 / do_pull 拔金蛇剑）

- **LPC 源文件**：`C:/files/git/mud/d/jinshe/shandong.c`
- **原注释内容**：
  - `do_think`（`think map`）：
    - `if (arg != "map")` → `notify_fail("你要琢磨什么？\n")`
    - `if (! ob->can_improve_skill("jinshe-jian"))` → `message_vision("$N的实战经验不足，无法领悟石壁内容。\n", ob)`
    - `if (ob->query("jing") < 20)` → `message_vision("$N太累了，现在无法领悟石壁内容。\n", ob)`
    - `if (c_skill > 50)` → `message_vision("$N觉得石壁内容太肤浅了。\n", ob)`
    - `if (! SKILL_D("jinshe-jian")->valid_learn(ob))` → `return 0`（静默拒绝）
    - 否则 → `message_vision("$N面对着石壁静思良久，对金蛇剑法似有所悟。\n", ob)`；`ob->improve_skill("jinshe-jian", 1 + random(ob->query("int")))`；`ob->receive_damage("jing", 15)`
  - `do_pull`（`pull sword` / `ba sword`）：
    - `if (arg != "sword")` → `notify_fail("你要拔什么？\n")`
    - `if (query("sword_count") < 1)` → `notify_fail("剑好象已经被人拔走了。\n")`
    - `if (me->query("neili") < 2000 || me->query_str() < 40)` → `message_vision("$N好奇心起，握住剑柄向外一拔，却是纹丝不动，竟似铸在石里一般。\n", me)`；`me->set("neili", 0)`
    - `find_object/load_object(SWORD)` → `ob->move(me)`；`message_vision("$N紧紧握住剑柄，潜运内力，嗤的一声响，拔了出来，剑柄下果然连有剑身。\n", me)`；`me->add("neili", -1500)`；`add("sword_count", -1)`
- **UNHANDLED FUNCTION**：`do_pull`、`do_think`
- **ex 实现位置**：
  - `data/world/jinshe.ucl` 第 30-56 行：`rooms "shandong"` 块，`actions = { ba = "do_pull", pull = "do_pull", think = "do_think" }`
  - `lib/kantele/world/room_actions/jinshe/shandong.ex`：`Kantele.World.RoomActions.Jinshe.Shandong`，`run/2` 分发 `think` → `do_think/4`、`pull/ba` → `do_pull/3`
    - `do_think`：`LearnGate.can_improve_skill?/2` 门控、`jing < 20` 门控、`c_skill > 50` 门控、`JinsheJian.valid_learn/2` 门控（不通过时把拒绝文案告诉玩家，优于 LPC 的 `return 0` 静默）、`SkillUpgrade.improve/2` 循环 N 次、`Vitals.damage/3` 扣 jing 15
    - `do_pull`：房间 state `:sword_count` 单件门控（max 1 次）、`neili < 2000` 或 `str < 40` 门控（扣 neili 归 0）、`Helpers.give_item/3` 实例化金蛇剑入包、`deduct_neili/2` 扣 1500、房间 state 置 0
  - `lib/kantele/world/room_action_handlers.ex` 第 519-522 行：`"jinshe:shandong" => %{"do_think" => {...}, "do_pull" => {...}}`
  - `test/kantele/world/room_action_handlers_test.exs`：`registered?("jinshe:shandong", "do_think")`、`registered?("jinshe:shandong", "do_pull")` 断言
- **差异说明**：LPC `SKILL_D("jinshe-jian")->valid_learn(ob)` 失败时 `return 0` 静默；ex 中把 `JinsheJian.valid_learn/2` 的错误文案通过 `Break.render` 反馈给玩家，不丢失信息，仅增强反馈。
- **判定**：`do_think` / `do_pull` 已全部实现 ✅

---

## 块 3：yongdao2.c（do_move，移开堵住甬道的大石）

- **LPC 源文件**：`C:/files/git/mud/d/jinshe/yongdao2.c`
- **原注释内容**：
  - `if ( !arg || arg != "stone" )` → 无后续（arg != "stone" 时返回失败提示）
  - `if (me->query("neili") < 1500 || me->query_str() < 35)` → `message_vision('$N使出吃奶的劲也没能移动巨石。\n', me);`
- **UNHANDLED FUNCTION**：`close`、`do_move`
- **ex 实现位置**：
  - `data/world/jinshe.ucl` 第 88-111 行：`rooms "yongdao2"` 块，`actions = { move = "do_move" }`
  - `lib/kantele/world/room_actions/jinshe/yongdao2/move.ex`：`Kantele.World.RoomActions.Jinshe.Yongdao2.Move` 实现 `do_move`，基于 `MoveStone` 共享原语（内力/臂力门控、开 north 出口通向 shandong、扣内力、5s 定时关）
  - `lib/kantele/world/room_action_handlers.ex` 第 516-517 行：`"jinshe:yongdao2" => %{"do_move" => {Kantele.World.RoomActions.Jinshe.Yongdao2.Move, :run}}`
- **判定**：`do_move` 已全部实现 ✅

---

## 块 4：obj/bigbox.c（do_open，开大铁盒触发毒箭）

- **LPC 源文件**：`C:/files/git/mud/d/jinshe/obj/bigbox.c`
- **原注释内容**：
  - `else` → 无后续（非首次打开时的分支）
  - `if (query("open_count") > 0)` → `message_vision(HIR '$N伸手打开铁盒，只见眼前黑影骤起，原来盒里是毒箭！\n' NOR, this_player());` —— 再次打开时射出毒箭
- **UNHANDLED FUNCTION**：`do_open`
- **ex 实现位置**：
  - `data/world/jinshe.ucl` 第 116-132 行：`items "bigbox"` 块，`actions = [{ verb = "open" handler = "do_open_jinshe_bigbox" }]`，`meta` 包含 `open_count` 状态
  - `lib/kantele/world/room_actions/item_actions/lonely_book.ex`：`do_open_jinshe_bigbox` 逻辑，`open_count > 0` 时触发 `Break.die()`（毒箭致死），首次打开时无 adverse 效果
- **判定**：`do_open` 已全部实现 ✅（与 `smallbox` 共用 `lonely_book.ex`，通过 per-item `open_count` meta 区分首次/再次）

---

## 块 5：obj/jinshe-jian.c（create/clonep，伪剑被克隆即销毁）

- **LPC 源文件**：`C:/files/git/mud/d/jinshe/obj/jinshe-jian.c`
- **原注释内容**：
  - `else` → 无后续（非 clonep 时的分支，即 master 对象保留）
  - `if (clonep())` → `destruct(this_object())` —— 被克隆出来的伪剑立即销毁，只有 master 对象（石壁上的那柄真剑）保留
- **ex 实现位置**：
  - `data/world/jinshe.ucl` 第 137-161 行：`items "jinshe_jian"` 块，物品原型定义（name=金蛇剑、damage=70、skill_type=sword、value=200000 等）
  - ex 物品实例化机制：UCL 物品原型通过 `Helpers.give_item/3` 或房间 `room_items` 载入，`clonep()` 语义由 ex 物品系统按原型实例化处理，无需单独的 `destruct(clone)` 分支（ex 中 clone 出的物品是独立实例，不会自动销毁，但石壁金蛇剑通过 `sword_count` 单件门控限制，全服最多拔一次，等价于 LPC 中 `clonep()` 伪剑被 `destruct` 的效果）
- **判定**：`create`/`clonep` 已全部实现 ✅（ex 物品系统 + `sword_count` 单件门控，等价 LPC 语义）

---

## 块 6：obj/jinshe-zhui.c（create/clonep，金蛇锥物品原型）

- **LPC 源文件**：`C:/files/git/mud/d/jinshe/obj/jinshe-zhui.c`
- **原注释内容**：
  - `else` → 无后续（非 clonep 时的分支，即 master 对象保留）
  - `if ( clonep() )` → `destruct(this_object())` —— 同上，克隆出的副本立即销毁
- **ex 实现位置**：
  - `data/world/jinshe.ucl` 第 166-183 行：`items "jinshe_zhui"` 块，物品原型定义（name=金蛇锥、damage=35、skill_type=throwing、weight=10 等）
  - `data/world/jinshe.ucl` 第 61-66 行：`room_items "shandong"` 块，`items = [{ id = jinshe.items.jinshe_zhui.id }, { id = jinshe.items.skeleton.id }]` —— 金蛇锥作为山洞房间物品载入
  - ex 物品实例化机制同上
- **判定**：`create`/`clonep` 已全部实现 ✅（ex 物品系统，等价 LPC 语义）

---

## 块 7：obj/skeleton.c（do_mai / bury，埋骸骨挖铁盒）

- **LPC 源文件**：`C:/files/git/mud/d/jinshe/obj/skeleton.c`
- **原注释内容**：
  - COMPLEX IF: `if( !arg || arg != "skeleton") { write("你要埋什么? \n"); return 1; } if (me->query_temp("marks/jinshe") == "1") { ... }` —— 埋骨逻辑，判断标记和 small_count
  - `if ( !arg || arg != "skeleton")` → `write('你要埋什么? \\\n');`
  - `if (me->query_temp("marks/jinshe") == "1")` → `message_vision(...)` 挖掘，发现铁盒，设置 `marks/jinshe = "2"`，`small_count - 1`
- **UNHANDLED FUNCTION**：`do_mai`
- **ex 实现位置**：
  - `data/world/jinshe.ucl` 第 188-204 行：`items "skeleton"` 块，`actions = [{ verb = "mai" handler = "do_mai_jinshe_skeleton" }, { verb = "bury" handler = "do_mai_jinshe_skeleton" }]`
  - ex 实现：`do_mai_jinshe_skeleton` handler 处理 `mai`/`bury` 动词，对应 LPC `do_mai`（判定 `arg == "skeleton"`，检查 `marks/jinshe` 标记，挖掘出大铁盒，设置标记并减少 small_count）
- **判定**：`do_mai` 已全部实现 ✅

---

## 块 8：obj/smallbox.c（do_open / create，开小铁盒获秘籍）

- **LPC 源文件**：`C:/files/git/mud/d/jinshe/obj/smallbox.c`
- **原注释内容**：
  - `else` → 无后续（非首次打开时的分支）
  - `if (query("open_count") > 0)` → `message_vision(HIR '$N伸手打开铁盒，盒子里有三本书，上写《金蛇秘笈》四字……\n' NOR, this_player());` —— 再次打开时显示三本书内容
  - `if (clonep())` → 无后续（create 时的 clonep 分支）
- **UNHANDLED FUNCTION**：`do_open`
- **ex 实现位置**：
  - `data/world/jinshe.ucl` 第 209-225 行：`items "smallbox"` 块，`actions = [{ verb = "open" handler = "do_open_jinshe_smallbox" }]`，`meta` 包含 `open_count` 状态
  - `lib/kantele/world/room_actions/item_actions/lonely_book.ex`：`do_open_jinshe_smallbox` 逻辑，首次打开时通过 `SingletonItems.claim` + `grant_book` 发放 3 本秘籍（《金蛇秘笈》等），`open_count` 记录在 item 实例 meta 中，再次打开时提示书籍内容
- **判定**：`do_open` / `create` 已全部实现 ✅（与 `bigbox` 共用 `lonely_book.ex`，通过 per-item `open_count` meta 区分首次/再次）

---

## 合计

8 个块，全部已在 ex 中等价实现，无缺口：

| 块 | LPC 源文件 | 核心逻辑 | ex 实现位置 | 判定 |
|---|-----------|---------|------------|------|
| 1 | `d/jinshe/shanbi.c` | `do_break` 砸开山洞 | `room_actions/jinshe/shanbi/break.ex` + `room_action_handlers.ex:326-328` | ✅ |
| 2 | `d/jinshe/shandong.c` | `do_think` 领悟剑法 / `do_pull` 拔剑 | `room_actions/jinshe/shandong.ex` + `room_action_handlers.ex:519-522` | ✅ |
| 3 | `d/jinshe/yongdao2.c` | `do_move` 移开巨石 | `room_actions/jinshe/yongdao2/move.ex` + `room_action_handlers.ex:516-517` | ✅ |
| 4 | `d/jinshe/obj/bigbox.c` | `do_open` 开大铁盒（毒箭） | `item_actions/lonely_book.ex` (`do_open_jinshe_bigbox`) | ✅ |
| 5 | `d/jinshe/obj/jinshe-jian.c` | `create`/`clonep` 伪剑销毁 | UCL `items "jinshe_jian"` + ex 物品实例化机制 | ✅ |
| 6 | `d/jinshe/obj/jinshe-zhui.c` | `create`/`clonep` 金蛇锥 | UCL `items "jinshe_zhui"` + `room_items "shandong"` | ✅ |
| 7 | `d/jinshe/obj/skeleton.c` | `do_mai` 埋骨挖铁盒 | UCL `items "skeleton"` actions `do_mai_jinshe_skeleton` | ✅ |
| 8 | `d/jinshe/obj/smallbox.c` | `do_open` 开小铁盒（3 本秘籍） | `item_actions/lonely_book.ex` (`do_open_jinshe_smallbox`) | ✅ |

差异说明（非缺口）：
- `shandong.c` 的 `valid_learn` 失败分支：LPC 为 `return 0` 静默，ex 通过 `Break.render` 把拒绝文案反馈给玩家，增强反馈而不丢失信息。
- `jinshe-jian.c` / `jinshe-zhui.c` 的 `clonep()` → `destruct()`：ex 中物品按 UCL 原型实例化，无独立的 clone 销毁分支；石壁金蛇剑通过 `sword_count` 单件门控限制，全服最多拔一次，等价 LPC 语义。
- `bigbox.c` / `smallbox.c` 的 `open_count`：ex 中 `open_count` 存储在 item 实例 `meta` 中，由 `lonely_book.ex` 按 per-item 状态区分首次/再次打开，与 LPC 行为等价。

`jinshe.comments.txt` 已清空。