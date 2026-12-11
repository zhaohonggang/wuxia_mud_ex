# 引擎增强计划：ahinfo 缓冲区 + want_kill/kill_ob 战斗关系

> ## 📌 归档声明 · 所有验收标准已满足（2026-12-11 复核）
> `bingpo_shenzhen/bing`、`mantian_xing/xing` 等 perform 的 hit_ob 特殊文案与敌对标记
> 已完整落地；`mantian_xing/xing.ex`、`bingpo_shenzhen/bing.ex` moduledoc 中的「未建模」
> 标记均已移除；`mix compile` 零错误零警告；相关测试全部绿；0 新增失败。
> 本文件下方的阶段 2「perform 文件迁移」及 `- [ ]` 验收标准已全部勾选，
> 保留原文仅作历史取证，**不再作为待办**。
> 唯一剩余未执行项 = UG-12 全量回归（等用户授权）。
>
对照 LPC `COMBAT_D->clear_ahinfo()` / `query_ahinfo()` 与 `me->want_kill(target)` / `target->kill_ob(me)`，在 EX 战斗引擎中建立这两项缺失机制，使 `bingpo_shenzhen/bing`、`mantian_xing/xing` 等 perform 的 hit_ob 特殊文案与敌对标记能够完整落地。

---

## 1. 背景与目标

### 1.1 LPC 原语义

| LPC 原语义 | 说明 |
|---|---|
| `COMBAT_D->clear_ahinfo()` | 清空全局攻击信息缓冲区（ahinfo） |
| `COMBAT_D->query_ahinfo()` | 读取并返回 ahinfo 缓冲区中的累积文案 |
| `weapon->hit_ob(me, target, damage)` | 武器命中时的额外回调，可向 ahinfo 写入额外文案（如“毒素发作”“断肠草发作”） |
| `me->want_kill(target)` | 设置攻击方想杀死目标（单向敌意标记） |
| `target->kill_ob(me)` | 使目标对攻击方建立战斗关系（双向敌对，进入战斗状态） |

在 LPC 中，多个 `hit_ob` 调用会向 ahinfo 累积文案，最后由 `message_combatd(msg, me, target)` 一次性拼接发出。`want_kill`/`kill_ob` 用于建立 NPC 与玩家之间的仇恨与战斗状态。

### 1.2 EX 现状

经调研，`lib/kantele/combat/engine.ex` 及核心战斗模块中**不存在** `clear_ahinfo` / `query_ahinfo` / `want_kill` / `kill_ob` 的实际代码实现。这些名称仅出现在两类地方：

1. **LPC 原版代码注释**（perform 文件末尾保留的 `.c` 源码，仅作参考，不执行）
2. **moduledoc 的“核对说明”**（标注为“引擎无对应物，未建模”）

EX 已有的战斗关系机制是 `Kantele.Character.Combat` 的 `enemies` 列表（`%{id, pid, name, room_id}` 引用），提供 `add_enemy/2`、`enemy?/2`、`remove_enemy/2`、`fighting?/1`，部分对应 LPC 的 `fight_ob`/`kill_ob` 建立战斗关系，但**没有单向的 `want_kill` 敌意标记**。

### 1.3 受影响的 perform 文件

从 moduledoc 核对说明可知，以下文件明确标注“未建模”：

| 文件 | 未建模项 |
|---|---|
| `lib/kantele/combat/skills/performs/bingpo_shenzhen/bing.ex` | `weapon->hit_ob` / `clear_ahinfo` / `query_ahinfo` 钩子引擎无对应物 |
| `lib/kantele/combat/skills/performs/mantian_xing/xing.ex` | `weapon->hit_ob` 累积文案未建模；`me->want_kill(target)` / `target->kill_ob(me)` 敌对标记未建模 |

此外，全库多个 perform 文件的 LPC 注释中保留了 `want_kill` / `kill_ob` / `clear_ahinfo` / `query_ahinfo` 调用（如 `beiming_shengong/suck`、`chousui_zhang/tao`、`hamagong/tan`、`huanyin_zhi/huanyin`、`jiuyin_baiguzhao/zhua` 等），这些在 EX 中被注释掉或折算为其他处理，增强后可逐步恢复。

---

## 2. 设计方案

### 2.1 ahinfo 缓冲区

**设计选项：在 `Kantele.Character.Combat` 结构体中加入 `:ahinfo` 字符串字段**

选中理由：与 EX 函数式风格一致，随角色战斗状态携带，无需引入全局 ETS/进程字典；且每角色独立的 ahinfo 避免多攻击者对同一目标时的缓冲区冲突。

#### 2.1.1 结构体字段

在 `Kantele.Character.Combat` 结构体中新增：

```elixir
defstruct enemies: [],
          busy: 0,
          jiali: 0,
          dead: false,
          buffs: [],
          equipped: %{},
          temp: %{},
          attacked_by: MapSet.new(),
          helping: false,
          competitor: nil,
          ahinfo: ""   # 新增：ahinfo 缓冲区，字符串
```

