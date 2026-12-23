# 黑森林虚拟迷宫（VRM）移植计划（2026-12-13）

> 状态：**V1–V5 已落地，V6 部分落地**（Task #6，2026-12-13 夜）
> 权威源：`C:\files\git\mud`
> 审计来源：`docs/LPC-EX-缺口审计-2026-12-13.zh-CN.md` §十
> 原则：按 LPC 逐行对齐，不简化；虚拟房间与地图语义必须保留。

---

## 一、LPC 机制总览

### 1.1 VRM 基类

`mudcore/inherit/vrm.c`（940 行）是通用虚拟迷宫（Virtual Room Maze）基类：

- 配置：`set_maze_long(n)`（单边长）、`set_entry_dir`、`set_link_entry_dir/room`、`set_link_exit_dir/room`、`set_entry_short/desc`、`set_exit_short/desc`、`set_maze_room_short/desc`、`set_outdoors`、`set_maze_npcs`、`set_maze_map`、`set_extra_info`。
- 生成：`create_maze()` 按 `l × l` 生成房间矩阵，`random_out(x, y, n)` 随机打通东南西北出口，`link_to_*` 建立双向连接；入口/出口与外部房间按 `link_*` 配置连接。
- 房间命名：`mroom_fname(x, y)` 生成虚拟房间文件名；`query_maze_room(str)` 解析坐标。
- 地图：`paint_vrm_map()` 可绘制迷宫地图（`set_maze_map(1)`）。
- NPC：`set_maze_npcs` 在迷宫房间生成怪物。
- 清理：`clean_up()` / `remove()` 负责虚拟房间销毁与重建。

### 1.2 黑森林实例

`d/death/heisenlin.c`：

- `inherit VRM`，`set_maze_long(10)`（10×10）。
- 入口方向 `south`，入口连接方向 `south`，入口连接房间 `d/death/jimiesi`。
- 出口方向 `north`，出口连接方向 `north`，出口连接房间 `d/death/baihuxue`。
- 入口短描述「黑森林」、出口短描述「黑森林」、迷宫房间短描述「黑森林」。
- `set_outdoors(0)`，未开启地图绘制。
- 迷宫房间描述为阴雾/尸体/鬼哭狼嚎的固定文本。

### 1.3 关联门禁

- `cmds/usr/recall.c`：`env->query("maze")` 为真 → 「你目前不能使用recall指令😱」。
- `cmds/usr/rideto.c`：同样检查 `environment(me)->query("maze")`，迷宫内不能骑乘传送。
- `d/gaochang/*` 多个房间 `set("maze", 1)`，用于禁止 recall/rideto。

---

## 二、EX 现状

| 能力 | EX 现状 | 结论 |
|---|---|---|
| `mudcore/inherit/vrm.c` 等价物 | 无 | **缺失** |
| `d/death/heisenlin.c` 迷宫 | `data/world/death.ucl` 无 `heisenlin` 房间；`death.comments.txt` 只有转换注释 | **缺失** |
| `jimiesi` 北出口 | EX `jimiesi` 只有 `north = entry`、`west`、`east`，没有 `north = heisenlin/entry` | **断链** |
| `baihuxue` 南出口 | EX `baihuxue` 只有 `up/down/south`，没有 `south = heisenlin/exit` | **断链** |
| `maze` 标记 | `data/world/gaochang.ucl` 无 `maze` 字段 | **数据丢失** |
| `recall` maze 门 | `RecallCommand` 只查 area，不查 `maze` | **缺失**（本轮已补） |
| `rideto` maze 门 | `RidetoCommand` 不查 `maze` | **缺失**（本轮已补） |

### 影响面

1. 地府路线 `寂灭司 → 黑森林 → 白虎穴` 断开：玩家无法从 `jimiesi` 北进入黑森林，也无法从 `baihuxue` 南离开。
2. 黑森林的 10×10 随机迷宫、阴雾描述、迷路体验全部缺失。
3. 高昌迷宫房间的 `maze` 标记丢失，`recall`/`rideto` 可以在迷宫中直接脱身，破坏迷宫玩法。
4. 这不是「房间没转换」那么简单：VRM 是运行时生成虚拟房间，不能靠静态 UCL 逐房间转换解决。

---

## 三、缺口清单与优先级

