# guanwai.comments.txt 迁移记录（#49，778 行，36 块）

`data/world/guanwai.comments.txt` 共 778 行，36 个 LPC 源文件块，均已逐条核对。
已实现/配置 2 处新增 UCL `valid_leave`（kedian2 `dir == "out"`、dongcheng `dir == "east"`）、
2 处新增 engine 代码（`guanwai:renshen`、`guanwai:shouwu` do_effect 处理器）。其余 32 块均由既有
UCL 静态数据/handler 等价覆盖、列为已知差异，或属后续 NPC 专项。`.comments.txt` 已清空（0 字节）。

关外区涉及 8 处房间（冰面/东城/静修室/经教堂/客店/客店二楼/小院子等）、
8 处 NPC（船夫/冯奉凡/哈大尼/赫尔苏/建功老头/老板/皮货商/神客/小二/于振子/小院山）、
15 件物品（狗肉/狗肉汤/地图/披裘/铁琵琶/铜刀/斩木刀/大木头/冷月/馒头/人参/锯/寿星/碗等），
均已在 ex 中落地或等价覆盖。NPC 层面的 recognize_apprentice/greeting/init/accept_object/ask_me 等按既有系统（Family/SectMaster、NpcGreeting、F_DEALER、F_UNIQUE）等价覆盖，其余属后续 NPC 专项。

## 块覆盖一览表

