# huanggong 区 .comments.txt 迁移记录

来源文件：`data/world/huanggong.comments.txt`
Zone：`huanggong`

迁移说明：该文件共 8 个 LPC 源文件块（inwell.c、shufang.c、zoulang1.c、npc/shiwei.c、npc/shiwei2.c、obj/nverhong.c、obj/yuchanda.c、obj/yuchi.c）。其中 inwell.c do_climb/do_jump、npc/shiwei(.2).c init()、obj/yuchanda.c do_effect 为 ex 缺口，已补齐实现；shufang.c do_press、zoulang1.c look_writing 为 LPC 空目标/未引用函数，按计划跳过，不构成信息丢失。注释已从 `.comments.txt` 移除并迁移至此。

---

## 块 1：d/huanggong/inwell.c（do_reach / do_climb / do_jump — 井底状态机）

- **LPC 源文件**：`C:/files/git/mud/d/huanggong/inwell.c`
- **原注释内容**：
  - `do_reach(arg)`：arg 为 "mutong"/"string" 时 message_vision 纯文案（够不到木桶/长绳）；其他分支无动作。
  - `do_climb(arg)`：arg="" → "你要爬什么？"；arg=="wall" → 广播滑墙文案；arg=="string" 且有 hasjump temp → delete_temp, 广播爬出 + 仰天长笑，`move("/d/huanggong/houyuan")`；arg=="string" 无 temp → "你够不着。"；其他非空 arg → 静默 return 1。
  - `do_jump(arg)`：arg="" → "你要往那儿跳？"；任何非空 arg → 广播抓木桶两段文案，`set_temp("hasjump", 1)`。
- **ex 实现位置**：
  - `lib/kantele/world/room_actions/huanggong/inwell.ex`：新建 `do_climb`/`do_jump` 状态机 handler，使用 `meta.temp["hasjump"]` 标记，`Helpers.move_to/2` 瞬移到 `huanggong:houyuan`；`do_climb` wall/string/empty/无达标 分支与 LPC 原文逐句对齐；`do_jump` 任意非空 arg 均抓桶并置标记 ✅
  - `lib/kantele/world/room_action_handlers.ex`：`"huanggong:inwell"` 注册 `do_climb`/`do_jump` → `{Inwell, :run}`，`do_reach` → `{MessageOnly, :run}`（保持原有纯消息实现）✅
- **判定**：`do_reach`/`do_climb`/`do_jump` 已全部实现 ✅（do_climb/do_jump 为新补齐）

---

## 块 2：d/huanggong/shufang.c（do_press — 御书房暗门）

- **LPC 源文件**：`C:/files/git/mud/d/huanggong/shufang.c`
- **原注释内容**：
  - `do_press(arg)`：arg=="desk" 时 message_vision「墙上书架列开一道暗门」，否则无动作。
  - `close`：LPC 标准 efun，关闭出口/门。shufang.c 中未显式绑定动词，由 ex 通用命令系统覆盖。
- **ex 实现位置**：
  - `do_press`：**跳过**。LPC `do_press` 触发的暗门目标 `huanggong:mishi` 在 LPC 源中不存在（`mishi.c` 缺失，空目标死内容）。ex 中不复现无法到达的暗门，不构成信息丢失。已在 `data/world/huanggong.ucl` 中保留 `actions = { press = "do_press" }` 声明，但无 handler 注册（未拦截，走全局命令路径，零行为影响）⚠️（已记录，合理跳过）
  - `close`：`lib/kantele/character/commands/close_command.ex` `Kantele.Character.CloseCommand`（对应 LPC `cmds/std/close.c`），门状态由 `Kantele.World.DoorState` 统一管理，成功广播 `broadcast_vision`。与 LPC `close_door/2` 行为等价 ✅
- **判定**：`do_press` 空目标合理跳过；`close` 由 CloseCommand 通用实现覆盖。等价保真。

---

## 块 3：d/huanggong/zoulang1.c（look_writing — 未引用函数）

- **LPC 源文件**：`C:/files/git/mud/d/huanggong/zoulang1.c`
- **原注释内容**：`look_writing`：声明但未在 `add_action` 中注册，无玩家可触发路径。
- **ex 实现位置**：**跳过**。LPC 中该函数未被任何动词引用，ex 中无需对应实现。
- **判定**：未引用函数，无行为差异 ✅

---

## 块 4：d/huanggong/npc/shiwei.c（init — 通缉犯立即开战 / 10% 概率大喝）

- **LPC 源文件**：`C:/files/git/mud/d/huanggong/npc/shiwei.c`
- **原注释内容**：`init()`：若 `interactive(ob) && query_condition("killer")` → `remove_call_out("kill_ob"); call_out("kill_ob", 1, ob)`；否则若 `interactive(ob) && !is_fighting()` → `switch(random(10)) case 1` → 大喝 + `kill_ob`。
- **ex 实现位置**（新补齐，原 ex 无此 NPC 反应）：
  - `lib/kantele/world/npc_init.ex`：新增 `shiwei_init?/2` + `trigger_shiwei_init/3` + `shiwei_kill_ob/2` + `killer?/1`；`init/2` → `init/3`（传入 `conn` 用于 `get_session(conn, "conditions")` 读 killer 条件）；killer 命中立即 `CallOut.schedule(:shiwei_kill_ob, 1, ...)`；否则 `not fighting? && :random.uniform(10) == 1` 时广播大喝文案并同样 `CallOut.schedule` 杀 ✅
  - `lib/kantele/character/events/move_event.ex`：`npc_init/2` 调用处改为 `NpcInit.init(npc, character, conn)`，透传 `conn` ✅
  - `Kantele.World.NpcActions.CallOut.schedule/5` + `NpcAttack.kill_ob/2`：复用既有延时开战原语 ✅
