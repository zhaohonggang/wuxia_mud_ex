# 黑森林虚拟迷宫（VRM）移植计划（2026-12-13）

> 状态：**已立项，待实现**（Task #6）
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
| `recall` maze 门 | `RecallCommand` 只查 area，不查 `maze` | **缺失** |
| `rideto` maze 门 | `RidetoCommand` 不查 `maze` | **缺失** |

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

| Task | 内容 | 验收 |
|---|---|---|
| V1 | `VirtualMaze` 生成器 + 房间注册 | 10×10 全连通；坐标/出口双向；清理后可重建 |
| V2 | 黑森林入口/出口 + `jimiesi`/`baihuxue` 接线 | 从 `jimiesi` 北进入，走通迷宫从 `baihuxue` 南出 |
| V3 | 房间描述/NPC/户外标记 | 描述逐字、`outdoors=0`、NPC 配置可注入 |
| V4 | 高昌 `maze` 标记 | 12 个房间 flag 落地；UCL 校验通过 |
| V5 | `recall`/`rideto` maze 门 | 迷宫内两条命令均被拒绝，文案逐字 |
| V6 | 地图绘制（可选） | 开关关闭时不输出地图；开启时格式与 LPC 一致 |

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