| # | 缺口 | 优先级 | 说明 |
|---|---|---|---|
| V1 | VRM 虚拟迷宫运行时 | P1 | 生成/连接/清理 10×10 房间 |
| V2 | 黑森林入口/出口接线 | P1 | `jimiesi` 北 ↔ entry，exit ↔ `baihuxue` 南 |
| V3 | 迷宫房间描述/NPC/户外标记 | P1 | 固定描述、`set_outdoors(0)`、可选 NPC |
| V4 | `maze` 标记数据 | P1 | 高昌 12 个房间补 `maze = 1`（或等价 flag） |
| V5 | `recall`/`rideto` maze 门 | P1 | 文案逐字保留（含 emoji） |
| V6 | 地图绘制（可选） | P3 | `set_maze_map` 语义；黑森林默认关闭 |

---

## 四、移植设计

### 4.1 运行时虚拟房间

两种可选方案，优先 A：

**A. 运行时虚拟房间（推荐，贴近 LPC）**

- 新增 `Kantele.World.VirtualMaze`（`Behaviour` 或纯模块 + 房间注册表），按 `zone:heisenlin/x_y` 生成虚拟房间。
- 入口/出口房间是真实 UCL 房间；迷宫内部房间在首次进入时创建，退出后按 LPC `clean_up` 语义回收。
- 房间出口由 `random_out` 生成，保证连通性；同一迷宫实例内坐标稳定。
- `Room.snapshot/1`、`Room` 的出口解析需要支持虚拟房间 id；`Teleport`/`MoveCommand` 需能进入虚拟房间。

**B. 加载期预生成静态 UCL（备选）**

- 在 world loader 阶段为 `death` 区生成 100 个房间与出口，写入内存态而非 UCL 文件。
- 实现简单，但失去 LPC「每次重建随机迷宫」的语义，且房间数固定。

> 采用 A；若现有 Room 架构改造成本过高，再评估 B 并在文档标注差异。

### 4.2 接线

- `jimiesi` 增加 `north = death:heisenlin_entry`。
- `baihuxue` 增加 `south = death:heisenlin_exit`。
- 入口/出口房间由 VRM 生成，描述用 LPC `set_entry_desc` / `set_exit_desc`。
- 迷宫内部房间描述取 `set_maze_room_desc`（单条），短描述「黑森林」。

### 4.3 `maze` 标记

- 在 `data/world/gaochang.ucl` 对应 12 个房间补 `maze = 1`（UCL 字段名按现有 room flags 约定，若无则新增 loader 支持）。
- `RecallCommand` / `RidetoCommand` 增加 `maze` 检查，顺序与 LPC 一致：
  - `recall`：先 `outdoors` 检查，再 area，再 maze；文案「你目前不能使用recall指令😱」。
  - `rideto`：按 LPC 原文案与顺序。
- `maze` 是房间 flag，不是角色状态；不要写进 `meta.env`。

### 4.4 复用点

- `Kantele.World.Room` 的房间注册/快照/出口解析。
- `Kantele.Character.Teleport`。
- `Kantele.World.ZoneCache`。
- `Kantele.World.Loader` 的 zone/room 构建。

---

## 五、任务拆分

| Task | 内容 | 验收 | 状态 |
|---|---|---|---|
| V1 | `VirtualMaze` 生成器 + 房间注册 | 10×10 全连通；坐标/出口双向；清理后可重建 | ✅ 已落地（不回收，见 §8.4 D1） |
| V2 | 黑森林入口/出口 + `jimiesi`/`baihuxue` 接线 | 从 `jimiesi` 北进入，走通迷宫从 `baihuxue` 南出 | ✅ 已落地 |
| V3 | 房间描述/NPC/户外标记 | 描述逐字、`outdoors=0`、NPC 配置可注入 | ✅ 描述/户外已落地；NPC 见 §8.4 D3 |
| V4 | 高昌 `maze` 标记 | 12 个房间 flag 落地；UCL 校验通过 | ✅ 已落地（`scripts/backfill_gaochang_maze_flag.py`） |
| V5 | `recall`/`rideto` maze 门 | 迷宫内两条命令均被拒绝，文案逐字 | ✅ maze 门已落地；`recall` 的 `!outdoors` 门见 §九 N1/N2 |
| V6 | 地图绘制（可选） | 开关关闭时不输出地图；开启时格式与 LPC 一致 | 🟡 `map_text/1` 已实现且逐字对齐，但不落盘（§8.4 D2） |

