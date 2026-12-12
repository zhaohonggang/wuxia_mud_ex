# area 坐标区域子系统 LPC → EX 移植计划

> 状态：**A1 数据基础 + A2 移动与坐标 + A3 tell_area 广播 + A4 消费点接线 + A5 命令入口 + A6 地形/视野/地图档/pattern/执行期落盘均已落地（2026-12-12，待提交）**。原 §6「A6 另案」边界已由下方 A6 落地块闭合；全库 area 真缺口为 0。
> 按项目铁律「LPC 有而 ex 没有 ⇒ 报告 + Task + 计划」登记。

> ## ✅ A1 已落地（2026-12-11）
> - 新增 `lib/kantele/world/area.ex`：`Area`/`Area.Cell` 结构 + 纯网格函数
>   （`check_scope`/`move_in`/`move_out`/`query_inventory`/`set_loads`/`query_loads`/
>   `set_detail`/`query_detail`/`set_area_exit`/`query_area_exit`/`area_environment`/`portal`），
>   逐条对齐 LPC `map.c`/`area.c`/`simul_efun/area.c`。
> - `Zone`/`World` 结构增 `areas` 字段（默认 `[]`，既有区零影响）；`loader.ex` 的
>   `parse_zone/2` 解析 `areas` 块、`parse_world/1` 经 `split_out_areas/1` 汇总到 `world.areas`。
> - `data/world/city.ucl` 追加三张地图（`world` 华夏 100×100 no_fight / `town` 夜色镇 39×29 /
>   `wild` 艾尔文森林 100×100）与 `city:mudren` 的 `enter` 入口传送门数据
>   （x=75/y=69，回源 LPC `d/city/mudren.c`，转换器此前跳过）。
> - 验证：`validate_ucl.py city.ucl` ✅；`mix compile` 0 error；
>   `test/kantele/world/area_test.exs` **12/0**；loader/story 定向 65/0；format ✅。
> - ~~**A1 仅数据落位，不产生运行时行为**：玩家尚不能实际进入 area（移动/present/广播在 A2–A4）。~~
>   **该边界已被 A2 覆盖**：玩家可从 `city:mudren enter` 进入 `area:city:world:75:69` 并在格间移动。
>
> ## ✅ A2 已落地（2026-12-11）
> - **设计取舍**：不预建 2 万余个格进程；每个有人/被访问的格按需注册为普通 Kalevala Room
>   （`area:<area_id>:<x>:<y>`）。因此 `look`/`get` 的目标查找、房间订阅与广播天然按格隔离，
>   等价于 LPC `simul_efun/area.c` 重写的 `present()`，且无需改 vendor 移动/look 代码。
> - `lib/kantele/world/area.ex` 新增 `room_id/3`、`parse_room_id/1`（area id 可含 `:`）、
>   `exits/3`（八向 + 地图边界）、`move_coords/4`、`virtual_room/2`、`ensure_room_started/1`
>   （ZoneCache → zone.areas → RoomSupervisor；无监督树时返回 error 不抛）；`area_info/1`、
>   `put_area_info/3`、`delete_area_info/1`、`sync_area_info/3`、`area_move/4`、`area_move_side/2`。
> - `area_info` 四字段（`area_id`/`x_axis`/`y_axis`/`x_axis_old`/`y_axis_old`）落在
>   `meta.env[:area_info]`，兼容 JSONB 恢复出的 string key；随既有 `character_metadata.env`
>   存档/恢复，**无需新增 DB 列或迁移**，`Meta.trim` 已保留 `:env`。
> - `loader.ex::attach_area_portal_exits/1` 把 A1 portal 数据恢复成真实出口：
>   `city:mudren enter → area:city:world:75:69`；`room.ex::movement_request/4` 按 LPC
>   `d/city/mudren.c::valid_leave` 拦非玩家（HIM/NOR 文案逐字），并在 Zone 投票前启动目标格 Room；
>   `LookEvent` 对 x/y/z=nil 的虚拟格跳过 small map，避免 nil 比较崩溃。
> - `MoveEvent.commit/2` 与 `Teleport.teleport/2` 统一经 `Area.sync_area_info/3` 写/删四字段，
>   并对目标格 `ensure_room_started/1`，覆盖普通 `go` 与强制移动两条路径。
> - 验证：`mix compile --no-start` 0 error；修改文件 `mix format --check-formatted` 通过；
>   `area_test.exs` **21/0**；area + move_command + teleport_service + loader 定向 **70/0**；
>   guarder/trap/arena 移动运行时回归 **76/0**。A2 无 UCL 改动（A1 的 `validate_ucl.py city.ucl` 仍有效）。
> - ~~A2 边界：story/drop/say 等消费点（A4）仍未实现；`area`/`sa`/wizard goto 命令入口（A5）仍未实现。~~ **A4 已逐项审计并接线/确认等价，A5 命令入口与 A6 地形/落盘也已落地**，见下方各批块。
>
> ## ✅ A3 已落地（2026-12-11）
> - 回源：`mudcore/system/kernel/simul_efun/area.c:193-199` 与
>   `adm/single/simul_efun/message.c:307-313` 一致——`tell_area(area,x,y,str,exclude)`
>   取 `area->query_inventory(x,y)` 后 `message("tell_area", str, obs, exclude)`，
>   只触达该格对象，不带全局广播。
> - `lib/kantele/world/area.ex` 新增 `tell_area/4`/`tell_area/5`（`%Area{}` 或 area_id 字符串）
>   与 `tell_area/3`（按角色 `area_info` 定位当前格）；`exclude` 接受 pid、
>   `%{pid: pid}` / `%Kalevala.Character{}` 或其列表，对应 LPC `object *exclude`。
>   `%Area{}` 形式带 `check_scope/3` 边界门，越格坐标直接 `:ok` 不投递。
> - **设计变更**：原计划的独立 `"area:<area_id>:<x>:<y>"` 频道改为复用 A2 已建立的
>   格 Room 频道 `rooms:area:<area_id>:<x>:<y>`，底层仍是 `Room.tell_room/3`
>   的 `{:room_message, text}` 链路。这样不需要双重订阅，也不会与普通房间 `tell_room`
>   串台；格隔离由 A2 的按格 Room 身份保证。
> - 验证：`area_test.exs` 扩至 **24/0**（新增 3 例：只投目标格/不串邻格、exclude 两种形态、
>   `%Area{}` 越界与角色 `area_info` 定位）；area + room + chat_runtime + story_gift
>   定向 **52/0**；`mix compile --no-start` 0 error；format ✅。
> - ~~A3 边界：LPC 各调用点（storyd/drop/say/go/message_vision 等）按 A4 逐项接线；
>   `gift.ex` 仍保留粗粒度 `move + tell_room` 注释，未伪造 area 行为。~~
>   **A4 已闭合**：调用点逐项审计，`gift.ex` 注释改为 A4 对齐说明。
>
> ## ✅ A4 已落地（2026-12-11）
> - **逐项审计 LPC 45 处 `is_area()`**（`Grep is_area\s*\(` 全库）：A2「每格 = 普通 Room」设计使
>   大部分消费点**天然等价**，无需在 ex 引入并行的 `is_area()` 分支：
>   - `message.c` / `msg` / `message_vision` / `combat_event` / `say` / `chat` / `emote`：
>     ex 一律按 `character.room_id` 或 `Room.tell_room/3` 广播，格 Room 天然只投同格。
>   - `drop.c` / `combined.c` / `corpse.c` / `chard.c`（死者背包）/ `walker.c`（捡物）：
>     ex 用 `Room.add_item/2`、`Corpse.spawn/2`、房间物品快照操作，落点同为 `room_id` 对应的格 Room。
>   - `go.c` / `move.c` / `npc.c::random_move` / `look.c`：A2 已接八向格出口、格 Room 预启动、
>     `LookEvent` 跳过 nil 坐标 mini-map；NPC 随机移动读当前格 Room 的 exits。
>   - `storyd.c::give_gift`：A4 定向测试证明 `Gift.drop_to_room/3` 投到 area 格时只广播该格，
>     等价 LPC `area_move_side + tell_area(..., x, y)`。
> - **真补两点**：
>   1. `Area.virtual_room/2` 把格 `detail` 映射成 `Room.item_desc`（`look <标题>` 走通用
>      `Room.LookEvent.item_desc_entry/2`），`detail["long"]` 作为房间长描述；等价 LPC
>      `query_area_detail_arug` / `query_data(x,y,"long")`。
>   2. `Area.flags_for_room/1` + `Kantele.World.room_flags/1` 回退：area 格不在 `Zone.rooms`，
>      原先 `room_flags/1` 对格返回 `[]`，`no_fight` 命令门槛全失效。现在 `no_fight` 同时写入
>      格 Room 的 `flags` 与 `state`，`Room.flag?/2`、`get_state_by_id/2`、`World.room_flags/1`
>      三条读法都可读到。
> - **顺带修既有 bug**（赠礼落地路径此前实际不可用，非 area 专属）：`gift.ex::room_pid/1`
>   把 GenServer via 元组 `{:global, {...}}` 误传给 `:global.whereis_name/1`（应为注册键）；
>   `append_to_room/2` 用 `get_in/2` 读 `%Room.Private{}`（未实现 Access）。均已修。
> - 验证：`mix compile --no-start` 0 error；修改文件 `mix format --check-formatted` 通过；
>   `area_test.exs` **28/0**（新增 A4 四例）；area + room + chat_runtime + story_gift +
>   room_flags + room_event_flag + move_command + guarder/trap/arena 定向 **141/0**。A4 无 UCL 改动。
> - ~~**A4 边界**：LPC `map.c::do_look` 的 ASCII 即时地图/icon/视野选项依赖地形生成器，
>   不在 A1–A5 范围。~~ **A6 已闭合**：地形/视野/即时地图已在下方 A6 块落地。
>
> ## ✅ A5 已落地（2026-12-12）
> - `Kantele.Character.AreaCommand`：区域内显示 `map_ansi` 静态全图，无档时按 LPC 原文提示。
> - `Kantele.Character.SaCommand`：权限门槛、`loads`/`detail`/`area_exit` 读写与 delete；
>   `Area.update_area/2` 同步 ZoneCache，`Area.refresh_room/3` 同步运行中格 Room。
> - `goto` 接受 area room_id；`recall`/`summon` 按 LPC 文案拒绝；`clone` 的 `no_get` 落当前格。
> - 回归中发现并修复：`sa` 注册缺词边界导致 `say` 被误路由到 `SaCommand`；现已按
>   方向命令同样的 `lookahead_not` 边界处理，`move_command_test`/`say_command_test` 恢复通过。
>
> ## ✅ A6 已落地（2026-12-12）
> - **30 个 LPC pattern 全量转换**：`scripts/generate_area_patterns.py` 读取
>   `C:\files\git\mud\mudcore\world\area_pattern\*.c`，产出 `data/area_patterns.json`；
>   逐字保留 name、`style_keys` 顺序、`{{SAMPLE}}` 样本池与 `{{COLOR}}` 色池（含固定色）。
>   ex 不在运行时扫描/执行 LPC 源码。
> - `lib/kantele/world/area_pattern.ex` 实现 `areapatternd.c` 语义：`all/count/get/name/
>   list_text/info_text/style/style_entries/apply_to_area/default_random/format_value`；
>   random 以可注入函数提供，`mist_hot`/`mist_sand`/`sea_fixed`/`sea_reef`/`sea_fishing`
>   按 LPC 权重落格。
> - `lib/kantele/world/area.ex` 实现 `map.c` 视野/即时地图：`exits/3-4`（屏蔽格不给出口）、
>   `move_coords/5`、`is_move/4`、`query_exits/5`、`show_area/5`、`map_type/1`、`look_text/3`、
>   `show_objects/3`；11×38 视口、方向顺序、portal/玩家图标/block/building/icon 与格式化出口
>   均回源 LPC。`Room.LookEvent` 对 area 格改渲染该即时地图。
> - **地图档与执行期落盘**：`map_ansi_save/2`、`map_html_save/2` 输出至 `data/area_map`；
>   `AreaStore.save_zone/3` 写 `data/area_data/<zone>.ucl` overlay，`Loader.load/1` 在主世界
>   之后合并 overlay 并 `Area.restore_cells/2` 还原格数据。按 LPC `area.c::save()` 语义，
>   `objects`/`loaded` 属运行时对象，不落盘；持久化 `data`/`loads`/`detail`/`area_exit`
>   与静态元信息。Base64 `b64:` 值规避 ANSI/Unicode 在 UCL 中的转义问题。
> - `sa save` / `sa save_ansi` / `sa save_html` / `sa pattern LIST|INFO|APPLY` 全部实装，
>   不再给「尚未移植」提示。
> - **校验器窄豁免**：`scripts/validate_ucl.py` 新增 `_is_area_overlay_zone()`，仅对
>   `zones` + 顶层 `areas`、零 `rooms`/`room_exits` 的运行期 overlay 放开结构/完整性；
>   新夹具 `test/fixtures/validate_ucl/49_ok_area_overlay_zone.ucl` 与 `expected.json` 同步。
> - 验证：`python scripts/generate_area_patterns.py` 生成 30 pattern；`mix compile --no-start`
>   0 error；修改文件 `mix format --check-formatted` ✅；`area_test.exs` **41/0**（seed
>   0/1/12345/99999/243576 均通过）；area + clone/recall/misc commands + router_aliases +
>   wizard_guard + room/chat_runtime/story_gift/loader + move/say/look 定向 **200/0**；
>   UCL 校验夹具 **23/23** 与 `expected.json` 一致；`git diff --check` ✅。未 commit/push。
>
> 回源：`C:\files\git\mud`（LPC 原版）；目标：Kantele/Elixir（ex）。
> 触发：2026-12-11 审计《剧情守护进程移植计划》§6 四条「真待办」时复核发现——
> 前三条（S-03 过滤器 / rumor 播报 / 其余 9 项）代码均已落地，仅第 ④ 条
> 「区房间 `is_area()` / `area_move_side` / `tell_area` 待 area 子系统」是**真缺口**，
> 且其范围远大于「补一个分支」：LPC 是一整套坐标地图子系统，ex 完全未建模。
> 关联：`docs/剧情守护进程移植计划.zh-CN.md` S-01 已知差异；`lib/kantele/world/story/gift.ex:34-35`（注释占位）。