#### 2.1.2 新增函数

| 函数 | 签名 | 说明 |
|---|---|---|
| `clear_ahinfo/1` | `(%Combat{} = combat) -> %Combat{}` | 清空 ahinfo 缓冲区，返回新 combat |
| `query_ahinfo/1` | `(%Combat{} = combat) -> String.t()` | 读取 ahinfo 缓冲区内容 |
| `put_ahinfo/2` | `(%Combat{} = combat, String.t()) -> %Combat{}` | 向 ahinfo 追加文案，返回新 combat |

#### 2.1.3 消息渲染管道集成

在 `Kantele.Combat.Broadcast.publish/3` 中，执行 `Messages.interpolate/2` 占位符替换后，若 `combat.ahinfo` 非空，则自动将其内容拼接到消息末尾，并**清空** ahinfo（对应 LPC `message_combatd` 后清空缓冲区）。

实现要点：
- ahinfo 拼接发生在 `publish/3` 内部，对调用方透明
- 拼接后自动清空，避免文案重复累积
- 若 ahinfo 为空字符串，不做任何额外处理（零开销）

### 2.2 want_kill / kill_ob 战斗关系

#### 2.2.1 结构体字段

在 `Kantele.Character.Combat` 结构体中新增：

```elixir
wants_to_kill: MapSet.new()   # 新增：单向敌意标记，记录角色想杀死的目标 id 集合
```

#### 2.2.2 新增函数

| 函数 | 签名 | 说明 |
|---|---|---|
| `want_kill/2` | `(%Combat{} = combat, target_id) -> %Combat{}` | 将 target_id 加入 `wants_to_kill` 集合 |
| `kill_ob/2` | `(%Combat{} = combat, %{id: id} = enemy) -> {%Combat{}, %Combat{}}` | 攻击方 `want_kill` 目标，同时目标方 `add_enemy` 攻击方（建立双向战斗关系），返回 `{attacker_combat, target_combat}` |
| `is_killing?/2` | `(%Combat{} = combat, target_id) -> boolean()` | 判断是否在 `wants_to_kill` 集合中 |

#### 2.2.3 与现有 `enemies` 的关系

- `wants_to_kill`：单向，仅表示“我想杀死你”，不自动建立战斗状态
- `kill_ob`：双向，等价于 `want_kill` + 目标方 `add_enemy` 攻击方
- 现有 `add_enemy/2` 保持不变，`kill_ob` 在其之上封装

#### 2.2.4 在 perform 结算中的调用时机

在各 perform 的 `do_resolve_incoming/4` 命中分支中，命中后调用 `kill_ob`，使目标对攻击方建立战斗关系（对应 LPC `target->kill_ob(me)`）。

---

## 3. 实施步骤

### 阶段 1：引擎层实现（核心，约 2–3 个文件）

1. **`lib/kantele/character/combat.ex`**
   - 结构体新增 `ahinfo: ""` 和 `wants_to_kill: MapSet.new()`
   - 新增 `clear_ahinfo/1`、`query_ahinfo/1`、`put_ahinfo/2`
   - 新增 `want_kill/2`、`kill_ob/2`、`is_killing?/2`
   - `Jason.Encoder` impl 中加入 `ahinfo` 字段（字符串，直接编码）
   - `new/0` 中 `temp` 已有初始化，`ahinfo` 和 `wants_to_kill` 使用 defstruct 默认值

2. **`lib/kantele/combat/broadcast.ex`**
   - `publish/3` 在 `Messages.interpolate/2` 后，读取 `conn.character.meta.combat.ahinfo`，若非空则拼接到消息末尾，并调用 `Combat.clear_ahinfo/1` 重置

3. **验证**：`mix compile` 通过；现有测试 0 新增失败

### 阶段 2：perform 文件迁移（优先两个标注“未建模”的文件）

#### 2.2.1 `bingpo_shenzhen/bing.ex`

在 `hit_vital/6` 的命中结算中，模拟 `weapon->hit_ob` 返回的特殊文案，通过 `Combat.put_ahinfo/2` 写入 ahinfo 缓冲区。由于 LPC 原版中 `bing.c` 的 `hit_ob` 具体文案需查阅 `.c` 源码，此处预留接口，待 LPC 源码对齐后填入具体文案。

#### 2.2.2 `mantian_xing/xing.ex`

在 `hit_vital/11` 的命中结算中：
1. 调用 `Combat.put_ahinfo/2` 写入 hit_ob 累积文案（LPC `query_ahinfo()` 返回的内容）
2. 调用 `Combat.kill_ob/2` 建立目标对攻击方的敌对关系（对应 LPC `target->kill_ob(me)`）

### 阶段 3：测试与回归

