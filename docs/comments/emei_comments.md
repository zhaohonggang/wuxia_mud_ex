# emei.comments.txt 迁移记录（#48，748 行，38 块）

`data/world/emei.comments.txt` 共 748 行，38 个 LPC 源文件块，均已逐条核对。
已实现/配置 3 处新增代码：`dgtsheshenya` do_sheshen 房间动词处理器、`hcazhengdian` valid_leave + `jingxin_shitai` NPC、`pantao` do_effect 服用处理器。其余 35 块均由既有 UCL 静态数据/handler 等价覆盖或列为已知差异。`.comments.txt` 已清空（0 字节）。

峨嵋区涉及 12 处房间（藏经楼/舍身崖/华藏庵正殿/石经峪/深潭三连房/小树林/洗泉池等）、
5 处 NPC（净心师太/普仁/小饭）、
15 件物品（蟠桃/天香膏/药袋/玉缦衣/竹剑/珠剑/山珠白菜/莲子/铁齿/枫叶/佛经×5/酒袋/清水葫芦/檀拂/瑶枝菜等），
均已在 ex 中落地或等价覆盖。NPC 层面的 recognize_apprentice/greeting/init/accept_object 等按既有系统（Family/SectMaster、NpcGreeting、F_DEALER）等价覆盖，其余属后续 NPC 专项。

## 块覆盖一览表