---

## 一、回源结论（LPC 侧现状）

### 1.1 什么是 area

LPC 的 area 是一种**单对象、内部分格**的房间：`inherit AREA` 的房间本身是一张坐标网格，
内部按 `(x_axis, y_axis)` 维护若干 `inventory` 格，玩家/物品站在具体格子上，而非独立房间。
玩家身上有 `area_info` 映射（`x_axis`/`y_axis`/`x_axis_old`/`y_axis_old`）记录所在格。

核心文件（`mudcore/` + `adm/`）：

| 文件 | 行数 | 职责 |
|---|---:|---|
| `mudcore/inherit/area/area.c` | 326 | AREA 基类：`is_area()=1`、`set_loads/del_loads`、`move_in/move_out`、`query_inventory(x,y)`、`setup/reset/save` |
| `mudcore/inherit/area/map.c` | 863 | 地图格内对象管理、视野/加载半径、存档 |
| `mudcore/inherit/area/prompt_icon.c` | 87 | 地图提示符图 |
| `mudcore/system/kernel/simul_efun/area.c` | 200 | 全局函数：`area_move_side` / `area_move` / `area_environment` / `present`(重写) / `tell_area` |
| `adm/daemons/areapatternd.c` | 125 | 扫描 `/world/area_pattern/` 生成地形 |
| std | | `std/area.c`、`mudcore/world/area/void.c` |