---

## 六、验收标准

- `mix compile` 通过；UCL 改动 `python scripts/validate_ucl.py <file>` 通过。
- 定向测试：入口/出口连通、10×10 边界、随机出口不越界、清理重建、`maze` 门文案。
- 不自行运行全量回归（`AGENTS.md §0.4`）。
- 虚拟房间 id 不得与真实 UCL 房间冲突；不得占用生产 `:global` 名称（见 AGENTS.md R16）。

---

## 七、风险与已知差异

- EX 的 Room 进程模型与 LPC 对象模型不同：虚拟房间需要能被 `Room.snapshot`/`Teleport` 识别，可能需要扩展 room id 解析；这是本计划最大的架构风险。
- 若采用运行时生成，需确认 `Records`/存档不会把虚拟房间 id 当成持久 home/startroom。
- `set_maze_map` 的地图绘制在 EX 文本客户端下的呈现方式需单独设计，默认关闭，先保证通行。
- `heisenlin` 的 LPC 入口/出口文件名是 `heisenlin/entry`、`heisenlin/exit`，EX 内部 id 可映射为 `death:heisenlin_entry`/`death:heisenlin_exit`，但对外文案不变。

---

## 八、落地记录（2026-12-13 夜，Task #6）

### 8.1 最终设计（比 §四 的方案 A 更贴近现有架构）

方案 A 的「运行时虚拟房间」按 **A2 `Kantele.World.Area` 的按需启动模式** 落地 ——
EX 里已有完全同构的先例（`area:<area>:<x>:<y>` 格房间），照抄它的两段式：
**装载期生成网格 → 运行期 `ensure_room_started/1` 起 Room**。

| 环节 | 实现 |
|---|---|
| 迷宫定义 | UCL 顶层 `virtual_mazes "<key>" { ... }`（`data/world/death.ucl`） |
| 网格生成 | `Kantele.World.VirtualMaze.generate/2`（装载期随机一次） |
| 定义存放 | `zone.virtual_mazes`（随 `ZoneCache` 缓存，不新增进程） |
| 房间 id | `maze:<zone>:<key>:entry` / `:exit` / `:<x>-<y>` |
| 按需启动 | `VirtualMaze.ensure_room_started/1`（`Kalevala.World.start_room`） |
| 触发点 | `Kantele.World.Room` 的 `movement_request/4`，紧挨 A2 area 那一段 |
| UCL 引用穿透 | `Loader.dereference/3` 对 `maze:` 前缀 id 原样返回 |

**为什么不用 `zone.rooms` 预生成（方案 B）**：`generate_minimap/1` 按 `{x,y,z}` 建格，
100 个迷宫房会与 death 区真实房间的坐标撞格；而且 `zone.rooms` 会被 `look`/`map`
当成区域静态地图。方案 A 的迷宫房 `x/y/z` 全为 `nil`，与 A2 格房间同一处理，
小地图自动跳过 —— 这也正好对上 LPC「虚拟房间不进区域地图」的语义。

### 8.2 逐文件改动