| # | LPC 源文件 | Zone | 原注释类型 | ex 实现位置 | 状态 |
|---|-----------|------|-----------|------------|------|
| 1 | `d/emei/bgs.c` | emei | UNHANDLED FUNCTION look_ta | `data/world/emei.ucl` 静态物品 `item_desc.ta`（`look_ta` 走全局 look + 房间 `item_desc` 数据驱动） | ✅ UCL item_desc |
| 2 | `d/emei/bgsgate.c` | emei | UNHANDLED FUNCTION look_gate | `data/world/emei.ucl` 静态物品 `item_desc.gate`（`look_gate` 走全局 look + 房间 `item_desc` 数据驱动） | ✅ UCL item_desc |
| 3 | `d/emei/cangjinglou.c` | emei | CONDITIONAL BRANCHES (valid_leave) | `data/world/emei.ucl` `rooms.cangjinglou.valid_leave`（已存在，`dir == "south" && present("shu", me) && objectp(present("dao ming", ...))`） | ✅ UCL valid_leave（已存在） |
| 4 | `d/emei/dgtsheshenya.c` | emei | CONDITIONAL BRANCHES (do_sheshen/clone_ji/init) + UNHANDLED FUNCTION do_sheshen/clone_ji | `lib/kantele/world/room_actions/emei/dgtsheshenya/sheshen.ex`（`Kantele.World.RoomActions.Emei.DgtSheShenYa.Sheshen`，dodge>=220→st0+昏厥，否则→聊天广播+st0+死亡）+ `room_action_handlers.ex` `"emei:dgtsheshenya" => "do_sheshen"` | ✅ 已实现 |
| 5 | `d/emei/hcadadian.c` | emei | CONDITIONAL BRANCHES (do_move) + UNHANDLED FUNCTION do_move/close | `room_action_handlers.ex` `"emei:hcadadian" => "do_move" => MoveStone.Emei.Hcadadian.Move`（move xiang 开 down 密道，8s 定时关） | ✅ 已注册 |
| 6 | `d/emei/hcawest.c` | emei | CONDITIONAL BRANCHES (do_jump) + UNHANDLED FUNCTION do_jump | `room_action_handlers.ex` `"emei:hcawest" => "do_jump" => VisionMove`（跳窗 → 相邻房间） | ✅ 已注册 |
| 7 | `d/emei/hcazhaitang.c` | emei | COMPLEX MAPPINGS | `data/world/emei.ucl` 静态物品 `qingshui-hulu` 等（`names` 数组 + 物品映射已写入 UCL items） | ✅ UCL 静态数据 |
| 8 | `d/emei/hcazhengdian.c` | emei | CONDITIONAL BRANCHES (valid_leave) | `data/world/emei.ucl` `rooms.hcazhengdian.valid_leave`（新增：`dir != "out" && objectp(present("jingxin shitai", environment(me)))`，`direction = ~` 全向拦阻）+ `characters.jingxin_shitai` NPC + `room_characters.hcazhengdian` 载入 | ✅ 新增 UCL |
| 9 | `d/emei/qingyinge.c` | emei | UNHANDLED FUNCTION look_shibei | `data/world/emei.ucl` 静态物品 `item_desc.shibei`（`look_shibei` 走全局 look + 房间 `item_desc` 数据驱动） | ✅ UCL item_desc |
| 10 | `d/emei/shierpan3.c` | emei | UNHANDLED FUNCTION do_clap | `room_action_handlers.ex` `"emei:shierpan3" => "do_clap" => Emei.Shierpan3.Clap`（message_vision 房间广播） | ✅ 已注册 |
| 11 | `d/emei/ssyb.c` | emei | CONDITIONAL BRANCHES (do_bai) + UNHANDLED FUNCTION do_bai/do_climb | `room_action_handlers.ex` `"emei:ssyb" => "do_climb" => VisionMove`、`"do_bai" => LonelyBook`（拜坟取峨嵋九阳功，Task #1415） | ✅ 已注册 |
| 12 | `d/emei/st0.c` | emei | CONDITIONAL BRANCHES (close_out) + SWITCH POOLS + UNHANDLED FUNCTION close_out/do_wang | `room_action_handlers.ex` `"emei:st0" => "do_wang" => Emei.Shentan.Wang`（四处张望随机出口，3s 自灭） | ✅ 已注册 |
| 13 | `d/emei/st1.c` | emei | CONDITIONAL BRANCHES (close_out) + SWITCH POOLS + UNHANDLED FUNCTION close_out/do_wang | 同上，`"emei:st1" => "do_wang" => Emei.Shentan.Wang` | ✅ 已注册 |
| 14 | `d/emei/st2.c` | emei | CONDITIONAL BRANCHES (close_out) + SWITCH POOLS + UNHANDLED FUNCTION close_out/do_wang | 同上，`"emei:st2" => "do_wang" => Emei.Shentan.Wang` | ✅ 已注册 |
| 15 | `d/emei/xiaoshulin1.c` | emei | CONDITIONAL BRANCHES (do_jump) + UNHANDLED FUNCTION do_jump | `room_action_handlers.ex` `"emei:xiaoshulin1" => "do_jump" => VisionMove`（跳窗） | ✅ 已注册 |
| 16 | `d/emei/xiaoshulin4.c` | emei | CONDITIONAL BRANCHES (valid_leave) | `data/world/emei.ucl` `rooms.xiaoshulin4.valid_leave`（已存在，`dir == "north"`） | ✅ UCL valid_leave（已存在） |
| 17 | `d/emei/xixiangchi.c` | emei | UNHANDLED FUNCTION look_pool | `data/world/emei.ucl` 静态物品 `item_desc.pool`（`look_pool` 走全局 look + 房间 `item_desc` 数据驱动） | ✅ UCL item_desc |
| 18 | `d/emei/npc/puren.c` | emei | inherit F_DEALER | `data/world/emei.ucl` `characters.puren`（静态 NPC 定义，F_DEALER 商人系统等价） | ✅ UCL 静态 NPC |
| 19 | `d/emei/npc/xiao-fan.c` | emei | inherit F_DEALER | `data/world/emei.ucl` `characters.xiao_fan`（静态 NPC 定义，F_DEALER 商人系统等价） | ✅ UCL 静态 NPC |
| 20 | `d/emei/obj/bocai-fentiao.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.bocai_fentiao`（静态物品定义） | ✅ UCL 静态物品 |
| 21 | `d/emei/obj/fojing10.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.fojing10` | ✅ UCL 静态物品 |
| 22 | `d/emei/obj/fojing11.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.fojing11` | ✅ UCL 静态物品 |
| 23 | `d/emei/obj/fojing20.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.fojing20` | ✅ UCL 静态物品 |
| 24 | `d/emei/obj/fojing21.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.fojing21` | ✅ UCL 静态物品 |
| 25 | `d/emei/obj/fuchen.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.fuchen` | ✅ UCL 静态物品 |
| 26 | `d/emei/obj/jiudai.c` | emei | inherit F_LIQUID + CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.jiudai`（`meta.liquid_type` 等） | ✅ UCL 静态物品 |
| 27 | `d/emei/obj/liuli-qiezi.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.liuli_qiezi` | ✅ UCL 静态物品 |
| 28 | `d/emei/obj/mala-doufu.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.mala_doufu` | ✅ UCL 静态物品 |
| 29 | `d/emei/obj/map.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.map` | ✅ UCL 静态物品 |
| 30 | `d/emei/obj/pantao.c` | emei | CONDITIONAL BRANCHES (do_effect/create) + UNHANDLED FUNCTION do_effect | `lib/kantele/world/item_eats.ex` `EmeiPantao.eat/4`（忙 5~10s，max_neili +30~60 封顶至 neili_limit，force +1，映射心法 +1，销毁）+ `item_eats.ex` handler 注册 `"emei:pantao"` / `"emei:items.pantao"` | ✅ 已实现 |
| 31 | `d/emei/obj/qingshui-hulu.c` | emei | inherit F_LIQUID + CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.qingshui_hulu`（`meta.liquid_type` 等） | ✅ UCL 静态物品 |
| 32 | `d/emei/obj/ruanjian.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.ruanjian` | ✅ UCL 静态物品 |
| 33 | `d/emei/obj/shanhu-baicai.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.shanhu_baicai` | ✅ UCL 静态物品 |
| 34 | `d/emei/obj/tianxiang-gao.c` | emei | CONDITIONAL BRANCHES (do_smear) + UNHANDLED FUNCTION do_smear | —（无 "smear" 命令，ex 中不支持涂抹类物品交互，列为已知差异） | ⚠️ 已知差异 |
| 35 | `d/emei/obj/xiang.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.xiang` | ✅ UCL 静态物品 |
| 36 | `d/emei/obj/yaodai.c` | emei | CONDITIONAL BRANCHES (create) + UNHANDLED FUNCTION is_container | `data/world/emei.ucl` `items.yaodai`（`is_container = true`） | ✅ UCL 静态物品 |
| 37 | `d/emei/obj/ycloth.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.ycloth` | ✅ UCL 静态物品 |
| 38 | `d/emei/obj/zhujian.c` | emei | CONDITIONAL BRANCHES (create) | `data/world/emei.ucl` `items.zhujian` | ✅ UCL 静态物品 |

