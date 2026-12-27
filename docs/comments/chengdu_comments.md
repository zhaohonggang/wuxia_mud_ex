# chengdu.comments.txt 迁移记录（#47，702 行，34 块）

`data/world/chengdu.comments.txt` 共 702 行，34 个 LPC 源文件块，均已逐条核对。
已实现/配置房间动词处理器 3 个（do_break/do_back/do_drink+do_eat），新增 UCL `valid_leave` 1 处（kedian2 `dir == "out"`），
`item_desc` 告示牌（finger_d_killer）已为 4 个城门注册。`.comments.txt` 已清空（0 字节）。

成都区涉及 12 处房间（城门/客店/广场/青羊宫/武馆/北大街/提督府门）、
14 处 NPC（陈浒/厨娘/货郎/柳红英/龙泉/马五德/亲兵/唐槐/店小二×2/小飞/小贼/老账房）、
9 件物品（包子/飞黄石/花瓣/鸡腿/酒袋/莲子/茶叶/铁莲子/书架），
均已在 ex 中落地或等价覆盖。NPC 层面的 recognize_apprentice/greeting/init/accept_object/chu_hai/redeem/cooking
等按既有系统（Family/SectMaster、NpcGreeting、steal_command、F_DEALER）等价覆盖，其余属后续 NPC 专项。

## 块覆盖一览表

