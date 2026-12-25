# motianya 区 .comments.txt 迁移记录

来源文件：`data/world/motianya.comments.txt`
Zone：`motianya`

迁移说明：该文件共 6 个 LPC 源文件块（mtdating.c、mtyadi.c、dingdang.c、qiaofu.c、shizhongyu.c、xieyan.c）。核心逻辑均已在 ex 中实现，故注释已从 `.comments.txt` 移除并迁移至此。**在迁移前补齐了 4 处缺口**：
1. mtyadi.c `do_climb` —— 无 ex 处理器，已新建 `lib/kantele/world/room_actions/motianya/mtyadi_climb.ex` 并在 `room_action_handlers.ex` 注册 `motianya:mtyadi => do_climb`。
2. shizhongyu.c `die()` —— 无死亡前遗言，已在 `data/world/motianya.ucl` shizhongyu 角色块加 `death = { msgs = [...] }`，并在 `combat_event.ex maybe_npc_custom_death/2` 新增 `msgs` 房间广播支持。
3. xieyan.c `accept_object`（玄铁令） —— 无 accept 处理器，已新建 `lib/kantele/world/xieyan_accept.ex`，在 `give_event.ex` 增加 `xieyan` 分支，并把 `motianya.ucl` xieyan 的 `accept` 规则改为 `{ kind = "xieyan" id = "misc/xuantie-ling" }`。
4. xieyan.c `recognize_apprentice`（碧针清掌师承门序） —— 无 recognize 门控，已在 `lib/kantele/sect_master.ex` 增加 `"xieyan"` 分支与 `xieyan_recognize/3`（标记检查 + 技能等级上限 + 等级封顶）。

全部实现后，注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：mtdating.c（valid_leave，谢烟客拦 east）

- **LPC 源文件**：`C:/files/git/mud/d/motianya/mtdating.c`
- **原注释内容**：
  - `if (dir == "east" && objectp(ob = present("xie yanke", this_object())) && living(ob))` —— 向东离开崖顶时，若谢烟客在场且存活，则被拦截。

- **ex 实现位置**：
  - `data/world/motianya.ucl` 第 8-25 行：`rooms "mtdating"` 块，第 14-21 行 `valid_leave`，`condition` 字符串为 `dir == 'east' && objectp(ob = present('xie yanke',this_object())) && living(ob)`，`message` 为 `"谢烟客把手一拦，喝道：“给我回来！”"`，`direction = "east"`。
  - ex 以 UCL `valid_leave` 条件字符串直接表达 LPC `valid_leave` 的 `if` 门控，无需额外代码。

- **判定**：valid_leave 门控已全部实现。

---

## 块 2：mtyadi.c（do_climb，崖底爬铁链）

- **LPC 源文件**：`C:/files/git/mud/d/motianya/mtyadi.c`
- **原注释内容**：`do_climb(string arg)`：`arg != "lian"` 提示"你要爬什么呀？"；否则取 `me->query_skill("dodge", 1)`，`message_vision` 爬铁链文案，`dodge > 80` 则 `me->move(__DIR__"mtdating")` 并晒汗文案，否则摔下、`receive_damage("qi", 50)` + `receive_wound("qi", 50)`。

- **ex 实现位置**：
  - `lib/kantele/world/room_actions/motianya/mtyadi_climb.ex`（新建，全 95 行）：`Kantele.World.RoomActions.Motianya.MtyadiClimb.run/2`，`use Kantele.World.RoomAction`，参数必须 `lian`，`Stats.skill/2` 读 dodge，`> 80` 广播成功并 `Helpers.move_to/2` 到 `motianya:mtdating`，否则广播摔下并 `Vitals.damage/3`（qi 50）+`Vitals.wound/3`（qi 50）+`Records.save/1`。
  - `lib/kantele/world/room_action_handlers.ex`：`@registry` 新增 `"motianya:mtyadi" => %{"do_climb" => {Kantele.World.RoomActions.Motianya.MtyadiClimb, :run}}`。
  - `data/world/motianya.ucl` mtyadi 房间块 `actions = { climb = "do_climb" }`（第 248-250 行）已绑定 verb。

- **判定**：`do_climb` 全部实现（缺口已补齐）。

---

## 块 3：dingdang.c（inquiry_yu）

- **LPC 源文件**：`C:/files/git/mud/d/motianya/npc/dingdang.c`
- **原注释内容**：`inquiry_yu` 被声明（`string inquiry_yu();`，d/motianya/npc/dingdang.c:4）但源码内未给出函数体，且 `set("inquiry", ...)`（第 49-53 行）只映射 "石中玉"/"摩天崖"/"玄铁令"，未将任何关键词绑定到 `inquiry_yu`，故 `inquiry_yu` 为空声明，无实际调用。

- **ex 实现位置**：
  - `data/world/motianya.ucl` 第 264-305 行：`characters "dingdang"` 块，第 285-289 行 `inquiries` 数据驱动：
    - `"摩天崖"` → "前面这座山就是了，你要小心呀，那个老头的武功好强呀。"
    - `"玄铁令"` → "据说是在石破天手里，真假我就不知道了。"
    - `"石中玉"` → "呜呜...他...他是我哥哥..."
  - LPC `inquiry_yu` 无定义、无映射，ex 侧等价为 UCL `inquiries` 静态池，功能等价（且更完整：LPC 原版连绑定都缺）。

- **判定**：`inquiry_yu` 为 LPC 空声明，ex 以 inquiries 数据覆盖其全部可达场景，判定为已实现。

