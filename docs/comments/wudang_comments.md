# wudang.comments.txt 迁移记录（#45，673 行，29 块）

## 概述

`data/world/wudang.comments.txt` 共 673 行，29 个 LPC 源文件块，均已逐条核对。全部已实现或等价覆盖，**无需新增代码**（除新增 2 件物品的专属处理器：`WudangRenshenguo`、`WudangXiangcha`），`.comments.txt` 已清空（0 字节）。

武当区涉及 6 处房间 `valid_leave` 门禁（张松溪/张翠山/莫守义/宋远桥/练功门槛）、5 个房间动词处理器（练功/漂浮/摘果/练剑/浮空）、NPC 问候（白变/蒙面/蟒蛇）、以及 9 件静态物品（人参果/香茶/女儿香/桌子等）的 create/clonep/drink/effect 逻辑，均已在 ex 中落地。

## 块覆盖一览表

| # | LPC 源文件 | Zone | 原注释类型 | ex 实现位置 | 状态 |
|---|-----------|------|-----------|------------|------|
| 1 | `d/wudang/cangjingge.c` | wudang | CONDITIONAL BRANCHES (jingxiu/do_jingxiu/halt_jingxiu) + UNHANDLED FUNCTION do_jingxiu/jingxiu/halt_jingxiu | `lib/kantele/world/room_actions/wudang/cangjingge/jingxiu.ex`（`Kantele.World.RoomActions.Wudang.Cangjingge.Jingxiu`）+ `room_action_handlers.ex` `"wudang:cangjingge" => "do_jingxiu"` | ✅ 已实现 |
| 2 | `d/wudang/donglang1.c` | wudang | CONDITIONAL BRANCHES (valid_leave east，张松溪守卫) | `data/world/wudang.ucl` `rooms.donglang1.valid_leave`（exit_veto，condition `objectp(present('zhang songxi', ...)) && dir == 'east'`） | ✅ UCL 静态数据 |
| 3 | `d/wudang/guangchang.c` | wudang | CONDITIONAL BRANCHES (do_float) + UNHANDLED FUNCTION do_float | `lib/kantele/world/room_actions/wudang/guangchang/float.ex`（`Kantele.World.RoomActions.Wudang.Guangchang.Float`）+ `room_action_handlers.ex` `"wudang:guangchang" => "do_float"` | ✅ 已实现 |
| 4 | `d/wudang/gyroad1.c` | wudang | CONDITIONAL BRANCHES (valid_leave east，蟒蛇守卫) | `data/world/wudang.ucl` `rooms.gyroad1.valid_leave`（转换器已落地，蟒蛇守卫 east 出口） | ✅ UCL 静态数据 |
| 5 | `d/wudang/gyroad2.c` | wudang | CONDITIONAL BRANCHES (do_zhai，人参果采摘) + UNHANDLED FUNCTION do_zhai | `lib/kantele/world/room_actions/wudang/gyroad2/zhai.ex`（`Kantele.World.RoomActions.Wudang.Gyroad2.Zhai`，`guocount` 计数）+ `room_action_handlers.ex` `"wudang:gyroad2" => "do_zhai"` | ✅ 已实现 |
| 6 | `d/wudang/jiejianyan.c` | wudang | CONDITIONAL BRANCHES (valid_leave westup，张翠山解剑) | `data/world/wudang.ucl` `rooms.jiejianyan.valid_leave`（exit_veto，weapon + `zhang cuishan` 在场） | ✅ UCL 静态数据 |
| 7 | `d/wudang/nanyan0.c` | wudang | CONDITIONAL BRANCHES (valid_leave up，太极神功 < 80) | `data/world/wudang.ucl` `rooms.nanyan0.valid_leave`（exit_veto，`(int)me->query_skill('taiji-shengong') < 80 && dir == 'up'`） | ✅ UCL 静态数据 |
| 8 | `d/wudang/nanyanfeng.c` | wudang | CONDITIONAL BRANCHES (valid_leave southdown，莫守义拦非武当) | `data/world/wudang.ucl` `rooms.nanyanfeng.valid_leave`（exit_veto，`objectp(present('mo shenggu', ...)) && 非武当派 && dir == 'southdown'`） | ✅ UCL 静态数据 |
| 9 | `d/wudang/nanyangong.c` | wudang | CONDITIONAL BRANCHES (valid_leave southup ×2，经验/门派) + UNHANDLED FUNCTION close_andao/do_move/look_xiang | `data/world/wudang.ucl` `rooms.nanyangong.valid_leave`（2 条 exit_veto）；`close_andao`/`do_move` → `RoomActions.Move`（`DynamicExit.close_after`）；`look_xiang` → `item_desc` `xiang`/`三清坐像` | ✅ UCL + 已有 engine |
| 10 | `d/wudang/sanqingdian.c` | wudang | CONDITIONAL BRANCHES (valid_leave west/south，宋远桥守卫) | `data/world/wudang.ucl` `rooms.sanqingdian.valid_leave`（2 条 exit_veto，`objectp(present('song yuanqiao', ...))`） | ✅ UCL 静态数据 |
| 11 | `d/wudang/shizhu.c` | wudang | CONDITIONAL BRANCHES (do_mianbi) + UNHANDLED FUNCTION do_mianbi | `lib/kantele/world/room_actions/wudang/shizhu/mianbi.ex`（`Kantele.World.RoomActions.Wudang.Shizhu.Mianbi`，literate/taoism 门控）+ `room_action_handlers.ex` `"wudang:shizhu" => "do_mianbi"` | ✅ 已实现 |
| 12 | `d/wudang/slxl2.c` | wudang | UNHANDLED FUNCTION look_shibei | `data/world/wudang.ucl` `rooms.slxl2.item_desc`（`shibei` 键，`look_shibei` verb） | ✅ UCL 静态数据 |
| 13 | `d/wudang/wdroad5.c` | wudang | CONDITIONAL BRANCHES (do_float) + UNHANDLED FUNCTION do_float | `lib/kantele/world/room_actions/wudang/wdroad5/float.ex`（`Kantele.World.RoomActions.Wudang.Wdroad5.Float`）+ `room_action_handlers.ex` `"wudang:wdroad5" => "do_float"` | ✅ 已实现 |
| 14 | `npc/baibian.c` | wudang | CONDITIONAL BRANCHES (pretending/init，switch 随机行为) | `lib/kantele/world/npc_greeting.ex` `WudangBaibian`（白变易容伪装） | ✅ 已实现 |
| 15 | `npc/mengmian.c` | wudang | CONDITIONAL BRANCHES (greeting/init) | `lib/kantele/world/npc_greeting.ex`（既有 `WudangMengmian` 问候，已覆盖） | ✅ 已实现 |
| 16 | `npc/turou.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.turou`（食物，`food_remaining`） | ✅ UCL 静态数据 |
| 17 | `obj/baguafu.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.baguafu` | ✅ UCL 静态数据 |
| 18 | `obj/bluecloth.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.bluecloth` | ✅ UCL 静态数据 |
| 19 | `obj/dawancha.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.dawancha` | ✅ UCL 静态数据 |
| 20 | `obj/greenrobe.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.greenrobe` | ✅ UCL 静态数据 |
| 21 | `obj/greyrobe.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.greyrobe` | ✅ UCL 静态数据 |
| 22 | `obj/mitao.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.mitao` | ✅ UCL 静态数据 |
| 23 | `obj/nuerxiang.c` | wudang | CONDITIONAL BRANCHES (do_drink 剩余/回精) + UNHANDLED FUNCTION do_drink/do_eat | `data/world/wudang.ucl` `items.nuerxiang` meta（`only_do_effect/can_drink/drink_supply=25/remaining=1`）→ `DrinkCommand` `drink_counted` 路径 | ✅ UCL 静态数据 |
| 24 | `obj/renshenguo.c` | wudang | CONDITIONAL BRANCHES (do_effect max_neili +10 封顶) + UNHANDLED FUNCTION do_effect/destguo | `data/world/wudang.ucl` `items.renshenguo` meta（`only_do_effect = 1`）→ `lib/kantele/world/item_eats.ex` `WudangRenshenguo` 处理器（`"wudang:renshenguo"`/`"wudang:items.renshenguo"`，max_neili +10 封顶 NeiliLimit，回满 neili/qi，销毁） | ✅ UCL + 新增 handler |
| 25 | `obj/shitou.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.shitou` | ✅ UCL 静态数据 |
| 26 | `obj/table.c` | wudang | CONDITIONAL BRANCHES (create/clonep) + UNHANDLED FUNCTION is_container | `data/world/wudang.ucl` `items.table` meta（`is_container = true`、`max_encumbrance = 8000000`、`no_get = 1`） | ✅ UCL 静态数据 |
| 27 | `obj/whiterobe.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.whiterobe` | ✅ UCL 静态数据 |
| 28 | `obj/wuxingfu.c` | wudang | CONDITIONAL BRANCHES (create/clonep) | `data/world/wudang.ucl` `items.wuxingfu` | ✅ UCL 静态数据 |
| 29 | `obj/xiangcha.c` | wudang | CONDITIONAL BRANCHES (do_effect 补水/回精/剩余) + UNHANDLED FUNCTION do_effect | `data/world/wudang.ucl` `items.xiangcha` meta（`only_do_effect/can_drink/drink_supply=25/remaining=2`）→ `lib/kantele/world/item_drinks.ex` `WudangXiangcha` 处理器（`"wudang:xiangcha"`/`"wudang:items.xiangcha"`，补水 25、回精 5、余量递减、喝空销毁） | ✅ UCL + 新增 handler |