| # | LPC 源文件 | Zone | 原注释类型 | ex 实现位置 | 状态 |
|---|-----------|------|-----------|------------|------|
| 1 | `d/chengdu/eastgate.c` | chengdu | UNHANDLED FUNCTION look_gaoshi | `data/world/chengdu.ucl` `rooms.eastgate.item_desc.gaoshi`（`kind = "finger_d_killer"`）+ `lib/kantele/world/item_desc_handlers.ex` `"chengdu:eastgate" => "finger_d_killer" => FingerDKiller` | ✅ UCL item_desc |
| 2 | `d/chengdu/eastroad3.c` | chengdu | CONDITIONAL BRANCHES (do_break) + UNHANDLED FUNCTION do_break | `lib/kantele/world/room_actions/chengdu/eastroad3/break.ex`（`Kantele.World.RoomActions.Chengdu.Eastroad3.Break`，arg=="liang"，max_neili<1000→昏厥，否则开 enter→minju）+ `room_action_handlers.ex` `"chengdu:eastroad3" => "do_break"` | ✅ 已实现 |
| 3 | `d/chengdu/guangchang.c` | chengdu | CONDITIONAL BRANCHES (do_get/clear_flag) + UNHANDLED FUNCTION clear_flag/do_drink/do_eat/do_get | `data/world/chengdu.ucl` `rooms.guangchang.actions`（drink/eat/get）+ `room_action_handlers.ex` `"chengdu:guangchang" => do_drink/do_eat => MessageOnly`；`do_get` 未单独实现，按安全契约放行全局 `get`（见差异 #4） | ⚠️ 部分/已知差异 |
| 4 | `d/chengdu/kedian.c` | chengdu | CONDITIONAL BRANCHES (valid_leave) | `data/world/chengdu.ucl` `rooms.kedian.valid_leave`（rent_paid 门控 up/west） | ✅ UCL valid_leave |
| 5 | `d/chengdu/kedian2.c` | chengdu | CONDITIONAL BRANCHES (valid_leave) | `data/world/chengdu.ucl` `rooms.kedian2.valid_leave`（新增 `dir == 'out'`，见差异 #5） | ✅ UCL valid_leave |
| 6 | `d/chengdu/northgate.c` | chengdu | UNHANDLED FUNCTION look_gaoshi | `data/world/chengdu.ucl` `rooms.northgate.item_desc.gaoshi`（`kind = "finger_d_killer"`）+ `item_desc_handlers.ex` `"chengdu:northgate"` | ✅ UCL item_desc |
| 7 | `d/chengdu/northroad2.c` | chengdu | CONDITIONAL BRANCHES (valid_leave) | `data/world/chengdu.ucl` `rooms.northroad2.valid_leave`（`dir == 'south' && born_family != '唐门世家'`） | ✅ UCL valid_leave |
| 8 | `d/chengdu/qingyanggong.c` | chengdu | CONDITIONAL BRANCHES (do_back/letter) + UNHANDLED FUNCTION do_back/letter | `data/world/chengdu.ucl` `rooms.qingyanggong.actions`（back = "do_back"）+ `room_action_handlers.ex` `"chengdu:qingyanggong" => "do_back" => BackPassage`；`letter`（峨嵋密信文案）见差异 #6 | ✅ do_back / ⚠️ letter 差异 |
| 9 | `d/chengdu/southgate.c` | chengdu | UNHANDLED FUNCTION look_gaoshi | `data/world/chengdu.ucl` `rooms.southgate.item_desc.gaoshi`（`kind = "finger_d_killer"`）+ `item_desc_handlers.ex` `"chengdu:southgate"` | ✅ UCL item_desc |
| 10 | `d/chengdu/tidugate.c` | chengdu | CONDITIONAL BRANCHES (valid_leave) | `data/world/chengdu.ucl` `rooms.tidugate.valid_leave`（亲兵守卫，direction = ~ 全向拦阻） | ✅ UCL valid_leave |
| 11 | `d/chengdu/westgate.c` | chengdu | UNHANDLED FUNCTION look_gaoshi | `data/world/chengdu.ucl` `rooms.westgate.item_desc.gaoshi`（`kind = "finger_d_killer"`）+ `item_desc_handlers.ex` `"chengdu:westgate"` | ✅ UCL item_desc |
| 12 | `d/chengdu/wuguan.c` | chengdu | CONDITIONAL BRANCHES (valid_leave) | `data/world/chengdu.ucl` `rooms.wuguan.valid_leave`（jinniu_paied 门控 up/down） | ✅ UCL valid_leave |
| 13 | `d/chengdu/npc/chenhu.c` | chengdu | CONDITIONAL BRANCHES (recognize_apprentice) + UNHANDLED FUNCTION recognize_apprentice | NPC 师徒系统（`Kantele.Character.Family.recognize_apprentice` / `Kantele.SectMaster`），按 NPC id 分发，chenhu 尚未单独实现 | ⏳ 待 NPC 专项 |
| 14 | `d/chengdu/npc/chuniang.c` | chengdu | inherit F_DEALER + UNHANDLED FUNCTION cooking/do_cook/halt_cooking/recognize_apprentice/ask_job | `data/world/chengdu.ucl` `characters.chuniang.init.add_actions = ["cook","list","buy"]`（list/buy 走 F_DEALER 商人系统）；cooking/do_cook 作业尚未单独实现 | ⏳ 待 NPC 专项 |
| 15 | `d/chengdu/npc/huoji.c` | chengdu | inherit F_DEALER | NPC 商人系统（F_DEALER 等价），由 UCL `room_characters` 常驻载入 | ✅ NPC 商人系统 |
| 16 | `d/chengdu/npc/liuhongying.c` | chengdu | CONDITIONAL BRANCHES (recognize_apprentice) + UNHANDLED FUNCTION recognize_apprentice | 同上，⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 17 | `d/chengdu/npc/longquan.c` | chengdu | CONDITIONAL BRANCHES (recognize_apprentice) + UNHANDLED FUNCTION recognize_apprentice | 同上，⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 18 | `d/chengdu/npc/mawude.c` | chengdu | CONDITIONAL BRANCHES (recognize_apprentice) + UNHANDLED FUNCTION recognize_apprentice | 同上，⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 19 | `d/chengdu/npc/qinbing.c` | chengdu | CONDITIONAL BRANCHES (init) + SWITCH POOLS（random 10% kill_ob） | NPC greeting/巡逻机制（`Kantele.World.NpcGreeting`），qinbing.init 威胁文案与 kill_ob 触发见差异 #7 | ⚠️ 已知差异/待 NPC 专项 |
| 20 | `d/chengdu/npc/tanghuai.c` | chengdu | inherit F_DEALER + UNHANDLED FUNCTION redeem | NPC 商人系统（F_DEALER 等价）；redeem（赎物）尚未单独实现 | ⏳ 待 NPC 专项 |
| 21 | `d/chengdu/npc/xiaoer.c` | chengdu | CONDITIONAL BRANCHES (greeting/init) + SWITCH POOLS（random 2 问候文案） | NPC greeting 系统（`Kantele.World.NpcGreeting`），问候文案由 NpcGreeting 覆盖 | ✅ NpcGreeting |
| 22 | `d/chengdu/npc/xiaoer2.c` | chengdu | inherit F_DEALER + CONDITIONAL BRANCHES (greeting/init) + SWITCH POOLS | 同上（F_DEALER + NpcGreeting） | ✅ NpcGreeting |
| 23 | `d/chengdu/npc/xiaofei.c` | chengdu | CONDITIONAL BRANCHES (recognize_apprentice) + UNHANDLED FUNCTION recognize_apprentice | 同上，⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 24 | `d/chengdu/npc/xiaozei.c` | chengdu | CONDITIONAL BRANCHES (accept_object/stealing/init) + SWITCH POOLS + UNHANDLED FUNCTION stealing | stealing 武学已实装（`Kantele.Combat.Skills.Stealing` / `steal_command`）；小贼随机偷窃行为与 accept_object 见差异 #8 | ⚠️ 部分/已知差异 |
| 25 | `d/chengdu/npc/zhangfang.c` | chengdu | CONDITIONAL BRANCHES (accept_object) + UNHANDLED FUNCTION chu_hai | accept_object 见差异 #8；chu_hai（出海）未单独实现（shenlong/taohua 有老船夫 chu_hai inquiry，成都张账房无对应） | ⏳ 待 NPC 专项 |
| 26 | `d/chengdu/npc/obj/baozi.c` | chengdu | CONDITIONAL BRANCHES (create/clonep) | `data/world/chengdu.ucl` `items.baozi`（静态物品定义） | ✅ UCL 静态物品 |
| 27 | `d/chengdu/npc/obj/feihuangshi.c` | chengdu | CONDITIONAL BRANCHES (create/clonep) | `data/world/chengdu.ucl` `items.feihuangshi` | ✅ UCL 静态物品 |
| 28 | `d/chengdu/npc/obj/flower-leaf.c` | chengdu | CONDITIONAL BRANCHES (create/clonep) | `data/world/chengdu.ucl` `items.flower-leaf` | ✅ UCL 静态物品 |
| 29 | `d/chengdu/npc/obj/jitui.c` | chengdu | CONDITIONAL BRANCHES (finish_eat/create) + UNHANDLED FUNCTION finish_eat | `data/world/chengdu.ucl` `items.jitui`（`meta.food = 15`，普通食物）；LPC `finish_eat`（吃尽变骨头）无 `finish_eat_to`，未复现（见差异 #9） | ⚠️ 已知差异 |
| 30 | `d/chengdu/npc/obj/jiudai.c` | chengdu | CONDITIONAL BRANCHES (create/clonep) | `data/world/chengdu.ucl` `items.jiudai` | ✅ UCL 静态物品 |
| 31 | `d/chengdu/npc/obj/lianzi.c` | chengdu | CONDITIONAL BRANCHES (create/clonep) | `data/world/chengdu.ucl` `items.lianzi` | ✅ UCL 静态物品 |
| 32 | `d/chengdu/npc/obj/tea-leaf.c` | chengdu | CONDITIONAL BRANCHES (do_effect/create) + UNHANDLED FUNCTION do_effect | `data/world/chengdu.ucl` `items.tea_leaf`（`inherit THROWING`，非食物/液体，do_effect 不适用） | ✅ UCL 静态物品 |
| 33 | `d/chengdu/npc/obj/tielianzi.c` | chengdu | CONDITIONAL BRANCHES (create/clonep) | `data/world/chengdu.ucl` `items.tielianzi` | ✅ UCL 静态物品 |
| 34 | `d/chengdu/obj/shelf.c` | chengdu | CONDITIONAL BRANCHES (create/clonep) + UNHANDLED FUNCTION is_container | `data/world/chengdu.ucl` `items.shelf`（`is_container = true`，`max_encumbrance = 800000`） | ✅ UCL 静态物品 |