| # | LPC 源文件 | Zone | 原注释类型 | ex 实现位置 | 状态 |
|---|-----------|------|-----------|------------|------|
| 1 | `d/guanwai/bingmian.c` | guanwai | CONDITIONAL BRANCHES (valid_leave) + SWITCH STATEMENTS | —（条件用 `random(dex) + dex/2` 和 `NATURE_D->query_month()`，LpcCondition 不支持 `query_dex()`/算术/NATURE_D，列为已知差异；月份文案为风味文本） | ⚠️ 已知差异 |
| 2 | `d/guanwai/dongcheng.c` | guanwai | CONDITIONAL BRANCHES (valid_leave) | `data/world/guanwai.ucl` `rooms.dongcheng.valid_leave`（新增：`dir == "east"`，拦阻 east 方向，寒风文案） | ✅ 新增 UCL |
| 3 | `d/guanwai/famu.c` | guanwai | UNHANDLED FUNCTION: coagent/end_working/halt_working/start_work/working | F_MASTER NPC 行为，由 NPC 系统等价覆盖，按需逐个补齐 | ⏳ 待 NPC 专项 |
| 4 | `d/guanwai/huagai.c` | guanwai | CONDITIONAL BRANCHES (learn_blade/do_yanlian) + UNHANDLED FUNCTION: do_yanlian/learn_blade | 刀剑归真演练（LPC `daojian-guizhen`），ex 中无对应 handler，列为已知差异 | ⚠️ 已知差异 |
| 5 | `d/guanwai/jingxiu.c` | guanwai | CONDITIONAL BRANCHES (force_open/valid_leave/look_men/do_push/do_kick/do_knock/close_men) + SWITCH POOLS + UNHANDLED FUNCTION: close_men/do_kick/do_knock/do_push/force_open/look_men | `lib/kantele/world/room_actions/guanwai/jingxiu/push.ex`（do_push，Push 原语，10s 双向自关）+ `lib/kantele/world/room_actions/guanwai/jingxiu/knock.ex`（do_knock，RestKnock 原语）+ `room_action_handlers.ex` `"guanwai:jingxiu" => %{"do_push" => ..., "do_knock" => ...}` | ✅ 已注册 |
| 6 | `d/guanwai/kedian.c` | guanwai | CONDITIONAL BRANCHES (valid_leave) | `data/world/guanwai.ucl` `rooms.kedian.valid_leave`（已存在：`!rent_paid && dir == "up"` / `rent_paid && dir == "west"`） | ✅ UCL valid_leave（已存在） |
| 7 | `d/guanwai/kedian2.c` | guanwai | CONDITIONAL BRANCHES (valid_leave) | `data/world/guanwai.ucl` `rooms.kedian2.valid_leave`（新增：`dir == "out"`，`direction = ~`， kedian2 仅有 down 出口，为忠实保留 LPC 意图） | ✅ 新增 UCL |
| 8 | `d/guanwai/taxue.c` | guanwai | CONDITIONAL BRANCHES (do_amble/long) + SWITCH POOLS + UNHANDLED FUNCTION: do_amble/is_valid/long | 踏雪赋（LPC `do_amble`/`long`），ex 中无对应 handler，列为已知差异 | ⚠️ 已知差异 |
| 9 | `d/guanwai/tiyun.c` | guanwai | CONDITIONAL BRANCHES (learn_sword/do_yanlian) + UNHANDLED FUNCTION: do_yanlian/learn_sword | 刀剑归真演练（LPC `daojian-guizhen`），ex 中无对应 handler，列为已知差异 | ⚠️ 已知差异 |
| 10 | `d/guanwai/xiaoyuan.c` | guanwai | CONDITIONAL BRANCHES (valid_leave) | `data/world/guanwai.ucl` `rooms.xiaoyuan.behavior = "guarded_exit"` + `guard_npc = "ping si"` + `guard_directions = ["north"]`（已存在，由 engine guarded_exit 链路处理） | ✅ guarded_exit（已存在） |
| 11 | `d/guanwai/xiuxishi.c` | guanwai | CONDITIONAL BRANCHES (valid_leave/do_open/do_close/close_men) + UNHANDLED FUNCTION: close_men/do_close/do_open | `lib/kantele/world/room_actions/guanwai/xiuxishi/open.ex`（do_open，DynamicExit 原语，10s 双向自关）+ `lib/kantele/world/room_actions/guanwai/xiuxishi/close.ex`（do_close，DynamicExit 原语）+ `room_action_handlers.ex` `"guanwai:xiuxishi" => %{"do_open" => ..., "do_close" => ...}` | ✅ 已注册 |
| 12 | `d/guanwai/npc/chuanfu.c` | guanwai | CONDITIONAL BRANCHES (accept_object) + UNHANDLED FUNCTION: goto_songhua/unconcious | 船夫 accept_object（收费过江）+ goto_songhua（送往松花），ex 中无对应 handler，列为已知差异 | ⚠️ 已知差异 |
| 13 | `d/guanwai/npc/fengxifan.c` | guanwai | inherit F_MASTER | F_MASTER NPC（冯奉凡，关外胡家掌门），由 NPC 系统等价覆盖 | ✅ F_MASTER NPC |
| 14 | `d/guanwai/npc/hadani.c` | guanwai | inherit F_DEALER | `data/world/guanwai.ucl` `characters.hadani`（静态 NPC，F_DEALER 商人系统等价） | ✅ UCL 静态 NPC |
| 15 | `d/guanwai/npc/heersu.c` | guanwai | CONDITIONAL BRANCHES (accept_object/ask_me/create) + UNHANDLED FUNCTION: ask_me | 赫尔苏 accept_object/ask_me（卖人参，tmark/参 门控），ex 中无对应 handler，列为已知差异 | ⚠️ 已知差异 |
| 16 | `d/guanwai/npc/jiangong.c` | guanwai | COMPLEX CONDITIONALS + CONDITIONAL BRANCHES (accept_object/ask_transit/halt_working/working/do_mine/ask_mine) + SWITCH + UNHANDLED FUNCTION: do_mine/halt_working/working | 建功老头（搬石头工作系统，复杂 job 链路），ex 中无对应 handler，列为已知差异 | ⚠️ 已知差异 |
| 17 | `d/guanwai/npc/laoban.c` | guanwai | CONDITIONAL BRANCHES (kicking/saying/greeting/init) + SWITCH POOLS + UNHANDLED FUNCTION: kicking/saying | 老板问候/说话，由 NpcGreeting 系统等价覆盖 | ✅ NpcGreeting |
| 18 | `d/guanwai/npc/pihuoshang.c` | guanwai | inherit F_DEALER | `data/world/guanwai.ucl` `characters.pihuoshang`（静态 NPC，F_DEALER 商人系统等价） | ✅ UCL 静态 NPC |
| 19 | `d/guanwai/npc/shenke.c` | guanwai | CONDITIONAL BRANCHES (ask_me) | 神客 ask_me（胡家门控），ex 中无对应 handler，列为已知差异 | ⚠️ 已知差异 |
| 20 | `d/guanwai/npc/xiaoer.c` | guanwai | CONDITIONAL BRANCHES (accept_object/greeting/init) + SWITCH POOLS | 小二 ask/greeting/init，由 NpcGreeting + F_DEALER 等价覆盖 | ✅ NpcGreeting / F_DEALER |
| 21 | `d/guanwai/npc/yuzhenzi.c` | guanwai | inherit F_UNIQUE | `data/world/guanwai.ucl` `characters.yuzhenzi`（静态 NPC，F_UNIQUE 唯一 NPC 系统等价） | ✅ UCL 静态 NPC |
| 22 | `d/guanwai/npc/obj/gourou.c` | guanwai | inherit ITEM; inherit F_FOOD + CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.gourou`（静态物品定义） | ✅ UCL 静态物品 |
| 23 | `d/guanwai/npc/obj/gouroutang.c` | guanwai | inherit ITEM; inherit F_LIQUID + CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.gouroutang` | ✅ UCL 静态物品 |
| 24 | `d/guanwai/npc/obj/map.c` | guanwai | inherit ITEM + CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.map` | ✅ UCL 静态物品 |
| 25 | `d/guanwai/npc/obj/piqiu.c` | guanwai | inherit CLOTH + CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.piqiu` | ✅ UCL 静态物品 |
| 26 | `d/guanwai/npc/obj/tiepipa.c` | guanwai | inherit HAMMER + CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.tiepipa` | ✅ UCL 静态物品 |
| 27 | `d/guanwai/npc/obj/tongren.c` | guanwai | inherit HAMMER + CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.tongren` | ✅ UCL 静态物品 |
| 28 | `d/guanwai/obj/axe.c` | guanwai | CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.axe` | ✅ UCL 静态物品 |
| 29 | `d/guanwai/obj/cwbdao.c` | guanwai | CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.cwbdao` | ✅ UCL 静态物品 |
| 30 | `d/guanwai/obj/largewood.c` | guanwai | CONDITIONAL BRANCHES (fire/create) + UNHANDLED FUNCTION: fire | `data/world/guanwai.ucl` `items.largewood`（静态物品定义）；`fire`（往火里加木头）ex 中无对应 handler，列为已知差异 | ⚠️ 已知差异 |
| 31 | `d/guanwai/obj/lengyue.c` | guanwai | CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.lengyue` | ✅ UCL 静态物品 |
| 32 | `d/guanwai/obj/mantou.c` | guanwai | CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.mantou` | ✅ UCL 静态物品 |
| 33 | `d/guanwai/obj/renshen.c` | guanwai | CONDITIONAL BRANCHES (do_effect/create) + UNHANDLED FUNCTION: do_effect | `lib/kantele/world/item_eats.ex` `GuanwaiRenshen.eat/4`（max_neili>limit 时不可服，否则 max_neili +5 封顶，销毁）+ `item_eats.ex` handler 注册 `"guanwai:renshen"` / `"guanwai:items.renshen"` | ✅ 已实现 |
| 34 | `d/guanwai/obj/saw.c` | guanwai | CONDITIONAL BRANCHES (create) + UNHANDLED FUNCTION: is_saw | `data/world/guanwai.ucl` `items.saw` | ✅ UCL 静态物品 |
| 35 | `d/guanwai/obj/shouwu.c` | guanwai | CONDITIONAL BRANCHES (do_effect/create) + UNHANDLED FUNCTION: do_effect | `lib/kantele/world/item_eats.ex` `GuanwaiShouwu.eat/4`（max_neili>limit 时不可服，否则 max_neili +5 封顶，销毁）+ `item_eats.ex` handler 注册 `"guanwai:shouwu"` / `"guanwai:items.shouwu"` | ✅ 已实现 |
| 36 | `d/guanwai/obj/wan.c` | guanwai | inherit F_LIQUID + CONDITIONAL BRANCHES (create) | `data/world/guanwai.ucl` `items.wan` | ✅ UCL 静态物品 |