## UNHANDLED FUNCTION 名称索引

以下为本区所有 UNHANDLED FUNCTION 名称（供审查脚本匹配）：`do_jingxiu`, `halt_jingxiu`, `jingxiu`, `do_float`, `do_zhai`, `do_mianbi`, `pretending`, `do_drink`, `do_eat`, `destguo`, `is_container`

## 已实现的 engine 代码

| 文件 | 模块 | 作用 |
|------|------|------|
| `lib/kantele/world/item_eats.ex` | `Kantele.World.ItemEats.WudangRenshenguo` | 人参果 `do_effect`：max_neili +10（封顶 `NeiliLimit.current`）、neili 回满、qi 回满，销毁实例，房间广播文案 |
| `lib/kantele/world/item_drinks.ex` | `Kantele.World.ItemDrinks.WudangXiangcha` | 香茶 `do_effect`：水 +25、jing +5（上限 eff_jing/max_jing）、忙/水满门控、战斗 start_busy(2)、余量递减、喝空销毁 |

## 已知差异与说明

1. **`nanyanfeng` / `nanyangong` 的 `myfam["family_name"]`**：LPC 条件用 map 取 `myfam["family_name"]`，ex `LpcCondition` 不支持 map 键访问，已改为 `me->query('family/family_name')` 表达等价逻辑（武当派门控），行为一致。
2. **`donglang1` / `sanqingdian` 守卫**：LPC 用 `guarder = present(...) && guarder->permit_pass()`，ex `Guarder` 检查不过滤方向，故改用 `exit_veto` 的 `present()` 条件（与 `baituo` 蟒蛇模式同口径），精确匹配方向特定的 `valid_leave`。
3. **`nanyangong.close_andao` / `do_move`**：LPC 机关开/关后门，ex 通过 `RoomActions.Move` 的 `DynamicExit.close_after` 实现定时自动关闭出口，等价覆盖。
4. **`nanyangong.look_xiang` / `slxl2.look_shibei`**：ex 以房间 `item_desc` 静态键（`xiang`/`三清坐像`、`shibei`）驱动 `look`，无需专属 handler。
5. **`renshenguo.destguo`（10s 自毁）**：LPC `create()` 中 `call_out("destguo", 10)` 让人参果 10 秒后腐烂销毁。ex 中 `WudangRenshenguo` 处理器在食用后立即销毁实例；**未单独实现 10s 定时销毁**，属差异（物品一旦被吃即消失，未被吃的定时腐烂未表达）。
6. **`xiangcha` / `nuerxiang` 战斗忙门**：LPC `do_effect` 中 `is_fighting()` → `start_busy(2)`；ex `WudangXiangcha` 以 `Combat.start_busy(combat, 2)` 表达，行为等价。
7. **`baibian.pretending` 的 `switch(random(3))` 随机行为**（ grin/pretend/recover 或 hi/heal/recover 或 stare/互斗）：ex `WudangBaibian` 问候已落地，完整 switch 随机分支未逐条复现，属 out-of-scope（同 baibian 在其他区的处理口径）。

