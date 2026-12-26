# zhongzhou_comments.md — .comments.txt 迁移记录（Zone: zhongzhou）

源文件：`data/world/zhongzhou.comments.txt`（497 行，20 个块）
迁移目标：全部验证 → 迁移至本文档 → 清空 `.comments.txt`

---

## 1. miaojia_chufang.c — `do_serve`（苗家厨房领饭菜）

**LPC 源**：`d/zhongzhou/miaojia_chufang.c::do_serve`
```c
if (me->query("family/family_name") != "中原苗家")
    return notify_fail("厨师大眼一瞪，说道：你又不是苗家的，吃白食啊？\n");
if (present("rice", this_player()) || present("soup", this_object()))
    return notify_fail("厨师眉头一皱，说道：吃完了再拿，别浪费食物。\n");
if (query("ricewater") > 0) {
    message_vision("厨师将热气腾腾的饭菜递到你手中，笑道：你慢用。\n", me);
    food = new("/d/kaifeng/obj/rice"); water = new("/d/kaifeng/obj/soup");
    food->move(me); water->move(me); add("ricewater", -1);
} else message_vision("厨师对$N歉声道：嗨，吃的喝的都没了。\n", me);
```
`create()` 置 `set("ricewater", 5)`。

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/zhongzhou/miaojia_chufang.ex`（`MiaojiaChufang.run/2`，门序/文案逐字对齐）并注册 `room_action_handlers.ex` `"zhongzhou:miaojia_chufang" => "do_serve"`；`ricewater` 初值 5 存房间 state `"ricewater"`（测试可经 `conn.private.miaojia_chufang_ricewater` 注入）；发 `kaifeng:rice` + `kaifeng:soup`。

**差异**：`present("soup", this_object())` 按 LPC 原文查房间地上（非玩家背包），保留原版语义；ANSI 色码剥离，`$N` → `{npc}`。

---

## 2. miaojia_houting.c — `valid_leave`（苗人凤拦阻外人）

**LPC 源**：`d/zhongzhou/miaojia_houting.c::valid_leave`
```c
if (dir == "north" || dir == "south")
    if ((string)me->query("family/family_name") != "中原苗家"
        & objectp(present("miao renfeng", environment(me))))
        return notify_fail("苗人凤眉头微微一皱，喝道：阁下未免太过放肆，是瞧不起苗某人吗？\n");
```

**ex 实现（本次补齐）**：UCL 原 `condition` 为 LPC 原文且 `direction = ~`（不生效）；替换为 `zhongzhou_miaojia_houting(me, dir)` 的 `north` / `south` 两条 `valid_leave`。新增 `lib/kantele/world/trap/zhongzhou_miaojia_houting.ex` 并在 `trap.ex` 注册 `:zhongzhou_miaojia_houting`，按方向 + 门派 + 苗人凤在场判定。苗人凤不 `inherit F_GUARDER`，故走 trap 通道而非 `meta.guarder`。

**差异**：`&`（LPC 按位与，两侧均为 0/1）按逻辑与等价实现；`environment(me)` 取房间 NPC 列表/映射。

---

## 3. miaojia_houyuan.c — `do_think`（参悟假山苗家内功）

**LPC 源**：`d/zhongzhou/miaojia_houyuan.c::do_think`（`think jiashan`）
门序：`arg != "jiashan"` → `is_busy` → `miaojia-neigong` `<1` / `<100` / `>180` → `!can_improve_skill` → `jing < 80` → `jing - 60`、`improve_skill("miaojia-neigong", int + (clever ? 9 : 0))`、`start_busy(random(2))`、广播「\n$N聚精会神的参详假山上所记载的心法，似有所悟。\n」、私发「你对「苗家内功」有了新的领悟。\n」。

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/zhongzhou/miaojia_houyuan.ex` 并注册 `room_action_handlers.ex` `"zhongzhou:miaojia_houyuan" => "do_think"`；`Vitals.damage(:jing, 60)`、`LearnGate.can_improve_skill?/2`、`SkillUpgrade.improve/2` 逐级提升、`Combat.start_busy(random(2))`。

**差异**：`living(me)` 恒真；技能键兼容 `miaojia-neigong` / `miaojia_neigong`；ANSI 色码剥离。

---

## 4. miaojia_men.c — `valid_leave`（锺兆文守卫大门）

**LPC 源**：`d/zhongzhou/miaojia_men.c::valid_leave`
```c
if (dir != "east" || !objectp(wen = present("zhong zhaowen", this_object())))
    return ::valid_leave(me, dir);
return wen->permit_pass(me, dir);
```

