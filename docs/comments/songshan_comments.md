# songshan 区 .comments.txt 迁移记录

来源文件：`data/world/songshan.comments.txt`
Zone：`songshan`

迁移说明：该文件共 3 个 LPC 源文件块（luyanpubu.c、songshan_chufang.c、npc/seller.c）。luyanpubu.c 的 valid_leave（dir=="up" 三级轻功门控）、songshan_chufang.c 的 do_serve（嵩山派门控+馒头/清水+ricewater 计数）、npc/seller.c 的 inherit F_VENDOR（buy/list）均已在 ex 中等价实现。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：luyanpubu.c（valid_leave，向上离开芦岩瀑布三级轻功门控）

- **LPC 源文件**：`C:/files/git/mud/d/songshan/luyanpubu.c`（第 23-38 行 `valid_leave`）
- **原注释内容**：
  - `if ((random((int)me->query_skill("dodge")) <= 20) && dir=="up")` → `notify_fail("你使劲儿一蹦，离瀑布顶还有数丈远就掉了下来，摔的鼻青脸肿。\n")`
  - `if ((random((int)me->query_skill("dodge")) <= 35) && dir=="up")` → `notify_fail("你奋力一跃，却离瀑布顶还有一丈多远，看来是白费力气。\n")`
  - `if ((random((int)me->query_skill("dodge")) <= 60) && dir=="up")` → `notify_fail("你纵身而起，离瀑布顶只差一点点了，再加把劲。\n")`
  三级按轻功等级递增的向上离开门控，随机数命中则阻断并给出不同坠落/受阻文案，否则 `::valid_leave` 放行。
- **ex 实现位置**：
  - `data/world/songshan.ucl` 第 230-249 行：`rooms "luyanpubu"` 块，`valid_leave` 包含 3 条 entry，各 `direction = "up"`，`condition = "random((int)me->query_skill('dodge')) <= 20/35/60 && dir == 'up'"`，各自带 `message`（与 LPC `notify_fail` 文案一一对应）。
  - ex `valid_leave` 中 `condition` 为 true 时阻断离开并显示 `message`，与 LPC `notify_fail` + 阻断返回语义等价。`random()` 函数由 `lib/kantele/world/lpc_condition.ex` `@known_funcs` 中的 `"random"` 实现（`:rand.uniform(limit) - 1`）。
- **判定**：valid_leave 三级门控已全部实现 ✅

---

## 块 2：songshan_chufang.c（do_serve，嵩山派厨房要食物）

- **LPC 源文件**：`C:/files/git/mud/d/songshan/songshan_chufang.c`（第 31-62 行 `do_serve`）
- **原注释内容**：
  - `if (me->query("family/family_name") != "嵩山派")` → `notify_fail` 拒绝非嵩山派弟子（第 38 行）
  - `if (present("man tou", this_player()))` → `notify_fail` 身上已有馒头（第 41 行）
  - `if (present("water", this_object()))` → `notify_fail` 房间已有清水（第 44 行）
  - `if (query("ricewater") > 0)` → `message_vision` 广播「厨师将一个馒头和一碗清水递到$N手中，笑道：你慢用。」并给馒头+清水，`add("ricewater", -1)` 计数-1（第 47-56 行）；否则 `message_vision`「嗨，吃的喝的都没了。」（第 58-60 行）
- **ex 实现位置**：
  - `lib/kantele/world/npc_actions/serve.ex` `do_songshan_serve/3`（第 85-126 行）：按 `room_id == "songshan:chufang"` 分派，`cond` 链依次做门控（`Helpers.family_name/1 != "嵩山派"` → 拒绝；`Helpers.carries?/2 "mantou"` → 拒绝；`Helpers.room_has_item?/2 "water"` → 拒绝；否则 `Room.get_state_by_id/2` 取 `ricewater` 计数，>0 则 `Helpers.broadcast/3` + `Helpers.give_item/2` 发 @mantou/@water 并 `Room.put_state_by_id/2` 计数-1，<=0 则渲染「没了」）。
  - `data/world/songshan.ucl` 第 471-480 行：`rooms "songshan_chufang"` 块，`actions = { serve = "do_serve" }`；第 704-714 行：`characters "chushi"` 块，`init = { add_actions = ["serve"] }`。
  - `lib/kantele/world/npc_action_handlers.ex` 第 197-199 行：`"songshan:chufang" => %{"serve" => {Kantele.World.NpcActions.Serve, :run}}`，使 dispatcher 拦截该房间 `serve` 输入。
- **判定**：do_serve 全链已实现 ✅

---

## 块 3：npc/seller.c（inherit F_VENDOR，buy/list 贩卖）

- **LPC 源文件**：`C:/files/git/mud/d/songshan/npc/seller.c`（第 1-46 行）
- **原注释内容**：`inherit F_VENDOR;`（第 5 行） —— 小贩 NPC 继承 F_VENDOR，`vendor_goods` 为 `/d/village/npc/obj/stick/shoes/bottle` 三件（第 21-25 行）；`init()` 中 `add_action("do_buy", "buy")`、`add_action("do_list", "list")`（第 44-45 行）。
- **ex 实现位置**：
  - `data/world/songshan.ucl` 第 1252-1288 行：`characters "seller"` 块，`goods = [ { id = village.items.stick.id }, { id = village.items.shoes.id }, { id = village.items.bottle.id } ]`（对应 LPC `vendor_goods` 三件）；`init = { add_actions = ["buy", "list"] }`；该角色位于 `tianzhongge` 房间（`room_characters "tianzhongge"` 第 600-605 行）。
  - `lib/kantele/character/commands.ex`：`BuyCommand`（第 721-729 行，`buy`/`买`）、`ListCommand`（第 629-635 行，`list`）全局命令。
  - `lib/kantele/character/events/npc_shop_event.ex`：`list/2`（第 20 行）按 `meta.goods` 聚合货单并回 `shop/list-result`；`buy/2`（第 46 行）匹配商品、经 `Dealer.do_buy/3` 计价后回 `shop/buy-result`。无 goods 的 NPC 保持沉默。
- **判定**：buy/list 贩卖已实现 ✅。机制与 LPC 有差异：ex 走全局 `buy`/`list` 命令 + 房间商店事件广播 + `NpcShopEvent`/`Dealer` 读 `meta.goods`，而非为每个 NPC 注册独立 `add_action` handler（`NpcActionHandlers` 注册表中 `tianzhongge` 无 buy/list 条目，dispatcher 对未注册 verb 返回 `:not_handled` 放行全局命令，对全局命令零行为影响）。功能上等价。

---

合计：3 个块。luyanpubu.c valid_leave 三级门控、songshan_chufang.c do_serve 嵩山派门控+馒头/清水+ricewater 计数、npc/seller.c F_VENDOR buy/list 均已等价实现。`songshan.comments.txt` 已清空。
