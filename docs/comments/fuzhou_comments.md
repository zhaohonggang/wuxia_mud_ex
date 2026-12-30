# #41 `data/world/fuzhou.comments.txt` 迁移记录

- 源：`C:/files/git/mud/d/fuzhou/**`；生成清单：`data/world/fuzhou.comments.txt`（555 行，25 个生成块）。
- 目标：`data/world/fuzhou.ucl`、`data/world/clone_lib.ucl`、`lib/kantele/**`、定向测试 `test/kantele/world/fuzhou_comments_test.exs`。

## 一、逐块核对（已有实现 / 非缺口）

| 生成块 | LPC 源 | 核对结论 |
|---|---|---|
| `houyuan.c` | `do_break men` / `close` | 已实现：`RoomActions.Fuzhou.Houyuan.Break` + 共享 `RoomActions.Break`（内力 ≥200 开 south→`fuzhou:laozhai`、扣 200、5 秒后 `close` 播坍塌、不足内力清零），`room_action_handlers.ex` 已注册。 |
| `laozhai.c` | `do_break men` / `close` | 已实现：`RoomActions.Fuzhou.Laozhai.Break`（开 north→`fuzhou:houyuan`，其余同）。 |
| `mishi.c` | `look_hua` / `look_liang` | 已实现：`data/world/fuzhou.ucl` `item_desc.hua`（`score_tiers` 三档，≥3000 置 `marks/辟1`）、`item_desc.liang`（`player_temp_branch`，`gate_temp = "marks/辟1"`、`room_key = "move"`、置 `marks/辟2`）；消费端 `ItemDescHandlers.ScoreTiers` / `PlayerTempBranch`。 |
| `npc/linzhennan.c` | `ask_pixie` | 已实现：`fuzhou.ucl` `inquiries`「辟邪剑法」`kind = "hostile"` → `InquiryHandlers.Hostile` 放话 + `NpcAttack.kill_ob`。 |
| `npc/chen.c` | `greeting` switch 池、`init` | 已实现：`characters.chen` 已有 `init`（`greet_delay = 1`、`add_actions = ["list","buy"]`）与两句 `greetings` 池，由 `MoveEvent.greet/2` 静态池随机择一广播。 |
| `npc/xiaoer2.c`、`npc/xiaoer3.c` | `greeting` switch 池 | 已实现：两个 NPC 块的 `greetings` 池已在 UCL，随机择一 + `{respect}` 渲染。 |
| `npc/obj/*.c`（`bluecloth`、`cloth`、`fotiaoqiang`、`fuchen`、`jiuping`、`xiuhua`、`yadan`、`zongzi`）、`npc/flower_shoe.c`、`obj/pink_cloth.c` | `create()` 静态字段 | 大部分已在 UCL；本轮补齐 `food_remaining` / `food_supply` / `liquid` / `max_liquid` / `liquid_type` / `xiuhua.messages` 等（见下）。 |

## 二、本轮补齐的缺口

1. **`liang.c::init()` 首次发现葵花宝典**（`RoomItemInit.on_enter(conn, "fuzhou:liang", present_fun)`）
   - LPC `create()` 中 `"/clone/lonely/book/kuihua3"->foo()` 把红袈裟移到 `/d/fuzhou/liang`；`init()` 检查 `present("jia sha", this_object())` 后首次给予 `exp = 10000+random(3000)`、`pot = 3000+random(300)`、`sc = 10+random(50)` 并置 `skybook/xiaoao/baodian = 1`（`meta.env` 路径键）；重复进入仅播「你刚跃上房梁，顿时发现一件袈裟摆放其中。」。
   - `clone_lib.ucl` 新增 `items "kuihua3"`（别名 `jia sha`/`jia`/`sha`/`cloth`、`no_sell = 1`、`armor = 25`、穿戴文案），`fuzhou.ucl` 新增 `room_items "liang"` 放置该袈裟，使 `present("jia sha")` 门控可达。
   - 中文数字用 `Kantele.Util.ChineseNumber.to_chinese/1`，保留 LPC 原文中的 `潜\n能` 断行。

2. **`mishi.c::do_jump liang`**（新 `RoomActions.Fuzhou.Mishi.Jump`，注册 `fuzhou:mishi` `do_jump`）
   - 参数非 `liang` → `:not_handled`；缺 `marks/辟2` → 「什么？」；`dex < 40` → 「你试图跳上房梁，无奈身法不够敏捷，只好做罢。」。
   - 成功：处理 `deep_inventory(me)` 中被背/被骑角色（骑乘者清 `is_riding` 并播「从$n上飞身跳下」，其余播「将…从背上放了下来，躺在地上」）、房间 state `"move" = 1`、旧房广播（排除本人）、本人文案、移至 `fuzhou:liang`、新房广播（排除本人）。

3. **`mishi.c::valid_leave` 清标记**（`RoomLeaveHandlers`）
   - 为 `fuzhou:mishi` 增加 `delete_temp_on_exit: %{"*" => ["marks/辟1", "marks/辟2"]}`，并在 `apply_leave/4` 支持 `"*"` 通配方向键。

4. **`rongcheng2.c::valid_leave` 离房清房租**（`RoomLeaveHandlers`）
   - `fuzhou:rongcheng2` `dir == "out"` 清 `rent_paid`。

5. **`rongcheng.c` / `yamen.c` `valid_leave` 条件核对**
   - 三条条件（`! me->query_temp('rent_paid') && dir == 'up'`、`me->query_temp('rent_paid') && dir == 'west'`、`objectp(ob = present('ge shiha',environment(me))) && dir != 'east' && living(ob)`）均被 `LpcCondition` 判定为 `direction_scoped?` + `enforceable?`，`config/config.exs` 中 `enforce_exit_vetoes: true`，运行时由 `Room.check_exit_vetoes/4` 实际拦截。