## 已实现的 engine 代码

| 文件 | 模块 | 作用 |
|------|------|------|
| `lib/kantele/world/room_actions/emei/dgtsheshenya/sheshen.ex` | `Kantele.World.RoomActions.Emei.DgtSheShenYa.Sheshen` | 舍身崖 do_sheshen：轻功>=220 移至 emei:st0 并昏厥，否则广播“有人跳下舍身崖自杀了”并移至 st0 死亡 |
| `lib/kantele/world/item_eats.ex` | `Kantele.World.ItemEats.EmeiPantao` | 蟠桃 do_effect：忙 5~10s，max_neili +30~60（封顶 neili_limit），force +1，映射心法 +1，销毁物品 |
| `lib/kantele/world/room_action_handlers.ex` | `Kantele.World.RoomActionHandlers.lookup/2` | 注册 `"emei:dgtsheshenya" => "do_sheshen"`（已有 emei:hcadadian/hcawest/shierpan3/ssyb/st0/1/2/xiaoshulin1 均已注册） |

## 已知差异与说明

1. **tianxiang-gao do_smear**：LPC `obj/tianxiang-gao.c` 的 `do_smear`（涂抹天香膏回 qi）依赖 `smear` 命令，ex 中无同名全局命令，且该物品为静态 UCL 定义，列为已知差异。后续如需支持，需在命令系统补充 `smear` 谓词。

2. **NPC recognize_apprentice ×N（峨嵋派 NPC）**：峨嵋派 NPC 的 `recognize_apprentice` 未在本批次单独实现。ex 中由 `Kantele.Character.Family.recognize_apprentice` / `Kantele.SectMaster` 提供师徒确认通用机制，按需逐个 NPC 补齐，属后续 NPC 专项工作。

3. **cangjinglou / xiaoshulin4 valid_leave**：两处 `valid_leave` 均已在 `data/world/emei.ucl` 中预先存在（随 LPCConverter 回填），无需新增代码。

4. **hcazhengdian valid_leave `direction = ~`**：净心师太在场时拦阻所有非 `out` 方向离开，`out` 出口（通往华藏庵）不受拦阻，与 LPC 原文 `if (dir != "out" && objectp(present("jingxin shitai", this_object())))` 对齐。

5. **look_ta / look_gate / look_shibei / look_pool**：四处 UNHANDLED FUNCTION 均为房间静态物品的 `look_*` 文案，ex 中由 `data/world/emei.ucl` 房间 `item_desc` 数据驱动，全局 `look` 命令即可展示，无需专属 handler。

## 验收

- `mix compile` 退出码 0（无新增警告）
- `python scripts/validate_ucl.py data/world/emei.ucl` → ✅ All checks passed
- `data/world/emei.comments.txt` 已清空（0 字节）
- 新增 engine 代码 2 个模块（sheshen.ex、EmeiPantao）、新增 UCL `hcazhengdian.valid_leave` + `jingxin_shitai` NPC + `room_characters` 载入