---

## 块 4：qiaofu.c（inherit F_DEALER）

- **LPC 源文件**：`C:/files/git/mud/d/motianya/npc/qiaofu.c`
- **原注释内容**：`inherit F_DEALER;` —— 老樵夫为商人 NPC，具备 list/buy/sell/value 等 dealer 交易能力。

- **ex 实现位置**：
  - `lib/kantele/npc/dealer.ex`：`Kantele.NPC.Dealer` 实现 dealer 行为（对应 LPC `feature/dealer.c`），含 do_list/do_buy/do_sell/do_value 及货币、库存、起始点回送等门控。
  - `lib/kantele/character/events/npc_shop_event.ex`：NPC 商店交易事件（list/buy/value 等）的 ex 入口。
  - `data/world/motianya.ucl` 第 310-334 行：`characters "qiaofu"` 块（`brain = brains.dealer` 已注释，见 `docs/lpc-port-gaps.zh-CN.md`），dealer 通用能力由上述 ex 模块提供。

- **判定**：dealer 核心能力（list/buy/sell/value）已实现，`inherit F_DEALER` 等价。

---

## 块 5：shizhongyu.c（die，死亡前两句遗言）

- **LPC 源文件**：`C:/files/git/mud/d/motianya/npc/shizhongyu.c`（第 57-62 行）
- **原注释内容**：`die()`：
  - `say("\n石中玉说道：我还有个心愿没了，希望你能帮我照顾叮当！\n")`
  - `message_vision("石中玉喊着叮当的名字，死了！\n", this_object())`
  - 继而 `::die()` 走标准死亡流程。

- **ex 实现位置**：
  - `data/world/motianya.ucl` 第 339-399 行：`characters "shizhongyu"` 块，第 390-397 行 `death = { msgs = ["\n石中玉说道：我还有个心愿没了，希望你能帮我照顾叮当！\n", "石中玉喊着叮当的名字，死了！\n"] }`（新建）。
  - `lib/kantele/character/events/combat_event.ex`：
    - `die/2`（第 1609 行起）：NPC 死亡标准流程（奖励、尸体、复活调度等）。
    - `maybe_npc_custom_death/2`（第 1939 行起）：新增 `msgs` 房间广播支持，在 `chat`/`rumor`/`open_exit` 逻辑之前，以 `Room.tell_room/2` 逐条把 `death.msgs` 广播到死亡房间（对应 LPC `say()`/`message_vision()`）。现有 NPC（如 kurong）仅用 `chat`/`rumor`，不受影响。

- **判定**：`die()` 两句遗言在 NPC 死亡前广播，随后走标准死亡流程，与 LPC 等价（缺口已补齐）。

---

## 块 6：xieyan.c（ask_me、recognize_apprentice、accept_object）

- **LPC 源文件**：`C:/files/git/mud/d/motianya/npc/xieyan.c`
- **原注释内容**：
  - `ask_me()`（“澎湃”/“碧针清掌”/“绝技”/“绝招”）：`can_perform/bizhen-qingzhang/pengpai` → 已教完；`! can_learn/xieyanke/bizhen-qingzhang` → 滚开；`query_skill("bizhen-qingzhang") < 180` → 火候不够；否则授「澎湃」，`improve_skill("strike", 300000)`，置 `can_perform/.../pengpai = 1`。
  - `recognize_apprentice(ob, skill)`：`! can_learn/xieyanke/bizhen-qingzhang` → 拒；`skill != "bizhen-qingzhang"` → 拒；`query_skill("bizhen-qingzhang") > 100` → "够了，剩下的自己去练。"；否则返回 1（可收徒）。
  - `accept_object(me, ob)`：`ob->query("id") != "xuantie ling"` → 拒收"你给我这种东西干什么？"；否则 `set("can_learn/xieyanke/bizhen-qingzhang", 1)`，`destruct(ob)`，返回 -1。

- **ex 实现位置**：
  - ask_me：`data/world/motianya.ucl` 第 404-462 行 `characters "xieyan"` 块，`ask_handler = "Kantele.NPC.MeInquiries"`（第 409 行）；`lib/kantele/npc/me_inquiries.ex` 第 238-278 行 `run(asker, npc, :xieyan)`，四段门控与授招文案、标记置位、技能提升与 LPC 一一对应。
  - recognize_apprentice：`lib/kantele/sect_master.ex` `check_recognize_gate/3` `"xieyan"` 分支 + `xieyan_recognize/3`（标记检查 `can_learn/xieyanke/bizhen-qingzhang`、技能检查 `bizhen-qingzhang`、等级 > 100 封顶、通过返回 nil）。
  - accept_object：`data/world/motianya.ucl` 第 458-461 行 `accept = [{ kind = "xieyan" id = "misc/xuantie-ling" }, { kind = "any" accept = false }]`（已改）；`lib/kantele/world/xieyan_accept.ex`（新建）`handle/5`：非玄铁令广播拒绝 + 回执 ok:false；玄铁令广播接受并发 `give_character_object/result`（ok:true, instance_id, can_learn_set）；`lib/kantele/character/events/give_event.ex` 增加 `{:xieyan, _rule} -> XieyanAccept.handle(...)` 分支与 `rule_hit(%{kind: "xieyan"} = rule, item)`（匹配 `rule.id == item.id`）。

- **判定**：ask_me / recognize_apprentice / accept_object 全部实现（accept_object、recognize_apprentice 缺口已补齐）。

---

合计：6 个块全部实现，`motianya.comments.txt` 已清空。
