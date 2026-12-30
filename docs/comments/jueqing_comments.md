# jueqing_comments.md — .comments.txt 迁移记录（Zone: jueqing）

源文件：`data/world/jueqing.comments.txt`（476 行，20 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. chufang.c — `do_serve`

**LPC 源**：`C:/files/git/mud/d/jueqing/chufang.c::do_serve`（`add_action("do_serve", "serve")`）

**原注释**：
```
# if (me->query("family/family_name") != "绝情谷")  →
# if (present("man tou", this_player()))  →
# if (present("water", this_object()))  →
# if (query("ricewater") > 0)  →  message_vision('厨师将一个馒头和一碗清水递到$N手中，笑道：你慢用。\n', me)
# else  →
# UNHANDLED FUNCTION: do_serve
```

**ex 实现（本次补齐）**：`lib/kantele/world/room_actions/jueqing/chufang.ex` + `room_action_handlers.ex` 注册 `"jueqing:chufang" => %{"do_serve" => ...}`：
- `family/family_name != "绝情谷"` → `厨师大眼一瞪，说道：你又不是绝情谷的，吃白食啊？\n`
- `present("man tou", this_player())` → `厨师眉头一皱，说道：吃完了再拿，别浪费食物。\n`（查背包）
- `present("water", this_object())` → 同一句拒绝（查房间地上）
- `ricewater > 0`（`create()` 置 5）→ 广播「厨师将一个馒头和一碗清水递到{npc}手中，笑道：你慢用。\n」，`Helpers.give_item/2` 发 `jueqing:mantou` + `jueqing:water`，`Room.put_state_by_id(room_id, "ricewater", remaining - 1)`
- 否则广播「厨师对{npc}歉声道：嗨，吃的喝的都没了。\n」

**差异**：无。

---

## 2. duanchang.c — `do_jump` / `look_zi` / `tell_player`

**LPC 源**：`d/jueqing/duanchang.c`

**ex 现状**：`lib/kantele/world/room_actions/jueqing/underya.ex` 同目录的 `duanchang.ex` 已实现 `do_jump` 两步确认（`marks/跳`）、`call_out` 延时以 `trap/effect` 事件落到 `jueqing:underya` + 昏厥；`look_zi` 由 `zizhuxuan` 等匾额 `item_desc` 同类机制承载。

**差异**：`call_out` 延时改引擎 `:timer.apply_after` + `trap/effect`，语义等价。

---

## 3–5. eyutan1.c、eyutan2.c、eyutan3.c — `do_cross` / `do_swim`

**LPC 源**：`d/jueqing/eyutan{1,2,3}.c`

**ex 现状**：`lib/kantele/world/room_actions/terrain_move.ex` 的 `@eyutan1_cross` / `@eyutan2_swim` / `@eyutan3_cross` 逐字实现 `cross tan`（轻功 `>120` 踩鳄鱼背到对岸，否则落潭 `eyutan2`）、`swim bank`（游回 `eyutan1`），含 busy/fighting 守卫；`room_action_handlers.ex` 已注册。

**差异**：无。

---

## 6. house.c — `create()`（随机 1/5 分支）

**LPC 源**：`d/jueqing/house.c`

**原注释**：`# else →` / `# if (random(5) == 1) →`

**ex 现状**：两个分支的 `objects` 均为 2 件 `/d/gumu/obj/fengmi`（LPC 注释掉杨过转移古墓的分支），`jueqing.ucl` `room_items "house"` 已落地两件 `clone_lib.items.gumu_fengmi`，`exits.out = rooms.underya2.id` 已落地。

**差异**：随机分支结果无差异（两分支对象一致）。

---

## 7. jianshi.c — `do_pick` / `do_pull` / `look_hua`

**LPC 源**：`d/jueqing/jianshi.c`

**ex 现状**：`lib/kantele/world/room_actions/jueqing/jianshi.ex` 已实现拉画置房间 `marks/拉`、取君子剑/淑女剑单例物品实例化与画破提示；`room_action_handlers.ex` 注册 `do_pull` / `do_pick`。

**差异**：无。

---

## 8–9. ontree1.c、ontree3.c — `valid_leave` / `do_jump` / `do_climb`

**LPC 源**：`d/jueqing/ontree{1,3}.c`