| 文件 | 改动 |
|---|---|
| `lib/kantele/world/virtual_maze.ex` | **新增**。`vrm.c` 全量移植：位标志、`random_out`、`link_to_*`、`create_maze`、`query_maze_room`、`paint_vrm_map` 文本、房间 id 解析、按需启动 |
| `lib/kantele/world/zone.ex` | `defstruct` 增加 `virtual_mazes: []` |
| `lib/kantele/world/loader.ex` | 新增 `parse_virtual_mazes/3`（在 `zone_rooms_to_list` 之前，因为 `dereference` 要求 rooms 还是 map）；`dereference/3` 增加 `maze:` 穿透；新增 `@virtual_maze_ucl_keys`（编译期 intern atom + 未知字段告警） |
| `lib/kantele/world/room.ex` | `movement_request/4` 增加 VRM 按需启动门（与 A2 area 门并列） |
| `lib/kantele/character/commands/recall_command.ex` | `Area` 门之后增加 `maze` 门（`你目前不能使用recall指令😱`） |
| `lib/kantele/character/commands/rideto_command.ex` | 增加 `no_ride \|\| maze` 门（`你发现这里有点古怪，你的坐骑好象不听你的指挥！`） |
| `data/world/death.ucl` | 新增 `virtual_mazes "heisenlin"` 块；`jimiesi` 北出口 `rooms.entry.id` → `"maze:death:heisenlin:entry"`；`baihuxue` 南出口 `rooms.exit.id` → `"maze:death:heisenlin:exit"` |
| `data/world/gaochang.ucl` | 12 个房间补 `flags = ["maze"]`（脚本回填，见下） |
| `scripts/backfill_gaochang_maze_flag.py` | **新增**。dry-run 默认 / `--apply` 写盘 / 幂等 / 写前备份到 `tmp/backup-<时间戳>/` / 写后跑 `validate_ucl.py` |
| `test/kantele/world/virtual_maze_test.exs` | **新增**。32 tests |
| `test/cross_zone_wiring_test.exs` | `cross_zone_edges/1` 过滤虚拟房间 id（`maze:` / `area:`） |

### 8.3 关键实现约束（勿踩）

1. **坐标约定与 LPC 一致**：`north` 是 `y + 1`，`south` 是 `y - 1`。不要改成屏幕习惯。
2. **入口/出口格各带一个「朝外」bit**：`create_maze` 收尾 `all[enter] |= entry_dir_bit`、
   `all[leave] |= reverse_dir_bit`，这两个 bit 指向格外的坐标，运行时被
   `exits/<entry_dir>` → `<maze>/entry`、`exits/<reverse_dir>` → `<maze>/exit` **覆盖**。
   因此 `query_maze_room` 里 **先按 bitmask 设出口、再覆盖**，顺序不能反；
   也因此这两个格最多可有 4 个出口（`TWO_VALID_LEAVES` 的三出口裁剪管不到它们）。
3. **`TWO_VALID_LEAVES` 是 `#define` 打开的**：`random_out` 在候选 ≥3 时随机关掉一个。
4. **`newpath` 元素互不相同**：`link_to_*` 只在目标格 bitmask 为 0 时入队、入队同时置位，
   所以按值删除（`List.delete/2`）等价于 LPC 的按引用删除。
5. **`check_vars` 失败 = 迷宫不建成**：参数不合法的 `virtual_mazes` 块在装载期丢弃并 warn，
   不是报错中断（LPC 的 `create_maze` 也是静默 return）。
6. **`String.to_existing_atom` 的坑**：`Loader.key_to_atom/1` 用的是
   `String.to_existing_atom/1`，所以 `virtual_mazes` 块用到的每个 UCL key
   必须先在代码里 intern 过 —— 这就是 `VirtualMaze.ucl_keys/0` 与
   `Loader.@virtual_maze_ucl_keys` 存在的唯一理由。

### 8.4 已知差异（保真度说明）

| # | LPC 行为 | EX 实现 | 判定 |
|---|---|---|---|
| D1 | `clean_up/1` 无人引用时销毁全部迷宫房、下次访问重建**新**迷宫 | Room 是常驻 GenServer，不回收；迷宫本次启动内固定，重启才重新随机 | 可接受。EX 对普通 UCL 房间同样不实现 `clean_up`，不是 VRM 特有降级 |
| D2 | `paint_vrm_map` 写 `<maze>.map` 文件 | `VirtualMaze.map_text/1` 只返回逐字相同的文本，不落盘 | 可接受。EX 无 VFS；`heisenlin` 的 `set_maze_map` 在 LPC 里本就是注释掉的（`draw_map = 0`） |
| D3 | `set_maze_npcs` → `ob->setup()` 实例化怪物 | `npcs` 字段照常解析保留，但**不生成怪物**（`ZoneCache` 里没有角色定义，`Loader.strip_zone/1` 已清空） | **真差异，已登记**。`heisenlin` 的 `set_maze_npcs` 在 LPC 里是注释掉的，故零实际影响；非空时 `build/4` 打 warning |
| D4 | 黑森林 recall 由 `!outdoors` 门拦住 | 由 `VirtualMaze.room_id?` 的 maze 门拦住（文案 `你目前不能使用recall指令😱`） | 功能等价、文案不同。根因是 `outdoors` 数据未回填，见 §九 N1 |

