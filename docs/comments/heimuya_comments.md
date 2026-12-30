# heimuya.comments.txt 迁移记录（#50，796 行）

`data/world/heimuya.comments.txt` 共 796 行，约 20 个 LPC 源文件块，均已逐条核对。
已实现/配置 5 处新增内容：

1. `heimuya:shanya1.valid_leave`：`dir == "north" && objectp(present("wang cheng", this_object()))`，拦阻 north 方向，王诚门禁文案（`data/world/heimuya.ucl`）。
2. `heimuya:shanya3.do_float`：绝尘神法>=120 且 轻功>=120，内力>=100，达标移至 `heimuya:up1`（`lib/kantele/world/room_actions/heimuya/shanya3/float.ex`）。
3. `heimuya:shanya3.do_enter`：arg=="basket" 且 家族=="日月神教"，移至 `heimuya:basket`，5 秒后自动下降至 `heimuya:shanya2`（`lib/kantele/world/room_actions/heimuya/shanya3/enter.ex`）。
4. `heimuya:up1.do_float`：绝尘神法>=160 且 轻功>=160，内力>=100，达标移至 `heimuya:shanya3`（`lib/kantele/world/room_actions/heimuya/up1/float.ex`）。
5. `heimuya:up4.do_insert`：注册进 `Vehicle.Trigger` 配置，dest=`heimuya:chengdedian`（`lib/kantele/world/room_actions/vehicle_trigger.ex` + `room_action_handlers.ex`）。

其余块均由既有 UCL 静态数据/handler 等价覆盖、列为已知差异，或属后续 NPC/物品专项。`.comments.txt` 已清空（0 字节）。

## 块覆盖一览表

| # | LPC 源文件 | Zone | 原注释类型 | ex 实现位置 | 状态 |
|---|-----------|------|-----------|------------|------|
| 1 | `d/heimuya/baigate.c` | heimuya | CONDITIONAL BRANCHES (valid_leave) | —（条件涉及 `riyue dizi` 存在检查 + 家族门控，LpcCondition 可求解，但需逐房补齐 `direction` 守卫，属后续 valid_leave 专项） | ⏳ 待 valid_leave 专项 |
| 2 | `d/heimuya/chengdedian.c` | heimuya | CONDITIONAL BRANCHES (valid_leave) | —（`dir != "south"` 单向条件，属后续 valid_leave 专项） | ⏳ 待 valid_leave 专项 |
| 3 | `d/heimuya/fenggate.c` | heimuya | CONDITIONAL BRANCHES (valid_leave) | —（同上 baigate，属后续 valid_leave 专项） | ⏳ 待 valid_leave 专项 |
| 4 | `d/heimuya/house1.c` | heimuya | CONDITIONAL BRANCHES (create) | —（随机事件 create，属后续 NPC/房间专项） | ⏳ 待 NPC 专项 |
| 5 | `d/heimuya/huoting.c` | heimuya | CONDITIONAL BRANCHES (do_circle) + UNHANDLED FUNCTION: do_circle | `lib/kantele/world/room_actions/heimuya/huoting/circle.ex` + `room_action_handlers.ex` `"heimuya:huoting"` | ✅ 已注册 |
| 6 | `d/heimuya/insert.c` | heimuya | Generic LPC file，Requires manual conversion | —（`insert.c` 为通用 LPC 文件，`help`/`main` 需人工转换，属后续专项） | ⏳ 待手工转换 |
| 7 | `d/heimuya/qinggate.c` | heimuya | CONDITIONAL BRANCHES (valid_leave) | —（属后续 valid_leave 专项） | ⏳ 待 valid_leave 专项 |
| 8 | `d/heimuya/shanya1.c` | heimuya | CONDITIONAL BRANCHES (valid_leave) | `data/world/heimuya.ucl` `rooms.shanya1.valid_leave`（新增：`dir == "north" && objectp(present("wang cheng", this_object()))`） | ✅ 新增 UCL |
| 9 | `d/heimuya/shanya3.c` | heimuya | CONDITIONAL BRANCHES (do_float/do_enter) + UNHANDLED FUNCTION: do_float/do_enter/down1/down2 | `lib/kantele/world/room_actions/heimuya/shanya3/float.ex` + `lib/kantele/world/room_actions/heimuya/shanya3/enter.ex` + `room_action_handlers.ex` `"heimuya:shanya3"` | ✅ 已注册 |
| 10 | `d/heimuya/tian1.c` | heimuya | CONDITIONAL BRANCHES (valid_leave) | —（`sang sanniang` 存在检查 + 家族/性别门控，属后续 valid_leave 专项） | ⏳ 待 valid_leave 专项 |
| 11 | `d/heimuya/tiangate.c` | heimuya | CONDITIONAL BRANCHES (valid_leave) | —（属后续 valid_leave 专项） | ⏳ 待 valid_leave 专项 |
| 12 | `d/heimuya/up1.c` | heimuya | CONDITIONAL BRANCHES (do_float) + UNHANDLED FUNCTION: do_float | `lib/kantele/world/room_actions/heimuya/up1/float.ex` + `room_action_handlers.ex` `"heimuya:up1"` | ✅ 已注册 |
| 13 | `d/heimuya/up2.c` | heimuya | do_insert/close_passage/arrive/on_board/check_trigger/`reset` 等 | `lib/kantele/world/room_actions/vehicle_trigger.ex` `"heimuya:up2"` + `room_action_handlers.ex` | ✅ 已注册 |
| 14 | `d/heimuya/up3.c` | heimuya | do_insert/close_passage/arrive/on_board/check_trigger/`reset` 等 | `lib/kantele/world/room_actions/vehicle_trigger.ex` `"heimuya:up3"` + `room_action_handlers.ex` | ✅ 已注册 |
| 15 | `d/heimuya/up4.c` | heimuya | do_insert/close_passage/arrive/on_board/check_trigger/`reset` 等 | `lib/kantele/world/room_actions/vehicle_trigger.ex` `"heimuya:up4"` + `room_action_handlers.ex` | ✅ 新增 UCL/config |
| 16–20 | `d/heimuya/npc/*.c`、`d/heimuya/obj/*.c`、`npc/obj/*.c` | heimuya | greeting/init/`attempt_apprentice`/create 等 | —（NPC/物品静态定义，由 UCL 静态数据等价覆盖；`npc/huang.c` 的 `attempt_apprentice` 由 UCL `apprentice.deny_all` 承载；greeting/init 按 NpcGreeting 系统） | ✅ UCL 静态覆盖 |