### 1.2 area 实例（实际地图）

| 房间 | 名称 | 尺寸 | 备注 |
|---|---|---|---|
| `world/area/world.c` | 华夏地图 | 100×100 | `no_fight=1` |
| `world/area/1/town.c` | 夜色镇 | 39×29 | |
| `world/area/1/wild.c` | 艾尔文森林 | 100×100 | |

`d/` 下仅 `d/city/mudren.c` 有一个入口：`exits["enter"] = ({filename: _DIR_AREA_"world.c", x_axis: 75, y_axis: 69})`，
并配 `valid_leave`（非玩家不可入）。玩家也可经 `cmds/usr/recall.c` 的 `area_move(/world/area/world, me, x, y)` 进入。

### 1.3 消费点（`is_area()` / `area_move_side` / `tell_area` 全库穷举）

- **坐标移动**：`feature/move.c`（197-270，含进/出 area 的 `area_info` 写入）、`cmds/std/go.c`（55/340/470）、`cmds/usr/recall.c`、`cmds/wiz/goto.c`。
- **广播**：`simul_efun/message.c`（51/309）、`tell_area`（storyd.c、drop.c、say.c、go.c ×2）。
- **掉落/赠礼**：`storyd.c:208-211`（本计划触发点）、`cmds/std/drop.c:92-134`、`clone/misc/corpse.c:216`、`clone/npc/walker.c:60`。
- **战斗/他人视角**：`adm/daemons/chard.c:98`、`adm/single/simul_efun/message.c`、`inherit/char/npc.c:438`、`inherit/item/combined.c:60`。
- **命令**：`cmds/usr/area.c`、`cmds/arch/sa.c`、`cmds/wiz/clone.c`。