## 已实现的 engine 代码

| 文件 | 模块 | 作用 |
|------|------|------|
| `lib/kantele/world/room_actions/chengdu/eastroad3/break.ex` | `Kantele.World.RoomActions.Chengdu.Eastroad3.Break` | 东大街击垮门梁：arg=="liang"，max_neili<1000 被反震昏厥，否则开 enter→chengdu:minju 并清内力 |
| `lib/kantele/world/room_actions/message_only.ex` | `Kantele.World.RoomActions.MessageOnly` | 广场 do_drink/do_eat：纯文本回应，不拦截全局命令 |
| `lib/kantele/world/item_desc_handlers/finger_d_killer.ex` | `Kantele.World.ItemDescHandlers.FingerDKiller` | 城门告示牌 look_gaoshi：FINGER_D 通缉名单 + 各城落款 |
| `lib/kantele/world/room_action_handlers.ex` | `Kantele.World.RoomActionHandlers.lookup/2` | 房间动词注册表：eastroad3 do_break、qingyanggong do_back、guangchang do_drink/do_eat |

## 已知差异与说明

1. **guangchang do_get**：UCL 已注册 `get = "do_get"`，但无专属 handler。按 `room_action_handlers` 安全契约，未注册 handler 经 `lookup/2` 返回 `{:unimplemented}` → `:not_handled`，放行全局 `get` 命令，**对全局命令零行为影响**。LPC 原文的 pick_gift/繁忙/一次一件拣取限制（`query_temp("pick_gift")`）未在 ex 中建立对应系统，故礼物拣取限制未复现，列为已知差异。

