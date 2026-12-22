# P7 多阶段动态追杀 NPC 链 — 设计方案（NEEDS_DESIGN）

> 状态：设计中，待用户确认关键决策点  
> 权威源：`C:\files\git\mud`（LPC 原版）  
> 原则：按 LPC 逐行对齐，不简化、不省略判定顺序与文案；EX 内容 ≥ LPC，零信息丢失。

---

## 一、设计背景

EX 已完结执法系统（PunishDaemon + NpcActions.Punisher + 捕快 + 门派追杀），对应 LPC：
- `adm/daemons/punishd.c` — 定时扫描，按屠戮/通缉/门派背叛筛选目标，派出惩罚者/捕快
- `inherit/char/punisher.c` — 单阶段追杀：背叛师门 → 派出 1 个惩罚者 → 跟随 → 无法 halt → 1% 受伤 → 废功 → 销毁

**P7 的增量**：在单阶段 punisher 基础上，扩展为"**多阶段动态追杀 NPC 链**" —— 由玩家特定行为触发，按阶段派出不同追杀 NPC，NPC 能跨区域追踪玩家，每阶段结束（击杀/超时/玩家废功）后自动进入下一阶段或结束链条。

LPC 中没有现成的"多阶段追杀链"单一文件，P7 的 LPC 对应物是 `punisher.c` 的**行为语义**（追杀/废功/1% 受伤/`halt` 禁止/`no_fight` 强制广场），在 EX 中复用 `NpcActions.Punisher`；阶段编排、跨区域追踪、链条状态机为 EX 新增设计。

---

## 二、核心概念

| 概念 | 说明 |
|---|---|
| **追杀链 (chase_link)** | 由一次玩家触发条件启动的一串阶段化追杀，包含：触发玩家、当前阶段索引、各阶段 NPC 引用、开始时间、过期时间、结束原因 |
| **阶段 (stage)** | 链条中的一个环节，定义追杀 NPC 的模板、数量、难度、出现延迟、阶段超时时间 |
| **跨区域追踪** | 追杀 NPC 能随玩家跨 zone 移动，使用 `RoomActions.Helpers.move_to/2` 瞬移（NPC 与玩家共用同一条路径） |
| **触发条件** | 玩家行为满足特定条件后启动链条（如击杀特定 NPC、累积屠戮、任务抉择等），具体条件见 §4 |

---

## 三、阶段模型（待用户确认具体值）

每个阶段定义为一个不可变 map：

```elixir
%{
  stage: 1,                                    # 阶段索引，从 1 开始
  npcs: [%{template: "punisher_xxx", count: 1}], # 追杀 NPC 模板与数量
  delay_ms: 0,                                 # 阶段启动后延迟多久派出 NPC（毫秒）
  timeout_ms: 300_000,                         # 阶段超时，超时未结束则进入下一阶段或结束链
  on_stage_end: :next_stage | :end_chain       # 阶段结束后的动作
}
```

**示例阶段链（待用户确认）**：
- 阶段 1：1 名小兵追杀者（弱），delay 0，timeout 5 分钟，击杀后进入阶段 2
- 阶段 2：1 名精英追杀者（中），delay 10 秒，timeout 10 分钟，击杀后进入阶段 3
- 阶段 3：1 名头目追杀者（强），delay 30 秒，timeout 15 分钟，击杀后链条结束

**奖励/惩罚（待用户确认）**：
- 击杀阶段 NPC：经验/潜能/物品掉落（复用 `Kantele.World.Hunting` 掉落逻辑或独立奖励表）
- 玩家被废功：按现有 punisher 的 `punish_ob` 流程（detach/betrayer + skill_expell_penalty）
- 链条完成全部阶段：特殊奖励或成就标记

---

## 四、触发条件（待用户确认）

什么情况下启动追杀链？候选方案（可多选）：

1. **屠戮阈值达标**：`combat/need_punish` 被设置后，除了派单阶段惩罚者，还可并行启动追杀链（阶段数随 need_punish 严重程度递增）
2. **击杀特定 NPC**：玩家击杀某个关键 NPC（如门派掌门、重要 NPC），触发该 NPC 所属势力的追杀链
3. **任务抉择**：完成某个任务时选择"反派"分支，触发追杀
4. **恶名值达标**：玩家累积恶名/杀气值超过阈值，触发通缉追杀链

**需要用户确认**：选哪一种或几种作为 P7 第一版的触发条件？具体阈值是多少？

---

## 五、跨区域追踪机制