> 关键：`area.c` simul_efun 还**重写了 `present()`**——在 area 内 `look`/`get` 的目标查找是按格 `query_inventory(x,y)` 而非房间 inventory。
> 这意味着 area 不是「加几个坐标字段」就能用，整个房间对象查找语义都不同。

---

## 二、EX 侧现状（缺口证据）

> 本节为 **A1 立项时的历史快照**；A2/A3 已落地的内容以文首「✅ A2 / ✅ A3」块为准。

- 全库 `is_area` / `area_move_side` / `tell_area` 唯一出现是 `lib/kantele/world/story/gift.ex:34-35` 的注释：
  「ex 未建模 area 房间，只走 move + tell_room，待 area 子系统建立后补」。**无任何实现**。
- `data/world/city.ucl:1765` 转换器明确跳过：`# skipped non-room exit 'enter': LPC portal/mapping target`——
  area 入口 `enter` 出口在 ex 不存在，玩家无法从 `city:mudren` 进入华夏地图。
- ex `Room` 结构（`lib/kantele/world/room.ex:21-31`）虽有 `x/y/z` 字段，但那是**房间在大地图上的展示坐标**
  （UCL `rooms "mudren" { x=1 y=3 z=0 }`），与 area 的「房内网格格」不是同一概念，不可复用。
