# 房间代码调用链示例 — quanzhen:diziju

本文以房间 `quanzhen:diziju`（全真教·地狱居）为例，说明关于一个房间的代码分布在哪些地方，以及它们是如何被找到和串联的。

## 1. 这个房间涉及的所有代码位置

| 层级 | 文件路径 | 职责 |
|------|----------|------|
| UCL 数据 | `data/world/quanzhen.ucl` | 声明房间有什么动作（`pull`），配什么参数（方向、目标、延迟、文案） |
| 加载器 | `lib/kantele/world/loader.ex` | 把 UCL 解析成 Elixir `Room` 结构体，存入房间进程内存 |
| 注册表 | `lib/kantele/world/room_action_handlers.ex` | 把房间 ID + handler 名映射到具体的 Elixir 模块 |
| 房间专属 handler | `lib/kantele/world/room_actions/quanzhen/diziju/pull.ex` | 这个房间专属的 3 行委托，把控制权交给通用处理器 |
| 通用处理器 | `lib/kantele/world/room_actions/pull_action.ex` | 读取 UCL 配置，执行“开门 + 定时关门”的通用逻辑 |
| 分发器 | `lib/kantele/world/room_action_dispatcher.ex` | 玩家输入的总入口，串联上述所有环节 |

---

## 2. 逐层展开

### 第 1 层：UCL 数据（声明式配置）

**文件：** `data/world/quanzhen.ucl`

```ucl
"diziju" = {
  name = "地狱居"
  exits = { down = "quanc:mishi" }
  actions = { pull = "do_pull" }           # verb → handler 名
  action_config = {                        # 数据驱动配置，供 PullAction 读取
    pull = {
      what = "cabinet"
      dir = "down"
      target = "quanc:mishi"
      delay_s = 8
      vision = "{npc}拉动了大铁环。"
      close_msg = "{npc}让凌霄弟子把吊桥放了下来。\n"
      timer_key = "diziju_pull"
    }
  }
}
```

**怎么找到：** 全局 UCL 房间定义按 `zone:room_id` 组织，`quanzhen` 区域的所有房间都在 `data/world/quanzhen.ucl` 里。

---

### 第 2 层：加载器（UCL → Elixir 结构体）

**文件：** `lib/kantele/world/loader.ex`

`Loader.load/1` 在游戏启动时（或测试时）解析上面的 UCL，把 `actions` 和 `action_config` 解析成 Elixir map，存入 `Room` 结构体：

```elixir
# loader.ex 第 620-621 行
actions: parse_room_actions(Map.get(room_data, :actions)),
action_config: parse_action_config(Map.get(room_data, :action_config)),
```

生成的 `Room` 结构体会包含：
- `actions: %{"pull" => "do_pull"}`
- `action_config: %{"pull" => %{what: "cabinet", dir: "down", target: "quanc:mishi", delay_s: 8, ...}}`

---

### 第 3 层：房间进程注册

生成的 `Room` 结构体被包装进房间进程，注册到 `:global` 名称表，名为 `{Kalevala.World.Room, "quanzhen:diziju"}`。进程状态里带着上面解析好的 `data.action_config`。

---

### 第 4 层：注册表（verb → handler 名 → 模块）

**文件：** `lib/kantele/world/room_action_handlers.ex`

`@registry` 里把房间 ID 映射到具体的 Elixir 模块：

```elixir
"quanzhen:diziju" => %{
  "do_pull" => {Kantele.World.RoomActions.Quanzhen.Diziju.Pull, :run}
},
```

**怎么找到：** 玩家输入 `pull cabinet` 后，系统先从房间进程取 `actions`，得到 `pull → do_pull`，再去 `@registry` 查 `"quanzhen:diziju"` 下的 `"do_pull"`，得到模块 `{Kantele.World.RoomActions.Quanzhen.Diziju.Pull, :run}`。

---

### 第 5 层：房间专属 handler（委托模式）

**文件：** `lib/kantele/world/room_actions/quanzhen/diziju/pull.ex`

这个房间专属的 `.ex` 文件，只做 3 行委托：

```elixir
defmodule Kantele.World.RoomActions.Quanzhen.Diziju.Pull do
  use Kantele.World.RoomAction

  def run(conn, params), do: PullAction.run(conn, params)
end
```

**它不自己写逻辑**，而是调用通用的处理器。

---

### 第 6 层：通用处理器

**文件：** `lib/kantele/world/room_actions/pull_action.ex`