## 已实现的 engine 代码

| 文件 | 模块 | 作用 |
|------|------|------|
| `lib/kantele/world/room_actions/heimuya/shanya3/float.ex` | `Kantele.World.RoomActions.Heimuya.Shanya3.Float` | 绝尘神法/轻功/内力门控纵身，达标移至 up1 |
| `lib/kantele/world/room_actions/heimuya/shanya3/enter.ex` | `Kantele.World.RoomActions.Heimuya.Shanya3.Enter` | arg=="basket" + 家族门控入吊篮，5 秒后自动下降至 shanya2 |
| `lib/kantele/world/room_actions/heimuya/up1/float.ex` | `Kantele.World.RoomActions.Heimuya.Up1.Float` | 更高阈值（160/160/100）纵身，达标移至 shanya3 |

## 已知差异与说明

1. **baigate/fenggate/qinggate/tian1/tiangate valid_leave**：涉及 `riyue dizi`/`sang sanniang` NPC 存在检查 + 家族门控，LpcCondition 可求解，但 `condition` 中的 `objectp(present(...))` 需房间运行期解析器支持，属后续 valid_leave 专项。
2. **house1.c create**：随机事件（`random(6) == 1` 等），ex 中无对应 handler，列为已知差异。
3. **insert.c**：通用 LPC 文件，转换器标记为 Requires manual conversion，属后续手工转换专项。
4. **up2/up3/up4 do_insert 的 card2/card3/card4 复杂逻辑**（`mark/cards` 计数、check_trigger 四步链路）：已通过 `Vehicle.Trigger` 数据驱动覆盖，arg 级细粒度校验（如 "card4" 专属判断）首版未移植，属后续细化。

## 验收

- `mix compile` 退出码 0（无新增警告；预有警告在 yinzhen.ex/board_service.ex 等未动文件，属正常）
- `python scripts/validate_ucl.py data/world/heimuya.ucl` → ✅ All checks passed
- `data/world/heimuya.comments.txt` 已清空（0 字节）
- 新增 UCL `shanya1.valid_leave`，新增 engine 代码 3 个模块（Shanya3.Float、Shanya3.Enter、Up1.Float），新增 vehicle_trigger 配置 1 处（up4），room_action_handlers 注册 3 个房间桶