**ex 实现（本次补齐）**：`zhongzhou.ucl` `rooms.miaojia_men` 增 `behavior = "guarded_exit"` + `behavior_config = { guard_npc = "zhong zhaowen" guard_directions = ["east"] permit_module = "Kantele.Npc.Guarder" permit_function = "permit_pass" }`。`clone_lib.ucl` `characters.miao_wen` 已配 `meta.guarder.family = "中原苗家"`、`refuse_other` / `refuse_carry` 自定义文案及 `coagents`（苗人凤助战），与 `room.ex::check_guarders` 对接。

**差异**：仅 `east` 方向设卡，`west` 直接 `::valid_leave`，与 LPC 一致。

---

## 5. miaojia_shufang.c — `do_think` / `do_canwu`（壁画掌法与云中探爪）

**LPC 源**：`d/zhongzhou/miaojia_shufang.c`
- `do_think("tu")`：门序 busy → `strike`/`chongtian-zhang` 均 ≥30 且非均 >149 → `jing ≥ 50` → `jing - 30`、各 `improve_skill(int*3/2)`（<150 且可提升）、`start_busy(random(2))`、广播「\n$N聚精会神的参详图中所记载的掌法，似有所悟。\n」、私发「你对「基本掌法」和「白鹤冲天掌」有了新的领悟。\n」。
- `do_canwu("wall"|"shu")`：门序 `can_perform/panlong-zhao/tan` → `panlong-zhao` 存在 → `<130` → busy → `potential < learned_points + 10` → `jing < 30` → `jing - 25`、`learned_points + 10`、`start_busy(2)`、广播「$N仔细翻看案台上的诸多书籍，阅读其中每个细节。\n」；`random(20) < 18` 仅提示「你对越空盘龙爪有了更深的理解，但尚需进一步的参悟。\n」，否则领悟「云中探爪」：`claw`×3、`panlong-zhao`×3、`martial-cognize`×1 各 `improve_skill(..., 1500000)` 并 `set("can_perform/panlong-zhao/tan", 1)`。

**ex 实现（本次补齐）**：新增 `lib/kantele/world/room_actions/zhongzhou/miaojia_shufang.ex` 并注册 `room_action_handlers.ex` `"zhongzhou:miaojia_shufang"` 的 `do_think` / `do_canwu`；`can_perform/panlong-zhao/tan` 落 `PlayerMeta.marks`（与 `CombatSkill.mark?/2` 同构），`potential - learned_points` 用 `Stats.available_potential/1`，`add("learned_points", 10)` 用 `Stats.spend_potential/2`，测试可经 `conn.private.miaojia_shufang_roll` 注入掷骰。

**差异**：LPC `improve_skill(skill, 1500000)` 在原版由实战经验上限自然截断，ex 每成功一次 +1 级并逐次过 `LearnGate.can_improve_skill?/2`。

---

## 6. npc/smith.c — 铁匠（`/inherit/char/smith.c` + `F_DEALER`）

**LPC 源**：`d/zhongzhou/npc/smith.c`（`title = "甲胄店老板"`、`combat_exp 400`、`vendor_goods` 3 件、基类 `inquiries` 的 `job`/`工作`/`repair`/`修理`）。

**ex 现状**：`zhongzhou.ucl` `characters.smith` 已完整落地 `title`、`combat`、`inquiries`（`smith_job`）、`goods`（3 件）、`carry`，由通用 shop/repair 通道承接。

**差异**：`F_DEALER` / 基类继承以 UCL 数据等价承载；转换器臆造的 `brain = brains.dealer` 已注释。

---

## 7. npc/wupanbing.c — 巫攀冰（`F_DEALER`）

**LPC 源**：`d/zhongzhou/npc/wupanbing.c`（`chat_chance 5` 三句闲聊、5×`mbook1` + 5×`mbook2`、`init` buy/list）。

**ex 现状**：`zhongzhou.ucl` `characters.wupanbing` 已落地 `chats`/`chat_chance`（编译进 brain 的 `ChatChance` + `ChatAction` 节点）、`carry` 10 本书、`init.add_actions = ["buy", "list"]`、四项技能。

**差异**：`call_out` 闲聊以 brain `ChatChance` 冷却门控实现（防自激刷屏）。

---

## 8. npc/yaodezhong.c — 姚德忠（`F_BANKER`）

**LPC 源**：`d/zhongzhou/npc/yaodezhong.c`（`init` 8 个银行动作：`check`/`chazhang`/`convert`/`duihuan`/`deposit`/`cun`/`withdraw`/`qu`）。