```elixir
defmodule Kantele.World.RoomActions.PullAction do
  use Kantele.World.RoomAction

  def run(conn, %{trailing: trailing, room_id: room_id}) do
    case pull_config(room_id) do
      nil -> :not_handled
      cfg -> run_config(conn, room_id, cfg, String.trim(trailing || ""))
    end
  end

  defp pull_config(room_id) do
    case Room.action_config_by_id(room_id) do
      %{"pull" => cfg} when is_map(cfg) -> cfg
      _ -> nil
    end
  end
  # ... 具体的开门、定时关门逻辑
end
```

`PullAction.run/2` 通过 `Room.action_config_by_id("quanzhen:diziju")` 读取第 1 层中 UCL 配置好的 `action_config["pull"]`，然后：
1. 校验玩家输入的 `trailing` 是否匹配 `args`（`cabinet`）
2. 调用 `DynamicExit.open/5` 开 `down` 出口，通向 `quanc:mishi`
3. 调用 `DynamicExit.close_after/4` 登记 8 秒定时器，到点自动关门并广播 `close_msg`

---

## 3. 完整调用链图

```
玩家输入: "pull cabinet"
        │
        ▼
RoomActionDispatcher.dispatch/3
        │
        ├─ 取房间 actions: %{"pull" => "do_pull"}   ← 来自 Room 进程（Loader 从 UCL 加载）
        │
        ▼
RoomActionHandlers.lookup("quanzhen:diziju", "do_pull")
        │
        ├─ 返回: {Kantele.World.RoomActions.Quanzhen.Diziju.Pull, :run}
        │       ← 来自 @registry（room_action_handlers.ex）
        │
        ▼
apply(Kantele.World.RoomActions.Quanzhen.Diziju.Pull, :run, [conn, params])
        │
        ├─ 委托: PullAction.run(conn, params)
        │       ← 来自 room_actions/quanzhen/diziju/pull.ex
        │
        ▼
PullAction 读取 Room.action_config_by_id("quanzhen:diziju")["pull"]
        │
        ├─ 来自 UCL 数据（data/world/quanzhen.ucl，经 Loader 解析）
        │
        ▼
执行：开 down 出口 → 定时 8 秒 → 自动关门
```

---

## 4. 各代码片段的职责分工

| 位置 | 文件 | 职责 |
|------|------|------|
| **UCL 数据** | `data/world/quanzhen.ucl` | 声明这个房间有什么动作（`pull`），配什么参数（方向、目标、延迟、文案） |
| **Loader** | `lib/kantele/world/loader.ex` | 把 UCL 解析成 Elixir `Room` 结构体，存入房间进程内存 |
| **注册表** | `lib/kantele/world/room_action_handlers.ex` | 把房间 ID + handler 名映射到具体的 Elixir 模块 |
| **专属 handler** | `lib/kantele/world/room_actions/quanzhen/diziju/pull.ex` | 这个房间专属的 3 行委托，把控制权交给通用处理器 |
| **通用处理器** | `lib/kantele/world/room_actions/pull_action.ex` | 读取 UCL 配置，执行“开门 + 定时关门”的通用逻辑 |
| **分发器** | `lib/kantele/world/room_action_dispatcher.ex` | 玩家输入的总入口，串联上述所有环节 |

---

## 5. 关键结论

关于这个房间的代码，**不在一个文件里**，而是分布在 5 个不同的文件位置：

1. **`data/world/quanzhen.ucl`** — 数据（什么动作、什么参数）
2. **`lib/kantele/world/loader.ex`** — 加载器（UCL 变 Elixir 结构体）
3. **`lib/kantele/world/room_action_handlers.ex`** — 注册表（房间 → 模块映射）
4. **`lib/kantele/world/room_actions/quanzhen/diziju/pull.ex`** — 房间专属入口（3 行委托）
5. **`lib/kantele/world/room_actions/pull_action.ex`** — 通用执行逻辑（开门、定时器）

如果要调整 `lib/kantele/` 内部的目录结构，**只要不改 `defmodule` 模块名**，上面这条链路中的 `room_action_handlers.ex` 里的模块引用都不需要改，编译也不会受影响。你只需要在移动 `.ex` 文件后，确保 `mix compile` 通过即可。

---

## 6. UCL 与 .ex 的关系总结

| 方向 | 是否存在 | 说明 |
|------|----------|------|
| 通用 `.ex` → 读取 → UCL 数据 | **存在** | `PullAction` 通过 `Room.action_config_by_id/1` 读取 UCL 配置 |
| 独占 `.ex` → 调用 → 通用 `.ex` | **存在部分** | 委托模块（如 `diziju/pull.ex`）调用 `PullAction.run/2` |
| 通用 `.ex` → 读取 → 独占 `.ex` | **不存在** | 通用处理器不依赖任何单房间 `.ex` 文件 |
| `.ex` → 写回 → UCL | **不存在** | UCL 是只读配置，运行时不修改 `.ucl` 文件 |