### 8.5 验收

- `mix compile` 通过（新增文件零 warning）。
- `python scripts/validate_ucl.py data/world/death.ucl` / `... gaochang.ucl` 通过。
- `mix test test/kantele/world/virtual_maze_test.exs` → **32 tests / 0 failures**
  （含真实 zone 监督树下的按需启动、幂等、`movement_request` 起房）。
- 定向回归：`cross_zone_wiring` / `recall_command` / `e_dangling` / `room_look_event` /
  `zones` / `area` / `room_action_dispatcher` / `exit_veto_runtime` / `kickoff`
  → 共 120 tests / 0 failures。
- **顺带修红**：`test/cross_zone_wiring_test.exs` 在 HEAD 上本就是红的
  （A2 的 `city:mudren → area:city:world:75:69` 被当成单向跨区边），
  本轮按「虚拟房间不参与回程判据」一并过滤，现已转绿。
- 未运行全量回归（`AGENTS.md §0.4`）。

---

## 九、本轮新发现的缺口（不在 #6 范围，另立任务）

### N1（P1，数据）`outdoors` 房间标记几乎全缺 —— **已回填（2026-12-22）**

- LPC：`grep -rl 'set("outdoors"' d/ --include=*.c` → **2596 个文件**。
- EX 回填前：仅 `liuxi.ucl` 1 个房间带 `"outdoors"` flag。
- EX 回填后：`scripts/backfill_outdoors_flag.py` 从 `data/map/outdoors_by_room.json`
  读取 1968 个户外房间 key，回填 **372 个房间**的 `flags = ["outdoors"]`，涉及
  **58 个 UCL 文件**，全部通过 `validate_ucl.py`。102 个 room key 对应的 zone
  尚未移植（无 UCL 文件），无需处理。
- 受影响的消费端全部生效：
  - `look_view.ex` `"outdoors" in flags` → 户外天象/室内光线判定
  - `season_event.ex` `attrs["outdoors"]`（来自 snapshot，源自 `flags`）→ 正午发病
  - `recall_command.ex` `outdoor_recall_denied?/1` → 门 10 `!outdoors` 现可安全生效
  - `rideto_command.ex` `gaochang_outdoors?/1` → 高昌骑乘拦截现可安全生效
- 测试：`test/kantele/world/room_flags_test.exs` 已更新（`liuxi:shanlu` 期待 `["outdoors"]`，
  `liuxi:tiepupu` 期待 `[]`）。`recall_command_test` / `season_event_test` /
  `room_flags_test` / `room_test` / `look_weather_test` / `ride_command_test`
  → **40 tests / 0 failures**。
- 备份：`tmp/backup-20261222-150711/`

### N2（P2，命令层）`recall` 残余门槛 —— **已解决（依赖 N1 已回填）**

`cmds/usr/recall.c` 的三道门，EX 现状：

| LPC 行 | 条件 | 文案 | EX |
|---|---|---|---|
| 10 | `!outdoors \|\| outdoors in {"gaochang"}` | `你所在环境不能使用recall指令😂` | ✅ 已生效（N1 回填后门 10 可安全工作） |
| 12 | `env->is_area()` | `你目前不能使用recall指令😅` | ✅ 已有 |
| 14 | `env->query("maze")` | `你目前不能使用recall指令😱` | ✅ VRM 已补 |

另：LPC 按 `outdoors` 区域名查表得 `x/y` 坐标定点回城；EX 用「区域 `startroom` flag」
代替。这是既有的机制差异，不在本轮范围。

### N3（P2，命令层）`rideto` 残余门槛 —— **已补齐（2026-12-22，含 `npc` 消费侧）**

`cmds/usr/rideto.c` 与 EX `RidetoCommand` 逐行对齐，本轮补齐全部残余门控与特殊目标：