- **判定**：`init()` 杀手即战 + 10% 大喝开战 已全部实现 ✅（新补齐）

---

## 块 5：d/huanggong/npc/shiwei2.c（init — 与 shiwei.c 相同）

- **LPC 源文件**：`C:/files/git/mud/d/huanggong/npc/shiwei2.c`
- **原注释内容**：与 shiwei.c 相同（`init()` 杀手即战 / 10% 大喝），仅 `attitude = "aggressive"` 不同（attitude 由 UCL `combat.attitude` 直接承载，无需 init 中处理）。
- **ex 实现位置**：与块 4 相同，`name = "侍卫"` 命中同一 `shiwei?/1` 判定，shiwei2 走同一套 handler ✅
- **判定**：已全部实现 ✅

---

## 块 6：d/huanggong/obj/nverhong.c（create / clonep — 女儿红酒）

- **LPC 源文件**：`C:/files/git/mud/d/huanggong/obj/nverhong.c`
- **原注释内容**：`create()` 中 `if (clonep())` → `set_default_object(__FILE__)`；否则设置各属性。
- **ex 实现位置**：
  - `data/world/huanggong.ucl`：`items "nverhong"` 块，所有属性（name、aliases、description、verbs、meta.value/weight/unit/max_liquid/liquid.*）直接在原型中定义，ex 按 UCL 原型实例化，无需 clonep 分支 ✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 块 7：d/huanggong/obj/yuchanda.c（create / do_effect — 雪参玉蟾丹，max_neili +1）

- **LPC 源文件**：`C:/files/git/mud/d/huanggong/obj/yuchanda.c`
- **原注释内容**：`create()` 设置 `only_do_effect = 1`；`do_effect(me)`：若 `max_neili < query_neili_limit()` → `add("max_neili", 1)`；`message_vision`「$N吃下一颗雪参玉蟾丹，只觉全身气血一畅，内力增加了！」；`destruct(this_object())`；return 1。
- **ex 实现位置**（新补齐，原 ex 无此药效）：
  - `data/world/huanggong.ucl`：`items "yuchanda"` 块 `meta` 新增 `only_do_effect = true` + `effect = %{kind: "yuchanda"}` ✅
  - `lib/kantele/character/commands/eat_command.ex`：新增 `yuchanda?/1`（`meta.effect.kind == "yuchanda"`）+ `eat_yuchanda/5`：读 `NeiliLimit.current(stats, character)`，若 `max_neili < limit` 则 `max_neili + 1`；广播 `message_vision` 文案；从背包移除实例（destruct 等价）；`Records.save/1` 落盘 ✅
  - `lib/kantele/character/commands/eat_command.ex` `eat/3` cond：在 `only_do_effect` 分支之前插入 `yuchanda?` 分支，确保优先匹配 ✅
- **判定**：`create`/`do_effect`（max_neili 上限抬升 +1）已全部实现 ✅（新补齐）

---

## 块 8：d/huanggong/obj/yuchi.c（create / clonep — 鱼翅）

- **LPC 源文件**：`C:/files/git/mud/d/huanggong/obj/yuchi.c`
- **原注释内容**：`create()` 中 `if (clonep())` → `set_default_object(__FILE__)`；否则设置各属性。
- **ex 实现位置**：
  - `data/world/huanggong.ucl`：`items "yuchi"` 块，所有属性（name、aliases、description、verbs、meta.value/weight/unit/food）直接在原型中定义，ex 按 UCL 原型实例化，无需 clonep 分支 ✅
- **判定**：`create`/`clonep` 已全部实现 ✅

---

## 合计

| 块 | LPC 源文件 | 核心逻辑 | ex 实现位置 | 判定 |
|---|-----------|---------|------------|------|
| 1 | `d/huanggong/inwell.c` | do_reach/do_climb/do_jump 井底状态机（hasjump temp + 移动 houyuan） | `room_actions/huanggong/inwell.ex` + `room_action_handlers.ex`（do_climb/do_jump → Inwell，do_reach → MessageOnly） | ✅（do_climb/do_jump 新补齐） |
| 2 | `d/huanggong/shufang.c` | do_press 暗门（目标 mishi.c 缺失） | 跳过（空目标，ex 不复现） | ⚠️（合理跳过，无信息丢失） |
| 3 | `d/huanggong/zoulang1.c` | look_writing（未引用） | 跳过（无触发路径） | ✅ |
| 4 | `d/huanggong/npc/shiwei.c` | init 杀手即战 + 10% 大喝开战 | `npc_init.ex`（shiwei handler）+ `move_event.ex`（传 conn） | ✅（新补齐） |
| 5 | `d/huanggong/npc/shiwei2.c` | 同 shiwei.c（同名「侍卫」） | 同块 4 | ✅ |
| 6 | `d/huanggong/obj/nverhong.c` | create/clonep 女儿红 | `huanggong.ucl`（items nverhong 原型） | ✅ |
| 7 | `d/huanggong/obj/yuchanda.c` | create/do_effect max_neili +1 | `huanggong.ucl`（only_do_effect + effect）+ `eat_command.ex:yuchanda?/eat_yuchanda` | ✅（新补齐） |
| 8 | `d/huanggong/obj/yuchi.c` | create/clonep 鱼翅 | `huanggong.ucl`（items yuchi 原型） | ✅ |

差异说明（非缺口）：
- `shufang.c` `do_press`：LPC 暗门目标 `huanggong:mishi` 在源中不存在，ex 中不复现死内容，按「空目标不落实」处理，不构成信息丢失。
- `zoulang1.c` `look_writing`：LPC 中未被任何动词引用，ex 中无需对应实现。

`huanggong.comments.txt` 已清空。