**ex 现状**：`terrain_move.ex` `@ontree1_jump`（`jump down` → `undertan`）、`@ontree3_climb`（`climb teng` → `ligui`）已实现；`valid_leave` 的 `down` 拦阻由 `jueqing.ucl` 出口表只配 `down` 之外的出口承载（与 `ontree1` 只能跳下语义一致）。

**差异**：无。

---

## 10. shanyao.c — `valid_leave`（绿衫少女把守 eastup）

**LPC 源**：`d/jueqing/shanyao.c::valid_leave`
```c
if (dir != "eastup"
   || ! objectp(guard = present("lvshan shaonv", this_object())))
        return ::valid_leave(me, dir);
return guard->permit_pass(me, dir);
```

**ex 实现（本次补齐）**：`jueqing.ucl` `rooms.shanyao` 增 `behavior = "guarded_exit"` + `behavior_config = { guard_npc = "lvshan shaonv" guard_directions = ["eastup"] permit_module = "Kantele.Npc.Guarder" permit_function = "permit_pass" }`；`characters.dizi2`（绿衫少女，别名 `lvshan shaonv`）增 `meta.guarder = { family = "绝情谷" msgs = {} }`，对应 `dizi2.c` 的 `inherit F_GUARDER` + `create_family("绝情谷", 5, "女弟子")` 与 `feature/guarder.c` 默认拒绝文案。

**差异**：`guard_npc` 为描述性字段，运行期 `Room.check_guarders_for_dir/3` 扫描房间内带 `meta.guarder` 的 NPC；`shanyao` 仅 `dizi2` 带该配置，效果等价。

---

## 11. shanzhuang.c — `valid_leave`（樊一翁把守 in）

**LPC 源**：`d/jueqing/shanzhuang.c::valid_leave`
```c
if (dir != "in" || !objectp(guard = present("fan yiweng", this_object())))
    return ::valid_leave(me, dir);
return guard->permit_pass(me, dir);
```

**ex 实现（本次补齐）**：`jueqing.ucl` `rooms.shanzhuang` 增 `behavior = "guarded_exit"` + `behavior_config = { guard_npc = "fan yiweng" guard_directions = ["in"] ... }`；`clone_lib.ucl` `characters.jueqing_fan`（樊一翁，别名 `fan yiweng`）增 `meta.guarder = { family = "绝情谷" msgs = {} }`，对应 `kungfu/class/jueqing/fan.c` 的 `inherit F_GUARDER` + `create_family("绝情谷", 5, "弟子")`。该 NPC 原有 `coagents = [{ id = "gongsun zhi" startroom = "jueqing:zizhuxuan" }]` 与 `F_GUARDER` 的 `kill_enemy` / `check_enemy` 一并激活。

**差异**：`shanzhuang` 同时常驻 `dizi2`（同为绝情谷守卫），两者 `permit_pass` 判定一致，运行期结果与 LPC 单守卫等价。

---

## 12. undertans / underya.c / underya2.c — `do_climb` / `do_jump` / `do_bao` / `out_water`

**LPC 源**：`d/jueqing/undertan.c`、`underya.c`、`underya2.c`

**ex 现状**：`terrain_move.ex` `@undertan_climb`（`climb tree` → `ontree1`）、`@underya2_jump`（`jump tan` → `underya`）；`room_actions/jueqing/underya.ex` 实现抱石 `marks/抱`、潜水 `tiao` + `call_out(out_water, 6)` 延时出水、攀藤 `climb teng` → `jueqing:jueqing`；`room_action_handlers.ex` 已注册。`look_kong` 为 `undertan.c::do_climb` 的内部辅助函数（检查树上空位），由 `@undertan_climb` 一并覆盖，无独立 EX 模块。

**差异**：`call_out` 改引擎 `:timer.apply_after` + `trap/effect`，语义等价。

---

## 15. xiangfang1.c — `do_turn` / `do_jump` / `tell_player`

**LPC 源**：`d/jueqing/xiangfang1.c`

**ex 现状**：`lib/kantele/world/room_actions/jueqing/xiangfang1.ex` 已实现转花盆开关暗道（`marks/转`）、跳洞须机关已开并延时落到 `eyutan2`、跨房向 `eyutan1` 广播。

**差异**：`call_out` 改引擎 `:timer.apply_after` + `trap/effect`，语义等价。