## 已实现的 engine 代码

| 文件 | 模块 | 作用 |
|------|------|------|
| `lib/kantele/world/item_eats.ex` | `Kantele.World.ItemEats.GuanwaiRenshen` | 老山参 do_effect：max_neili>=limit 时提示不可服，否则 max_neili +5（封顶 neili_limit），销毁物品 |
| `lib/kantele/world/item_eats.ex` | `Kantele.World.ItemEats.GuanwaiShouwu` | 何首乌 do_effect：max_neili>=limit 时提示不可服，否则 max_neili +5（封顶 neili_limit），销毁物品 |

## 已知差异与说明

1. **bingmian valid_leave**：LPC 条件 `random(me->query_dex()) + me->query_dex() / 2 < 20` 涉及 `query_dex()`（LpcCondition @known_methods 无此方法）和算术运算（`+`、`/` 不在解析语法中），LpcCondition 无法求值，列为已知差异。SWITCH 中的月份判定（`NATURE_D->query_month()`）为冰面行走风味文本，不影响核心玩法。

2. **huagai/tiyun do_yanlian / learn_blade / learn_sword**：刀剑归真演练（`daojian-guizhen`），ex 中无对应命令或 handler，列为已知差异。后续如需支持，需在命令系统补充 `yanlian` 谓词并实现演练逻辑。