- ✅ `outdoors == "gaochang"` → `你发现在这里坐骑好象不听你的指挥！`（依赖 N1 回填的 `outdoors` flag）
- ✅ `no_ride || maze` → `你发现这里有点古怪，你的坐骑好象不听你的指挥！`
- ✅ `me->query_condition("killer")` → `你有命案在身呢，你想肆无忌惮的在官道上溜达？！`（改读 `session.conditions` + `FingerD` 通缉名单；修复原 `Conditions.query_condition(character.meta, ...)` 因 `PlayerMeta` 无 `:conditions` 字段恒假的 bug）
- ✅ 坐牢 / `busy` / `fighting` / `riding` 不在身边的顺序与文案（按 LPC 79–101 行重排门序；新补 `query_encumbrance() < 0` 负荷故障、`query_temp("sleeped")` 正躺着、`!present(riding->query("id"), me)` 坐骑不在身边三门；修复原 `prompt(CommandView, "prompt", {})` 空元组导致 6 个分支 `BadMapError` 崩溃的 bug）
- ✅ `present("letter", me)`（密函）→ `你身上带着密函！`（LPC 原文被 `/* */` 注释，EX 侧保留）
- ✅ `home` → `你还没有住房呢！`（EX 无私人房间系统，值恒 nil，与 LPC 无房玩家等价）
- ✅ `family` → 30 门派任务使房间映射（含古墓派/绝情谷按 `master_name` 分支；32 个目标房间在 EX 全部存在）+ 80 万经验门槛（转世豁免）+ 无门派/不支持门派文案，逐字对齐 LPC 133–231 行
- ✅ `npc` → 消费侧全量落地（2026-12-22）：新增 `Kantele.World.QuestTarget`（`id → 房间` 运行时注册表，等价 LPC `find_living` + `environment(npc)`）；`rideto_command.ex` 逐条对齐 `yinzongxiang.c::find_room()` + `rideto.c:232-244`：无香 → 「缺少神魂引踪香」；无 `quest/id` → 「你没有任务在身，折腾个啥。」+「坐骑变得迷茫」；目标不存在 → 「你的任务目标早就无影无踪了，还是想想其它办法吧。」+「坐骑变得迷茫」；命中 → 引踪香燃烧四句文案 + `destruct`（消耗 `clone_lib:yinzongxiang` 并 `Records.save`）+ 传送到 `environment(npc)`；`quest/id` 从 `meta.env` 经 `TreeMap.query` 读取（对应 LPC `set("quest/id")`）；并补 `do_rideto` 离开/到达的房间 vision 广播

验收：`test/kantele/character/commands/rideto_command_test.exs` 扩至 31 tests（seed 0/1/2 全绿）+ `recall_command_test.exs`；`mix compile` / `mix format` 通过。

**生产侧已补齐（N3-npc 生产侧阶段 A–C，2026-12-22）**：LPC `adm/daemons/questd.c:474-799`
的师门任务接受派发与动态目标 NPC 生产链已在 EX 完整落地——
`Kantele.World.QuestTargetNPC`（阶段 A：`new(killed.c)` + `NPC_D->place_npc`/`set_from_me`/
`random_move` + `QuestTarget.register/move/unregister`）、
`Kantele.World.SectQuest`（阶段 B/C：全门序 + 书信/追杀双分支 + `quest/*` 全字段 +
交付/取消/过期生命周期）、`QuestCommand`（`quest <NPC>` / `quest cancel` / 裸 `quest` 端到端接线）。
`rideto npc` 消费侧无需改动，详见 `docs/师门任务动态目标NPC移植计划.zh-CN.md`（阶段 A–D 完结）。

### N4（P2，数据）地府等 3 个区房间长描述丢失

- 全库 `description = ""` 的房间 **104 个 / 4389（2.4%）**，集中在：
  - `death.ucl` **67 / 76**
  - `register.ucl` 6 / 7
  - `sky.ucl` 6 / 6
- 成因：LPC `set("long", NOR + WHT @LONG` + **紧跟空行** 的写法，转换器把整段
  `@LONG` 丢了（`d/death/qiao1.c`、`d/death/baihuxue.c` 均可复现）。
- 影响：整个地府主线几乎无房间描述。

### N5（P3，非缺口但需记录）VRM 还有两个使用者

- `mudcore/world/area/maze.c`（`mudcore/system/object/void.c` 的 `up` 出口指向它）——
  mudcore 示例世界，未进 `d/`。
- `u/mudren/migong.c` —— 巫师个人测试区。
- 两者都**不在**武侠世界地图里，本轮不接；`VirtualMaze` 已做成通用模块，
  将来若要接只需再加一个 `virtual_mazes` 块。