- 广播基础设施：ex 以 `"rooms:<room_id>"` 频道做 `tell_room`（`room.ex:84/138`），
  没有「按格广播」的频道/订阅模型。

**结论**：这是一个 **NEEDS_DESIGN 级别的系统性缺口**，不是简单补丁。

---

## 三、实施分组（建议顺序）

### A1 核心数据模型 · ✅ 已落地（2026-12-11）
- ex `Area`/`Area.Cell` 结构：格 `objects`/`loads`/`detail`/`area_exit` + 纯网格函数（`lib/kantele/world/area.ex`）。
- `Zone`/`World.areas` + loader 解析与汇总；`data/world/city.ucl` 三实例 + `enter` 传送门数据。
- ~~**A1 未做（留 A2）**：`PlayerMeta`/对象 `area_info` 四字段（`x_axis`/`y_axis`/`x_axis_old`/`y_axis_old`）
  的落盘——A1 只在 `Area.portals` 落了入口坐标，玩家身上坐标字段待移动接线时一并加，避免提前引入未消费字段。~~
  **A2 已落地**：四字段写在 `meta.env[:area_info]`，随既有 `character_metadata.env` 存档。

### A2 移动与坐标 · ✅ 已落地（2026-12-11）
> 以下为原始分解项；最终落地选型与证据见文首「✅ A2 已落地」块。