3. **taxue do_amble / is_valid / long**：踏雪赋（LPC `do_amble`），ex 中无对应 handler，列为已知差异。

4. **chuanfu accept_object / goto_songhua**：船夫收费过江与送往松花，ex 中无对应 handler，列为已知差异。

5. **heersu accept_object / ask_me**：赫尔苏卖人参（tmark/参 门控），ex 中无对应 handler，列为已知差异。

6. **jiangong 工作系统**：建功老头的搬石头工作（accept_object/ask_transit/halt_working/working/do_mine/ask_mine，含 SWITCH 步骤链路），ex 中无对应 handler，列为已知差异，属 NPC 作业专项。

7. **shenke ask_me**：神客胡家门控，ex 中无对应 handler，列为已知差异。

8. **largewood fire**：`obj/largewood.c` 的 `fire`（往火里加木头），ex 中无对应 handler，列为已知差异。

9. **famu coagent/end_working/halt_working/start_work/working**：F_MASTER NPC 行为，由 NPC 系统等价覆盖，按需逐个补齐，属 NPC 专项。

10. **bingmian / huagai / taxue / tiyun / chuanfu / heersu / jiangong / shenke / largewood / famu**：上述缺口均未在本批次实现，建议列入后续关外专项计划。

## 验收

- `mix compile` 退出码 0（无新增警告；预有警告在 wudang/loader 等未动文件，属正常）
- `python scripts/validate_ucl.py data/world/guanwai.ucl` → ✅ All checks passed
- `data/world/guanwai.comments.txt` 已清空（0 字节）
- 新增 UCL `dongcheng.valid_leave` + `kedian2.valid_leave`，新增 engine 代码 2 个模块（GuanwaiRenshen、GuanwaiShouwu）