6. **`npc/xiaoer.c::accept_object` 房租标记**（新 `Kantele.World.FuzhouXiaoerAccept`）
   - `fuzhou.ucl` `characters.xiaoer.accept` 首条改为 `kind = "fuzhou_xiaoer" min = 5000`；`Loader.parse_accept_rules/1`、`GiveEvent` 分发/短路/`rule_hit` 同步接入。
   - 收 >= 5000 钱币时向赠予者发 `give_character_object/result` 回执，含 `temp_set: %{"rent_paid" => 1}` 与「小二一哈腰，说道：多谢您老，客官请上楼歇息。」。

7. **`npc/xiaofan.c::greeting` 女性分支**（`NpcGreeting.FuzhouXiaofan`）
   - `PlayerState.gender(player) == "女性"` 时 `:skip`，否则广播「小贩吆喝道：大力丸，大力丸，一夜管睡百姑娘！」。
   - 区域块经 loader 生成 hash id（如 `231ae78d`），故 `fuzhou.ucl` `characters.xiaofan` 增唯一别名 `"fuzhou xiaofan"` 并注册进 `NpcGreeting.alias_handler/1`（避免与其余 zone 的通用 `"seller"` 别名冲突）。

8. **`npc/obj/tiexiang.c::setup`/`do_climb`**（新 `ItemActions.FuzhouTiexiang`）
   - `setup` 初始化 `name`/`weight`/`value` 等静态属性，由 UCL `items.tiexiang` 静态项直接承载，无独立 EX 模块。
   - UCL 物品动作 `climb = "do_climb_tiexiang"`；错词提示「你要往哪儿爬？」、已爬提示「你怎么爬个没完没了？」、成功播「爬上箱子」并置 `marks/跳1`。

9. **`obj/jiasha.c::setup`/`do_move`**（新 `ItemActions.FuzhouJiasha`）
   - `setup` 初始化 `name`/`weight`/`value` 等静态属性，由 UCL `items.jiasha` 静态项直接承载，无独立 EX 模块。
   - UCL 物品动作 `move = "do_move_jiasha"`；非巫师（`meta.password` 为空）播毒气并 `Damage.die/1`；巫师播「呛得$N直打喷嚏」。
   - **LPC 原版死分支**：`jiasha.c` 先 `set("book_got", 1)` 再判 `! query("book_got")`，故「滚出一本书到怀中 / new("/clone/book/kuihua")」恒不可达；忠实保留该顺序，不擅自修复。

10. **静态物品字段补齐**（`fuzhou.ucl`）
    - `fotiaoqiang`：`food_remaining = 10`、`food_supply = 100`。
    - `yadan`：`food_remaining = 1`、`food_supply = 80`。
    - `zongzi`：`food_remaining = 3`、`food_supply = 50`。
    - `jiuping`：`max_liquid = 15`、`liquid_type = "alcohol"`、`liquid = { type = "alcohol", name = "福建老酒", remaining = 15, drunk_apply = 3 }`。
    - `xiuhua`：`messages = { wield = "{npc}用拇指和食指从鬓间拈出一根{name}。" unwield = "{npc}将手中的{name}插回鬓间。" }`。

## 三、已知差异（不丢信息）

- `fuzhou.ucl` 中部分布衣/鞋/针/食品带 `female_only = 1`、`armor_prop = { armor = 1, personality = 3 }`，原 LPC 对应文件未设置这些字段；这是历史转换器按通用模板引入的多余字段，按「ex 可多于 LPC」保留，不删除。
- `obj/jiasha.c` 的 `book_got` 死分支如上所述照原版保留。
- `mishi.c::do_jump` 的 `deep_inventory(me)` 被背角色在 ex 侧无通用 `carrying` 角色实例表，当前通过 `conn.private[:fuzhou_mishi_carried]` 注入，骑乘者走 `meta.temp["is_riding"]`；这与 ex 现有骑乘系统一致。
- `clone_lib.ucl` 新增的 `kuihua3` 仅补齐静态外观、穿戴文案与房梁摆放；`du`/`study`/`yanjiu`/`research` 研习动作属于 `clone/` 清理范围，不在本区 `.comments.txt` 内。

## 四、验收

- `mix compile` exit 0；`python scripts/validate_ucl.py data/world/fuzhou.ucl` / `data/world/clone_lib.ucl` 全部通过。
- 77 个 UCL 全量 Elias 解析：`TOTAL=77 GOOD=77 BAD=0`。
- `Kantele.World.Loader.load()`：`rooms=4410 zones=77 items=2190 chars=3438`（较 #40 新增 `clone_lib:kuihua3` 一件物品，0 错误 0 unresolved）。
- 定向测试 `test/kantele/world/fuzhou_comments_test.exs`：`9 tests, 0 failures`。
- 更广回归分批（防 Docker OOM）：comments 批 `128 tests, 0 failures` + handler/dispatcher 批 `203 tests, 0 failures` = 合计 `331 tests, 0 failures`（不含已知过期 `register_comments_test.exs:128`）；同步刷新 `room_action_handlers_test.exs` 精确列表补 `fuzhou:mishi`。
- 排障中发现并修复两处真实运行期缺陷：`RoomActions.Fuzhou.Mishi.Jump` 把 `me->query_dex()` 误用 `Stats.skill/2`（技能表）而非 `Stats.dex/2`（基础属性），导致永远判定身法不足；`RoomItemInit.on_enter/3` 的 `fuzhou:liang` 分支读 `conn.character` 而非 `current(conn)`，链式重入会重复发放葵花宝典奖励。
- `data/world/fuzhou.comments.txt` 已清空；本批未 commit/push（待用户授权）。