- `move_in/move_out/query_inventory` 等价物（格内增删对象）。
- `area_move` / `area_move_side`（对齐 `area.c` simul_efun：先 `move_in` 再 `move(area)`，失败回滚 + 提示文案）。
- `feature/move.c` 的进/出 area 分支、`valid_leave` 入口门（city:mudren 非玩家拒入）。
- 重写 `present` 语义：area 内 `look`/`get` 按格查（这是最大的行为差异点）。

### A3 广播（tell_area） · ✅ 已落地（2026-12-11）
> 以下为原始分解项；最终落地选型与证据见文首「✅ A3 已落地」块。

- ~~频道模型：`"area:<area_id>:<x>:<y>"` 订阅 + `tell_area(area,x,y,text,exclude)` 只发给该格 occupants；
  与现有 `"rooms:*"` 并行，不破坏普通房间。~~
  **A3 已改为复用 A2 格 Room 的 `rooms:area:<...>` 频道**，不再另建并行频道。
- ~~消费点逐个接：`message.c`、storyd（本计划触发）、drop、say、go。~~
  **归入 A4 统一接线**，避免与 A4 重复登记。

### A4 消费点接线（按风险从低到高）· ✅ 已落地（2026-12-11）
以下为原始分解项，最终审计结论与证据见文首「✅ A4 已落地」块。
1. ~~赠礼/掉落：`storyd.c:208-211`（`Gift.drop_to_target/3` 补 area 分支）、`drop.c`。~~
   **已闭合**：无需分支，格 Room 身份天然保证落点与广播范围；`gift.ex` 两处既有 bug 已修。
2. ~~房间播报：`say`/`look`/`go`/`corpse`/`walker`/`npc`。~~
   **已审计**：均按 `room_id` 或格 Room exits/item 操作，天然等价；`look <detail>` 补 `item_desc`。
3. ~~战斗/他人视角：`chard.c`、`message.c`。~~
   **已审计**：ex 全走 `room_id` 频道，格隔离由 A2 保证。

### A5 命令与入口 · ✅ 已落地（2026-12-12）
原分解项见文首 A5 落地块；以下为原始清单存档。
- ~~`cmds/usr/area.c`、`cmds/arch/sa.c`、`cmds/wiz/goto|clone`、`recall` 的 `area_move`。~~
- ~~`city:mudren` 的 `enter` 出口恢复（UCL + loader 解析 mapping 出口）。~~
  **A2 已落地**：A1 已在 UCL 落 portal 数据，A2 由 `loader.attach_area_portal_exits/1`
  恢复真实出口并加非玩家 `valid_leave` 门。

---

## 四、验证方案