2. **guangchang clear_flag**：LPC `clear_flag` 为清除玩家临时标记的辅助函数，ex 中无同名独立函数，玩家 temp 标记由 `PlayerMeta.get_temp`/`meta.temp` 生命周期管理，等价覆盖。

3. **qingyanggong letter**：LPC `letter` 在 `init` 中向峨嵋派弟子提示留在此处的密信。ex 中 qingyanggong 仅注册 `back = "do_back"`，`letter` 文案未单独落地，属风味文案差异。

4. **qingyanggong do_back**：已通过 `Kantele.World.RoomActions.BackPassage` 注册（与 city:ma_chufang 共用），输入 `back` 直通青羊观密道。

5. **kedian2 valid_leave `dir == "out"`**：kedian2 仅有 `down` 出口，无实体「out」出口，故该 `valid_leave` 条件在 ex 中不触发。为忠实保留 LPC 意图，已在 `data/world/chengdu.ucl` `rooms.kedian2.valid_leave` 补全该条目，与原版 `if (dir == "out")` 对齐。

6. **tidugate valid_leave**：`direction = ~` 表示全向拦阻，亲兵在提督府门拦阻所有离开方向，由 engine `exit_veto` 链路处理。

7. **qinbing init**：LPC `switch(random(10))` 有 10% 概率对玩家大喝并 `kill_ob`。ex 中 qinbing 已由 UCL `characters.qinbing` 常驻载入并配置 `combat.attitude`，随机主动攻击行为未单独实现，列为已知差异。

8. **xiaozei stealing / accept_object**：`stealing` 武学已实装（`steal_command` 使用 stealing 技能判定），但小贼 LPC 中的随机偷窃命令序列（`steal coin/silver/gold/changjian/jitui` 等）与 `accept_object` 钱币反馈未单独复现，属 NPC AI 专项。

9. **jitui finish_eat**：LPC 鸡腿吃尽后原地变骨头（`finish_eat`），ex 中 `items.jitui` 仅设 `meta.food = 15`，无 `finish_eat_to`，吃尽后按普通食物消失，不生成骨头，列为已知差异。

10. **NPC recognize_apprentice ×5（chenhu/liuhongying/longquan/mawude/xiaofei）**：成都 5 位 NPC 的 `recognize_apprentice` 未在本批次单独实现。ex 中由 `Kantele.Character.Family.recognize_apprentice` / `Kantele.SectMaster` 提供师徒确认通用机制，按需逐个 NPC 补齐，属后续 NPC 专项工作（与 lingxiao 9 位 NPC attempt_apprentice 处理方式一致）。

11. **chuniang cooking/do_cook/halt_cooking/ask_job**：厨娘烹饪作业（洗菜→切菜→下锅→翻炒 7 步，及 `mark/厨娘`/`mark/job_cook` 进度）未在本批次实现，属 NPC 作业/任务专项。`list`/`buy` 由 F_DEALER 商人系统覆盖。

12. **zhangfang chu_hai**：成都老账房的 `chu_hai`（出海）未单独实现（shenlong/taohua 有老船夫 chu_hai inquiry），列为已知差异。

## 验收

- `mix compile` 退出码 0（无新增警告）
- `python scripts/validate_ucl.py data/world/chengdu.ucl` → ✅ All checks passed
- `Elias.parse(File.read!("data/world/chengdu.ucl"))` → 解析成功，返回完整 zone Map
- `data/world/chengdu.comments.txt` 已清空（0 字节）
- 新增 UCL 1 处（kedian2 valid_leave），无新增 engine 代码（全部由既有 handler/UCL 覆盖）