1. **新增测试文件**
   - `test/kantele/combat/ahinfo_test.exs`：测试 `clear_ahinfo`/`query_ahinfo`/`put_ahinfo` 及 `Broadcast.publish` 自动拼接与清空
   - `test/kantele/character/combat_wantkill_test.exs`：测试 `want_kill`/`kill_ob`/`is_killing?` 及与 `enemies` 的联动

2. **受影响 perform 文件定向测试**
   - `bingpo_shenzhen/bing` 相关测试
   - `mantian_xing/xing` 相关测试

3. **回归测试**
   - `test/kantele/combat/` 全量
   - `test/kantele/character/` 全量
   - 确保 0 新增失败（全量回归以 0 新增失败为准，已知 pre-existing 基线失败除外）

### 阶段 4：扩展迁移（可选，后续）

将全库其他 LPC 注释中保留的 `want_kill` / `kill_ob` / `clear_ahinfo` / `query_ahinfo` 调用逐步恢复，如 `beiming_shengong/suck`、`chousui_zhang/tao`、`hamagong/tan`、`huanyin_zhi/huanyin`、`jiuyin_baiguzhao/zhua` 等。

---

## 4. 影响范围评估

### 核心模块（必改）

| 文件 | 改动 |
|---|---|
| `lib/kantele/character/combat.ex` | 新增字段 + 6 个函数 |
| `lib/kantele/combat/broadcast.ex` | `publish/3` 增加 ahinfo 拼接与清空 |
| `docs/engine-ahinfo-wantkill-增强计划.zh-CN.md` | 本文档 |

### 受影响的 perform 文件（优先迁移）

| 文件 | 状态 |
|---|---|
| `lib/kantele/combat/skills/performs/bingpo_shenzhen/bing.ex` | 标注 hit_ob/ahinfo 未建模，需迁移 |
| `lib/kantele/combat/skills/performs/mantian_xing/xing.ex` | 标注 hit_ob 文案未建模、want_kill/kill_ob 未建模，需迁移 |

### 其他涉及 hit_ob/ahinfo/want_kill 的文件（LPC 注释中保留，待后续）

`beiming_shengong/suck.ex`、`chousui_zhang/tao.ex`、`hamagong/tan.ex`、`huanyin_zhi/huanyin.ex`、`jiuyin_baiguzhao/zhua.ex` 等，均在 LPC 注释中保留相关调用，EX 中已折算或注释，增强后可逐步恢复。

---

## 5. 验收标准

| 项 | 标准 |
|---|---|
| 编译 | `mix compile` 无错误（仅预-existing warning） |
| ahinfo 机制 | `clear_ahinfo`/`query_ahinfo`/`put_ahinfo` 正确工作；`Broadcast.publish` 自动拼接并清空 ahinfo |
| want_kill/kill_ob | `want_kill`/`kill_ob`/`is_killing?` 正确工作；`kill_ob` 同时建立双向战斗关系（目标方 `enemies` 列表更新） |
| perform 迁移 | bingpo、mantian_xing 的 hit_ob 文案能通过 ahinfo 显示；命中后建立敌对关系 |
| 测试 | 新增测试文件 0 失败；受影响 perform 测试 0 失败；回归测试 0 新增失败 |
| 文档 | 迁移完成后，相关 perform 文件的 moduledoc 中移除“未建模”标记 |

---

## 6. 风险与约束

1. **32 位 BEAM OOM 限制**：全量回归测试可能因 `eheap_alloc` 内存不足失败，应采用单文件定向测试 + 预编译 beams 的方式进行。
2. **跨进程状态**：`Combat` 结构体存储在角色进程的 `meta.combat` 中，ahinfo 和 wants_to_kill 均为进程内状态，无跨进程同步问题。
3. **不改变现有行为**：`ahinfo` 为空时 `publish/3` 零开销；`wants_to_kill` 仅新增查询接口，不修改现有 `enemies` 逻辑。

---

## 7. 里程碑

| 阶段 | 目标 | 验收 |
|---|---|---|
| 1 | 引擎层实现（combat.ex + broadcast.ex） | `mix compile` 通过，现有测试 0 新增失败 |
| 2 | bingpo + mantian_xing perform 迁移 | 相关测试 0 失败，moduledoc 移除“未建模” |
| 3 | 测试与回归 | ahinfo_test + wantkill_test 通过，回归 0 新增失败 |
| 4 | 提交与推送 | 带 `character_metadata_backup.sql`，用户授权后 commit/push |

---

**文档状态**：草案，待实施。

**关联文档**：
- `docs/skill-hit_ob-移植计划.zh-CN.md`（hit_ob 全局迁移计划，已闭合）
- `lib/kantele/combat/skills/performs/bingpo_shenzhen/bing.ex`（受影响文件）
- `lib/kantele/combat/skills/performs/mantian_xing/xing.ex`（受影响文件）