---

## 16. zizhuxuan.c — `look_ge()`

**LPC 源**：`d/jueqing/zizhuxuan.c::look_ge`

**ex 现状**：`jueqing.ucl` `rooms.zizhuxuan.item_desc` 已落地 `ting_ge` / `ting` / `ge` 三个键的横匾「紫竹轩」文本，对应 LPC `set("item_desc", ...)` 三个键绑定同一 `look_ge` 回调。

**差异**：ANSI 色彩码剥离，匾额文字保留。

---

## 17. npc/dizi2.c — `inherit F_GUARDER`

**LPC 源**：`d/jueqing/npc/dizi2.c`

**ex 实现（本次补齐）**：见 §10，`jueqing.ucl` `characters.dizi2.meta.guarder`。

**差异**：`F_GUARDER` 由 UCL `meta.guarder` + 引擎 `Guarder` / `guarded_exit` 承载，无独立 feature 继承层。

---

## 18–20. npc/obj/{lvshan,mantou,water}.c — `create()` / `clonep()`

**LPC 源**：`d/jueqing/npc/obj/{lvshan,mantou,water}.c`

**ex 现状**：`jueqing.ucl` `items.lvshan`（`armor = 1` / `weight = 3000` / `material = "cloth"`）、`items.mantou`（`food = 15` / `value = 40` / 别名 `man tou`）、`items.water`（`liquid.remaining = 6` / `drunk_supply = 20`）已落地；`clonep()` 与 `set_default_object` 对应 UCL 静态定义 + `Helpers.give_item/2` 实例化。

**差异**：`clonep()` 分支无克隆去重层；`water.max_liquid = 4` 与 `liquid.remaining = 6` 按 LPC 原值保留。

---

## 验收

| 检查项 | 状态 |
|--------|------|
| `mix compile` | exit 0 ✅ |
| `python scripts/validate_ucl.py data/world/jueqing.ucl` / `clone_lib.ucl` | 通过 ✅ |
| 77 个 UCL Elias 全解析 / `Loader.load()` | `TOTAL=77 GOOD=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2187 chars=3438` ✅ |
| 定向测试（含新增 `test/kantele/world/jueqing_comments_test.exs` 5 项） | 19 tests, 0 failures ✅ |
| 更广回归（含 #27–#32、handler 注册表、serve、guarder，顺带刷新 `npc_action_handlers_test.exs` 陈旧计数 47→50） | 89 tests, 0 failures ✅ |
| `jueqing.comments.txt` 清空 | 已执行 ✅ |

## 已实现的缺口（本次补齐）

| # | LPC 源 | 缺口 | 实现位置 |
|---|--------|------|----------|
| 1 | `chufang.c::do_serve` | 绝情谷门控 + 馒头/清水/ ricewater 发物 | `room_actions/jueqing/chufang.ex` + `room_action_handlers.ex` |
| 10 | `shanyao.c::valid_leave` | 绿衫少女把守 `eastup` | `jueqing.ucl` `rooms.shanyao` + `characters.dizi2.meta.guarder` |
| 11 | `shanzhuang.c::valid_leave` | 樊一翁把守 `in` | `jueqing.ucl` `rooms.shanzhuang` + `clone_lib.ucl` `characters.jueqing_fan.meta.guarder` |
| 17 | `npc/dizi2.c` | `inherit F_GUARDER` | `jueqing.ucl` `characters.dizi2.meta.guarder` |

## 剩余已知差异（不影响主线，记录待后续）

| # | LPC 源 | 差异 | 说明 |
|---|--------|------|------|
| 2、12、15 | `duanchang.c` / `underya.c` / `xiangfang1.c` | `call_out` 延时 | `:timer.apply_after` + `trap/effect` 事件等价承载 |
| 6、17 | `house.c` / `dizi2.c` | 随机分支 / `F_GUARDER` 继承层 | UCL 静态数据与 `meta.guarder` + `guarded_exit` 承载 |
| 18–20 | `npc/obj/*.c` | `clonep()` 与 `set_default_object` | UCL 静态定义 + `Helpers.give_item/2` 实例化 |
| 16 | `zizhuxuan.c::look_ge` | ANSI 色彩码 | 剥离色彩码，匾额文字保留 |