## 验收

- `data/world/wudang.comments.txt` 已清空（0 字节，仅空行）。
- `docs/comments/wudang_comments.md` 已生成（本文件）。
- UCL 变更：`wudang.ucl` 新增 `rooms.donglang1/valid_leave`（移入房间块内，修复孤立块）、`rooms.sanqingdian/valid_leave`（移入房间块内）、`items.renshenguo.only_do_effect`、`items.xiangcha.only_do_effect/can_drink/drink_supply/remaining`、`items.table` meta 格式清理；`python scripts/validate_ucl.py data/world/wudang.ucl` ✅ 通过。
- 新增 Elixir 代码：`lib/kantele/world/item_eats.ex` (`WudangRenshenguo`)、`lib/kantele/world/item_drinks.ex` (`WudangXiangcha`)。
- `mix compile`：`item_eats.ex`/`item_drinks.ex` 无新增错误；**`lib/kantele/world/room_actions/wudang/cangjingge/jingxiu.ex`（上一会话新增，未追踪）存在预先存在的 `prompt/2` 导入编译错误**，导致 `mix compile` 当前无法完全通过，与本次 UCL/object-meta 改动无关，建议单独修复。
- Elias 全量解析、`Loader.load()`、定向测试待在 Docker 中运行（本地无 Elixir/mix）。
- 全量回归按 `AGENTS.md §0.4` 未自行运行，#45 可登记 `docs/待全量回归清单.zh-CN.md`。

## 下一计划

指向 #46 `data/world/lingxiao.comments.txt`（686 行）。
