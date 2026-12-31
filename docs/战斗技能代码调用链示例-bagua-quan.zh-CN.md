# 战斗技能代码调用链示例 — bagua-quan（八卦拳）

本文以武学「bagua-quan」（八卦拳）为例，说明 `lib/kantele/combat/skills/` 下的 `.ex` 文件是如何被系统找到和调用的，以及完整的调用链是什么样子。

## 1. 涉及的代码文件

| 层级 | 文件路径 | 职责 |
|------|----------|------|
| 技能注册表 | `lib/kantele/combat/skills.ex` | 技能 id → 实现模块的静态映射 |
| 技能定义 | `lib/kantele/combat/skills/bagua_quan.ex` | 招式表、id、valid_enable、query_action、practice_cost 等 |
| 绝招实现 | `lib/kantele/combat/skills/performs/bagua_quan/gua.ex` | perform「劈卦八卦拳」的门槛校验、资源消耗、伤害结算 |
| Perform 分派 | `lib/kantele/combat/performs.ex` | 按 `perform_id`（如 `"bagua-quan/gua"`）反查实现模块 |
| 武学 Behaviour | `lib/kantele/combat/skill.ex` | 技能模块必须实现的回调契約（id/valid_enable/query_action 等） |
| Perform Behaviour | `lib/kantele/combat/perform.ex` | 绝招模块必须实现的回调契約（run/resolve_incoming 等） |

---

## 2. 逐层展开

### 第 1 层：技能注册表（id → 模块）

**文件：** `lib/kantele/combat/skills.ex`

```elixir
# 第 10 行附近
"bagua-quan" => Kantele.Combat.Skills.BaguaQuan,
```

这是一个静态 `@skills` map，把技能字符串 id 映射到 Elixir 模块。系统通过 `Kantele.Combat.Skills.get("bagua-quan")` 就能拿到 `Kantele.Combat.Skills.BaguaQuan` 这个模块。

**怎么找到：** 所有技能都在 `skills.ex` 的 `@skills` map 中注册，按技能 id 索引。

---

### 第 2 层：技能定义（招式表 + 回调）

**文件：** `lib/kantele/combat/skills/bagua_quan.ex`

```elixir
defmodule Kantele.Combat.Skills.BaguaQuan do
  use Kantele.Combat.Skill

  @actions [
    %{"action" => "$N双掌一错，使出「乾字决」...", "force" => 60, "attack" => 20, ...},
    %{"action" => "$N绕着$n一转...", "force" => 80, "attack" => 25, ...},
    # ... 共 8 式招式
  ]

  @impl true
  def id(), do: "bagua-quan"

  @impl true
  def valid_enable(usage), do: usage in ["cuff", "parry"]

  @impl true
  def practice_cost(), do: %{qi: 65, neili: 40}

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @impl true
  def perform_list() do
    %{
      "gua" => Kantele.Combat.Skills.Performs.BaguaQuan.Gua
    }
  end
end
```

这个模块负责：
- 声明招式表（`@actions`，对应 LPC `skill.c` 的招式数据）
- 实现 `id/0`、`valid_enable/1`、`query_action/2` 等 `Kantele.Combat.Skill` 行为回调
- 通过 `perform_list/0` 声明该技能拥有哪些绝招（perform），如 `"gua"` → `Kantele.Combat.Skills.Performs.BaguaQuan.Gua`

---

### 第 3 层：绝招实现（perform「劈卦八卦拳」）

**文件：** `lib/kantele/combat/skills/performs/bagua_quan/gua.ex`

```elixir
defmodule Kantele.Combat.Skills.Performs.BaguaQuan.Gua do
  @behaviour Kantele.Combat.Perform

  @perform_id "bagua-quan/gua"
  @move_name "「劈卦八卦拳」"

  @impl true
  def run(conn) do
    character = conn.character
    # ... 门槛检查：武器、等级、映射、准备、内力
    # ... 向目标发送 combat/perform-incoming 事件
    # ... 广播起手式文案
  end

  @impl true
  def resolve_incoming(conn, character, attacker, data) do
    # ... 目标侧结算：命中/闪避判定、扣气血、扣内力、忙乱
  end
end
```

这个模块负责：
- `run/1`：攻击方入口，校验门槛（空手、八卦拳≥70级、激发拳法、准备拳法、内力≥200），扣资源，发起攻击事件
- `resolve_incoming/4`：目标侧结算，命中则扣气血并反馈攻击方忙乱，未命中则扣较少内力

---

### 第 4 层：Perform 分派（perform_id → 模块）

**文件：** `lib/kantele/combat/performs.ex`

```elixir
def lookup(perform_id) when is_binary(perform_id) do
  with [skill_id, move] <- String.split(perform_id, "/", parts: 2),
       skill when not is_nil(skill) <- Skills.get(skill_id),
       target when not is_nil(target) <- skill.perform_list()[move] || skill.exert_list()[move] do
    target
  else
    _ -> nil
  end
end
```