### 5.1 NPC 跨 zone 移动
- `RoomActions.Helpers.move_to/2` 已支持玩家瞬移（改 `room_id` + 发 Movement 事件 + 重订阅频道 + 触发 `room/look`）
- NPC 复用同一条 `move_to/2` 路径，无需额外实现
- 追杀 NPC 在 `scan/`心跳中发现玩家不在同一房间时，立即 `move_to` 到玩家所在房间（对应 LPC `punisher.c::scan()` 中目标离开房间时的处理，但 EX 中不是直接销毁，而是跟随）

### 5.2 no_fight 房间处理
- 若玩家进入 `no_fight` 房间，复用 `NpcActions.Punisher.ensure_not_no_fight/3`：双方强制移到 `city:guangchang`，广播「孽徒！那里逃？」，然后恢复追杀（对应 LPC `start_punish` 的 no_fight 分支）

### 5.3 NPC 丢失目标
- 若玩家下线或进入不可达区域，追杀 NPC 按 `scan()` 逻辑：等待一段时间后销毁（对应 LPC `scan()` 目标丢失时 `destruct`）

---

## 六、状态机流转

```
[空闲] --(触发条件达成)--> [阶段 1] --(阶段 NPC 全部击杀)--> [阶段 2] --> ... --> [阶段 N] --> [链条结束]
                              |                          |
                       (阶段超时)                   (阶段超时)
                              |                          |
                              v                          v
                          [进入下一阶段]           [链条结束/转为通缉]
                              |
                       (玩家被废功)
                              |
                              v
                        [链条结束]
```

### 6.1 状态存储
- 活跃追杀链存储在 `PunishDaemon` state 的 `:chase_links` map 中（key = 链 ID，value = 链状态）
- 也可独立为 `Kantele.World.ChaseLink` GenServer，由 PunishDaemon 每轮扫描时回调

### 6.2 与 PunishDaemon 集成
- PunishDaemon 每轮扫描（180+random(60) 秒）时，除现有筛选外，额外：
  1. 检查活跃追杀链：各阶段 NPC 是否存活、是否超时、玩家是否在线
  2. 对超时阶段：执行 `on_stage_end`（进入下一阶段或结束链）
  3. 对新触发条件：创建新追杀链
- 实际派发 NPC 由 `NpcActions.Punisher.start_punish/3` 执行（复用现有行为模块）

### 6.3 事件链
| 事件 | 方向 | 作用 |
|---|---|---|
| `chase_link/start` | 触发条件 → PunishDaemon | 创建新追杀链，派发阶段 1 NPC |
| `chase_link/stage_end` | 阶段 NPC 死亡/超时 → PunishDaemon | 进入下一阶段或结束链 |
| `chase_link/finish` | 链条结束 → 玩家 | 发放奖励/清除标记/rumor 公告 |
| `punish/start` | PunishDaemon → 追杀 NPC | `start_punish`：记录目标、移动到玩家房、广播、follow、kill_ob |
| `punish/ob` | 追杀 NPC → 玩家 | 目标晕厥/死亡时执行废功、detach/betrayer 更新、rumor、销毁 NPC |

---

## 七、RNG 与随机性（按 LPC）

- LPC `random(N)` 取值域 `[0, N-1]`；EX 用 `:rand.uniform(N) - 1`（已在 `Hunting.lpc_rand/1` 中对齐）
- 阶段 NPC 出现延迟、NPC 属性波动（如适用）均使用 `:rand.uniform(N) - 1`
- 不额外 `+1`，严格对齐 LPC

---

## 八、验收标准

- `mix compile` 通过；UCL 改动 `python scripts/validate_ucl.py <file>` 通过
- 定向测试覆盖：触发条件达成、阶段派发、跨区域移动、no_fight 强制广场、阶段超时流转、链条结束奖励/惩罚
- 文案、判定顺序、RNG 顺序与 LPC `punisher.c` 一致
- 不自行运行全量回归（`AGENTS.md §0.4`）

---

## 九、待用户确认的决策点

1. **触发条件**：选哪一种（屠戮阈值 / 击杀特定 NPC / 任务抉择 / 恶名值达标）？可多选，但建议 P7 第一版只选 1-2 种。
2. **阶段数与每阶段 NPC**：建议 3 阶段（小兵→精英→头目），每个阶段的 NPC 模板、数量、难度如何定义？
3. **阶段超时时间**：每个阶段多长时间未结束则进入下一阶段或结束链？
4. **奖励机制**：击杀阶段 NPC 和完成全链的奖励是什么？（经验/潜能/物品/成就标记）
5. **与现有 PunishDaemon 的关系**：P7 追杀链是并行于现有单阶段 punisher（双重追杀），还是替代现有单阶段派发（合并为链条）？

请在上述 5 点给出明确指示后，我按设计方案进入实施阶段（编写 `ChaseLink` 状态机、阶段配置、触发条件接入、定向测试）。
