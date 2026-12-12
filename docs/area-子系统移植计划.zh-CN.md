# area 坐标区域子系统 LPC → EX 移植计划

> 状态：**A1 数据基础已落地（2026-12-11，待提交）；A2–A5 尚未实现**。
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
> - **A1 仅数据落位，不产生运行时行为**：玩家尚不能实际进入 area（移动/present/广播在 A2–A4）。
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
- **A1 未做（留 A2）**：`PlayerMeta`/对象 `area_info` 四字段（`x_axis`/`y_axis`/`x_axis_old`/`y_axis_old`）
  的落盘——A1 只在 `Area.portals` 落了入口坐标，玩家身上坐标字段待移动接线时一并加，避免提前引入未消费字段。

### A2 移动与坐标
- `move_in/move_out/query_inventory` 等价物（格内增删对象）。
- `area_move` / `area_move_side`（对齐 `area.c` simul_efun：先 `move_in` 再 `move(area)`，失败回滚 + 提示文案）。
- `feature/move.c` 的进/出 area 分支、`valid_leave` 入口门（city:mudren 非玩家拒入）。
- 重写 `present` 语义：area 内 `look`/`get` 按格查（这是最大的行为差异点）。

### A3 广播（tell_area）
- 频道模型：`"area:<area_id>:<x>:<y>"` 订阅 + `tell_area(area,x,y,text,exclude)` 只发给该格 occupants；
  与现有 `"rooms:*"` 并行，不破坏普通房间。
- 消费点逐个接：`message.c`、storyd（本计划触发）、drop、say、go。

### A4 消费点接线（按风险从低到高）
1. 赠礼/掉落：`storyd.c:208-211`（`Gift.drop_to_target/3` 补 area 分支）、`drop.c`。
2. 房间播报：`say`/`look`/`go`/`corpse`/`walker`/`npc`。
3. 战斗/他人视角：`chard.c`、`message.c`。

### A5 命令与入口
- `cmds/usr/area.c`、`cmds/arch/sa.c`、`cmds/wiz/goto|clone`、`recall` 的 `area_move`。
- `city:mudren` 的 `enter` 出口恢复（UCL + loader 解析 mapping 出口）。

---

## 四、验证方案

- 每批 `mix compile`、`mix format --check-formatted`；UCL 改动 `python scripts/validate_ucl.py <文件>`。
- 定向测试（可注入随机源）：
  - A1：`area.ucl` 加载；`area_info` 落盘/恢复；三实例尺寸逐字。
  - A2：`area_move`/`area_move_side` 同格/异格/失败回滚三条路径；`present` 按格查找；`valid_leave` 门。
  - A3：`tell_area` 只触达目标格、exclude 生效、与 `tell_room` 不串台。
  - A4：赠礼在 area 内走 `area_move_side`+`tell_area`（本计划原始触发场景）。
- 联动：`story_gift_test.exs` 补 area 分支用例；#1017 端到端回归不受影响。
- 全量回归：按 `AGENTS.md` §0.4 不自行运行，逐批登记 `docs/待全量回归清单.zh-CN.md`。

---

## 五、依赖与风险

1. **规模大**：LPC 核心 area 代码约 1,600 行 + 30 余处消费点，属子系统级工程，不是单批能完成。
2. **present 重写**：area 内对象查找语义与普通房间不同，影响 `look`/`get`/战斗选目标，须独立验证，避免回归。
3. **存档兼容**：`area_info` 是新增落盘字段，需走 `Meta.Trim` 保留清单 + `Jason.Encoder`（防 websocket 崩溃，见 §6.4 数据文档硬约束）。
4. **无现成测试夹具**：LPC area 依赖 `/world/area_pattern/` 地形文件，ex 需决定移植地形生成还是用静态格配置起步（建议静态起步，逐格配置，避免整包地形生成器）。
5. **不静默简化**：在 area 子系统建成前，ex 赠礼落点保持 `move + tell_room`（粗粒度），
   `gift.ex` 注释已明确记录差异；不得伪造 area 行为。

---

## 六、范围边界（明确不做）

- 玩家国籍/大宗师等与 area 无关的机制不顺手改。
- `mudcore/inherit/area/map.c`（863 行地形/视野）建议**分批**：A1–A5 先用静态格配置跑通核心语义，
  地形生成器与视野半径单独立项，不在本计划首批。
- `cmd/wiz/*` 管理员命令可与 A5 并行，但不阻塞玩家可用路径。