给定 `"bagua-quan/gua"`，先拆分为 `skill_id = "bagua-quan"`、`move = "gua"`，然后：
1. `Skills.get("bagua-quan")` → `Kantele.Combat.Skills.BaguaQuan`
2. `BaguaQuan.perform_list()["gua"]` → `Kantele.Combat.Skills.Performs.BaguaQuan.Gua`

---

## 3. 完整调用链图

### 场景 A：玩家施展绝招「劈卦八卦拳」

```
玩家输入: perform gua  (或对应的绝招命令)
        │
        ▼
Combat 命令处理器
        │
        ├─ 取角色 stats: %{"bagua-quan" => 75, "cuff" => 70, ...}
        │
        ▼
Performs.lookup("bagua-quan/gua")
        │
        ├─ Skills.get("bagua-quan") → Kantele.Combat.Skills.BaguaQuan
        │   ← lib/kantele/combat/skills.ex 注册表
        │
        ├─ BaguaQuan.perform_list()["gua"]
        │   → Kantele.Combat.Skills.Performs.BaguaQuan.Gua
        │   ← lib/kantele/combat/skills/bagua_quan.ex 第 175-179 行
        │
        ▼
Kantele.Combat.Skills.Performs.BaguaQuan.Gua.run(conn)
        │
        ├─ check_weapon(conn)          ← 空手检查
        ├─ check_levels(conn)           ← bagua-quan ≥ 70
        ├─ check_mapped(conn)           ← 激发 cuff → bagua-quan
        ├─ check_resources(conn)        ← neili ≥ 200
        │
        ├─ 向目标发送 %Event{topic: "combat/perform-incoming", ...}
        │
        ├─ Broadcast 起手式文案
        │
        ▼
执行完成，返回 conn
```

### 场景 B：战斗轮次中自动出招（query_action）

```
战斗 Engine 轮次
        │
        ▼
取攻击者当前 enable 的武学: "bagua-quan"
        │
        ▼
Kantele.Combat.Skills.get("bagua-quan")   ← skills.ex 注册表
        │
        ▼
BaguaQuan.query_action(level, rng)         ← bagua_quan.ex 第 157 行
        │
        ├─ 从 @actions 中按等级挑选一招（如 "坤字决"）
        │   ← lib/kantele/combat/skills/bagua_quan.ex @actions
        │
        ▼
返回招式数据 %{action: "...", attack: 25, damage: 7, ...}
        │
        ▼
Engine 按招式数据计算命中/伤害，广播战斗文案
```

---

## 4. 各文件职责总结

| 文件 | 是否必须 | 职责 |
|------|----------|------|
| `skills.ex` | 是 | 技能 id → 模块的全局注册，没有此行该技能不可用 |
| `bagua_quan.ex` | 是 | 技能核心定义：招式表、等级门槛、enable 条件、绝招列表 |
| `performs/bagua_quan/gua.ex` | 是（若有绝招）| 具体绝招的门槛、消耗、伤害结算逻辑 |
| `performs.ex` | 是 | 按 `perform_id` 反查绝招模块，做目标侧分派 |
| `skill.ex` | 是（行為）| 定义技能模块必须实现的回调契約（id/valid_enable/query_action） |
| `perform.ex` | 是（行為）| 定义绝招模块必须实现的回调契約（run/resolve_incoming） |

---

## 5. 与 UCL 的关系（对比房间动作）

| 方面 | 房间动作（room_actions） | 战斗技能（combat/skills） |
|------|------------------------|------------------------|
| 数据来源 | `data/world/*.ucl`（Loader 解析） | 硬编码在 `.ex` 文件的 `@actions` 中 |
| 注册方式 | `@registry`（room_action_handlers.ex） | `@skills`（skills.ex） |
| 运行时读取 | `Room.action_config_by_id/1` | `Skills.get/1` → 模块直接调用回调 |
| 文件与模块 | 可独立移动，只要 `defmodule` 不变 | 同上，只要 `defmodule` 不变 |

---

## 6. 关键结论

1. **`combat/skills/` 下的 `.ex` 文件不是孤立存在**，它们通过 `skills.ex` 的注册表被系统统一索引。
2. **技能模块只负责数据和规则**，不直接处理网络连接或玩家输入，实际执行由 `Perform` 模块的 `run/1` 和 `resolve_incoming/4` 承担。
3. **绝招（perform）是技能的子单元**，通过 `perform_list/0` 关联到父技能，按 `perform_id = "技能id/招式名"` 分派。
4. **移动 `.ex` 文件路径不影响调用**，只要 `defmodule` 模块名不变，`skills.ex` 里的映射和 `performs.ex` 里的反查都不需要改动。

需要我对另一个技能（如 `taiji-quan` 或 `huashan-jian`）也做一次类似的拆解，对比它们的调用链差异吗？