**ex 现状**：`zhongzhou.ucl` `characters.yaodezhong` 已落地 8 个 `init.add_actions`、属性/技能与 carry，由 `BankCommand` 通用通道承接。

**差异**：`F_BANKER` 继承以 UCL 数据等价承载。

---

## 9. npc/zhaolaoban.c — 赵德言（`F_DEALER`）

**LPC 源**：`d/zhongzhou/npc/zhaolaoban.c`（`vendor_goods` 4 件、`init` list/buy）。

**ex 现状**：`zhongzhou.ucl` `characters.zhaolaoban` 已落地 `goods` 4 件、`init.add_actions = ["list", "buy"]`、combat/carry。

**差异**：无。

---

## 10. npc/zhousongtian.c — 周松天（`F_DEALER` / `unconcious` / `die`）

**LPC 源**：`d/zhongzhou/npc/zhousongtian.c`
```c
void unconcious() { die(); }
void die() { message_vision("\n$N死了。\n", this_object()); destruct(this_object()); }
```
`redeem(string arg)` 仅前向声明、无函数体。

**ex 实现（本次补齐）**：`zhongzhou.ucl` `characters.zhousongtian` 增 `unconcious = "die"` 与 `death_msg = "\n{npc}死了。\n"`（沿用 #34 的 `NonPlayerMeta.death_msg` + `CombatEvent.death_broadcast/1`）。

**差异**：`redeem` 为 LPC 空声明，无行为可移植。

---

## 11–20. npc/obj/*.c — 10 件静态物品

| 文件 | LPC 关键属性 | ex 落地 |
|---|---|---|
| `baozi.c` | `food_remaining 3`、`food_supply 20`、value 50 | **本次补齐** `meta.food_remaining = 3`（原有 `food = 20`） |
| `beixin.c` | `armor_prop/armor 6`、material leather | UCL 已有 `armor = 6` |
| `changjian.c` | `init_sword(25)`、wield/unwield msg | UCL 已有 `damage = 25`、`skill_type = "sword"`、`messages` |
| `gangdao.c` | `init_blade(20)`、wield/unwield msg | UCL 已有 `damage = 20`、`skill_type = "blade"`、`messages` |
| `goupi.c` | `armor_prop/armor 5` | UCL 已有 `armor = 5` |
| `jitui.c` | `food_remaining 4`、`food_supply 20`、`init_hammer(1)`、`finish_eat()` → 「啃得精光的鸡腿骨头」(aliases `bone`, weight 150) | **本次补齐** `meta.food_remaining = 4`、`finish_eat_to = "zhongzhou:jitui_bone"`、新增 `items.jitui_bone`；`Item.Meta` 增 `:finish_eat_to`、`Loader.parse_item_meta/2` 解析、`EatCommand.eat_food/5` 最后一口保留实例 id 并换 `item_id`（通用通道，后续 changan/chengdu/city 等区可复用） |
| `kusang.c` | `init_staff(35)`、`rigidity 100` | **本次补齐** `meta.rigidity = 100`（`Item.Meta` 增 `:rigidity` + loader 解析） |
| `lingpai.c` | `init_staff(35)`、`rigidity 100` | **本次补齐** `meta.rigidity = 100` |
| `yaofang.c` | unit 张、material paper | UCL 已有 |
| `zhaohun.c` | `init_staff(35)`、`rigidity 100` | **本次补齐** `meta.rigidity = 100` |

**差异**：`finish_eat()` 后 `$N将剩下的炸鸡腿吃得干干净净。` 使用原食物名（LPC `eat.c` 也是先播文案再调 `finish_eat()`）；`rigidity` 为原版武器耐久属性，ex 战斗层暂无消费端，按零信息丢失原则落地字段。

---

## 验收

- `mix compile` exit 0；`python scripts/validate_ucl.py data/world/zhongzhou.ucl` 通过
- 77 个 UCL 全 Elias 解析 + `Loader.load()`：`TOTAL=77 GOOD=77 BAD=0`、`LOAD_OK rooms=4410 zones=77 items=2188 chars=3438`
- 定向测试 `test/kantele/world/zhongzhou_comments_test.exs`：`7 tests, 0 failures`
- 更广回归（12 个 comments 测试 + `room_item_init` / `npc_greeting` / `accept_command` / `combat`）：`133 tests, 0 failures`（不含已知过期的 `register_comments_test.exs:128` 精确列表断言）
- `data/world/zhongzhou.comments.txt` 已清空