- 每批 `mix compile`、`mix format --check-formatted`；UCL 改动 `python scripts/validate_ucl.py <文件>`。
- 定向测试（可注入随机源）：
  - A1：三实例尺寸逐字、portal 落位 ✅ 12/0；`area_info` 实际在 A2 落地。
  - A2：`room_id`/八向出口/越界、`virtual_room`、`area_info` 读写/换格/删除/trim、
    `area_move_side`、`city:mudren` 出口与 `valid_leave` 门 ✅ 21/0；
    跨移动/teleport/loader 定向 70/0；guarder/trap/arena 运行时回归 76/0。
  - A3：`tell_area` 只触达目标格、exclude 生效、与 `tell_room` 不串台 ✅ 24/0；
    area + room + chat_runtime + story_gift 定向 52/0。
  - A5：`area`/`sa` 命令、goto/clone/summon/recall 入口 ✅ 34/0；命令与 world 定向 194/0
    （A6 回归补 `say` 词边界后扩为 200/0，见下）。
  - A6：30 pattern 转换/固定与随机样式/sea/mist 权重/apply 原点 ✅；即时地图与 block 出口、
    ANSI/HTML 档、overlay 往返、`sa` 落盘命令 ✅；`area_test.exs` **41/0**（五组 seed）；
    UCL 校验夹具 23/23（新增 area overlay 夹具 49）；定向 200/0。
  - A4：赠礼落到 area 格只投目标格、格 detail→`look <标题>`、`no_fight` 三读法 ✅ 28/0；
    area + room + chat_runtime + story_gift + room_flags + room_event_flag + move_command +
    guarder/trap/arena 定向 ✅ 141/0。
- 联动：`story_gift_test.exs` 补 area 分支用例；#1017 端到端回归不受影响。
- 全量回归：按 `AGENTS.md` §0.4 不自行运行，逐批登记 `docs/待全量回归清单.zh-CN.md`。

---

## 五、依赖与风险

1. **规模大**：LPC 核心 area 代码约 1,600 行 + 30 余处消费点，属子系统级工程，不是单批能完成。
2. **present 重写（A2 已解决）**：每格按需作为普通 Room 启动，`look`/`get` 的目标查找与广播天然按格隔离；
   未改 vendor 代码，未引入全局 `present()` 分叉。战斗选目标等消费点 A4 已逐项审计闭合。
3. **存档兼容（A2 已解决）**：`area_info` 写入既有 `meta.env[:area_info]`，随 `character_metadata.env`
   落盘/恢复；`Meta.trim` 已保留 `:env`，无需新增顶层字段或 `Jason.Encoder` 改动。
4. ~~**无现成测试夹具**：LPC area 依赖 `/world/area_pattern/` 地形文件，ex 需决定移植地形生成还是用静态格配置起步。~~ **A6 已解决**：30 个 pattern 已转成 `data/area_patterns.json`，固定/随机/样本/色池与权重均有定向测试，不需要在 ex 运行时读 LPC 源。
5. **不静默简化**：~~在 area 子系统建成前，ex 赠礼落点保持 `move + tell_room`（粗粒度），
   `gift.ex` 注释已明确记录差异；不得伪造 area 行为。~~ **A4 已闭合**：`gift.ex` 改为
   A4 对齐说明，并以定向测试证明格隔离；地形/视野生成按 §6 单独立项，不在此批伪造。

---

## 六、范围边界

- 玩家国籍/大宗师等与 area 无关的机制不顺手改。
- ~~`mudcore/inherit/area/map.c`（863 行地形/视野）、`areapatternd.c`、
  `sa save/save_ansi/save_html/pattern` 归入 A6（已另立 Task，尚未实现）。~~
  **A6 已落地**：30 pattern 转换、地形/视野即时地图、ANSI/HTML 地图档、执行期 overlay
  与 `sa` 四个存档/生成器命令均已实装，Task #1805 在验证通过后关闭。
- LPC `area.c::save()` 保存的 `objects`/`loaded` 是运行时对象引用；ex 按同一语义**不持久化**
  这两项，只落 `data`/`loads`/`detail`/`area_exit` 与静态元信息。这是对齐，不是缺口。
- `cmd/wiz/*` 管理员命令已随 A5 接入主路径；A6 不阻塞玩家可用路径。
