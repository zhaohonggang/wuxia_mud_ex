# S-05 `challenge.c` 跨核对报告（挑战者摆擂）

> 依据：`docs/剧情守护进程移植计划.zh-CN.md` §3 S-05、§2 矩阵第 14 行
> LPC 源：`C:\files\git\mud\adm\daemons/story/challenge.c`（385 行）
> ex 实现：`lib/kantele/world/story/challenge.ex` + `lib/kantele/world/story/challenger.ex`
> 状态：已完成复核，发现实质缺口，需按 `AGENTS.md` §0.1 报告并建立移植计划

---

## 1. 总览

| 维度 | LPC `challenge.c` | ex `Story.Challenge` + `Story.Challenger` | 评估 |
|------|-------------------|-------------------------------------------|------|
| 叙事框架 | `story[]` 数组 + `query_story_message/1` + `continue_story/1` 定时状态机 | `Story.Behaviour` (`init_state/0`, `prompt/0`, `step/2`) 定时链 | 基本对齐 |
| 挑战者生成 | `NPC_D->create_challenger()` → `/d/city/guangchang` | `Challenger.do_spawn/3` → 随机玩家房间或 `liuxi:guangchang` | 部分对齐（房间策略不同） |
| 大宗师点评 | `master_opinion/1~4`：4 位大宗师依次点评 | **缺失** | REAL_GAP |
| 玩家资格筛选 | `find_respond/1`：经验 1/2~3 倍区间 | **缺失**（任何玩家均可 `accept`） | REAL_GAP |
| 应战校验 | `cannot_accept/1`：6 重拒绝条件 | 最简校验（无挑战者/已应战/已被接下/未等待） | 部分对齐（缺太强/太弱拒绝） |
| 应战流程 | `accept_for_challenge/1`：移房 + `competition_with` | `Challenger.accept/2`：登记 `accepted_by`，广播 | 部分对齐（缺移房，战斗走现有引擎） |
| 战斗中taunts | `continue_story` CHALLENGER_IS_FIGHTING：按性别 fenco/menco 随机喊话 | **缺失** | REAL_GAP |
| 超时/无人应战 | `NO_USER_CAN_RESPOND` + 传闻 | **缺失** | REAL_GAP |
| 水平太差 | `CHALLENGER_IS_TOO_CHEAP` + 连续 taunt 消息 | **缺失** | REAL_GAP |
| 日本鬼子被劈 | `CHALLENGER_KILLED_BY_ULTRA` + 传闻 | **缺失** | REAL_GAP |
| 传闻频道 | `CHANNEL_D->do_channel(..., "rumor", ...)` | `Communication.announce("general", ...)` | 差异（频道不同） |
| 挑战者掉落 | 玄铁令（击杀后拾取） | `loot: ["liuxi:misc/xuantie-ling"]`，`on_died/2` 宣布 | 基本对齐 |
| 收摊/清理 | `stop_story/0` + `remove/0` | `Challenger.despawn/2` + `on_died/2` | 基本对齐 |

**结论**：ex 侧实现了「挑战者出现 → 玩家应战 → 战斗 → 击杀掉落」的核心闭环，但 **LPC 的「大宗师点评 → 玩家资格筛选 → 应战校验 → 超时处理 → 战斗中taunts」完整流程均缺失**。按 `AGENTS.md` §0.1，属 `REAL_GAP`，需建移植计划。

---

## 2. 逐项差异明细

### 2.1 缺失：大宗师点评阶段（`master_opinion/1~4`）

**LPC 原文（challenge.c:140-203）：**
- `n==1`：`NPC_D->query_ultra_master()` 获取大宗师名单，剔除空值
- `n<4`：随机选一位大宗师，`force_me("chat " + cob->query("opinion/msg")[n-1])` 点评挑战者
- `n==4`：调用 `find_respond` 筛选可应战玩家；无人响应时进入 `too_cheap` / `CHALLENGER_KILLED_BY_ULTRA` / `NO_USER_CAN_RESPOND` 分支；有人响应时向符合条件的玩家发送 `message("vision", ...)` 提示 `accept`

**ex 现状：** `Story.Challenge.step/2` 只有 6 行叙事 + 1 个 `{:action, ...}` 直接调用 `Challenger.spawn_random()`，没有大宗师点评的中间步骤。

**影响：** 玩家无法看到大宗师对挑战者的点评，缺乏 LPC 的叙事铺垫和氛围渲染。

---

### 2.2 缺失：玩家资格筛选（`find_respond/1`）

**LPC 原文（challenge.c:307-319）：**
```c
int find_respond(object ob)
{
    if (ob->query("combat_exp") > cob->query("combat_exp") * 3)
    {
        too_cheap++;
        return 0;
    }
    if (ob->query("combat_exp") < cob->query("combat_exp") / 2)
        return 0;
    return 1;
}
```
- 经验 > 3× 挑战者：标记 `too_cheap`，不符合资格
- 经验 < 1/2 × 挑战者：不符合资格
- 否则：符合

**ex 现状：** `Challenger.accept/2` 只检查 `state.challenger` 是否存在，不按经验区间筛选。任何在线玩家均可 `accept`。

**影响：** 过弱或过强的玩家都能应战，与 LPC 的经验区间限制不符。

---

### 2.3 缺失：应战校验（`cannot_accept/1`）

**LPC 原文（challenge.c:322-343）：**
1. 无挑战者 → "现在还没有挑战者！"
2. 已是应战者 → "你正在应战呢！"
3. 已被他人接下 → "这次挑战已经被 X 接下了。"
4. 未处于等待状态 → "你等会儿，在大宗师面前抢什么茬儿？"
5. 经验 > 3× 挑战者 → "挑战者的水平太低了，你要是出手实在是有失身份！"
6. 经验 < 1/2 × 挑战者 → "你的武功和挑战者相比差的太远，还是不要丢我们中国人的脸了！"

**ex 现状：** `Challenger.accept/2` 只有：
- 无挑战者 → `{:error, :no_challenger}`
- 其余 → 登记 `accepted_by`，广播

缺少：已应战/已被接下/未等待/太强/太弱 的拒绝条件和文案。

**影响：** 并发应战、不合适等级的玩家应战等场景未受限。

---

### 2.4 缺失：超时与无人应战处理（`continue_story` 状态机）

**LPC 原文（challenge.c:205-298）：**

| 状态 | 触发条件 | 行为 |
|------|----------|------|
| `CHALLENGER_IS_TOO_CHEAP` | 所有玩家都太强 | 连续 taunt 消息（`too_cheap_msg` 3 条），最后 `stop_story` |
| `CHALLENGER_KILLED_BY_ULTRA` | 无人应战 + 挑战者是日本 | 大宗师劈杀挑战者，传闻，`destruct(cob)` |
| `NO_USER_CAN_RESPOND` | 无人应战 + 非日本 | 传闻“没有对手”，挑战者离开 |
| `CHALLENGER_IS_FIGHTING` | 战斗中 | 随机 taunt（`fenco`/`menco` 按性别，`fenmsg`/`menmsg`），`random(3)` 概率静默 |

**ex 现状：** `Story.Challenge.step/2` 只有固定的 6 行叙事，无状态机，无超时处理，无 taunt。

**影响：** 挑战者长期无人应战时不会自动收摊，缺乏 LPC 的超时退出机制。

---

### 2.5 缺失：战斗中 taunt（`fenco`/`menco` 数组）

**LPC 原文（challenge.c:50-92）：**
- `fenco`：王语嫣、黄蓉、赵敏、苗若兰、袁紫衣、水笙、阿珂、岳灵珊、霍青桐、小龙女
- `fenmsg`：5 条女性 taunt（"快快快！$C！快快快！" 等）
- `menco`：胡斐、苗人凤、狄云、段誉、尹志平、韦小宝、令狐冲、陈家洛、杨过、石破天、张无忌、袁承志
- `menmsg`：5 条男性 taunt（"$N，不要怕，往上攻！" 等）

**ex 现状：** 无任何 taunt 机制。

**影响：** 战斗过程缺乏 LPC 的氛围渲染和人物互动。

---

### 2.6 差异：传闻频道

**LPC：** `CHANNEL_D->do_channel(this_object(), "rumor", ...)` —— 传闻频道  
**ex：** `Communication.announce("general", ...)` —— 一般频道

**影响：** 挑战相关传闻应出现在 "rumor" 频道而非 "general"，与其他剧情（如 `sanfenjian`）的 rumor 频道用法不一致。

---

### 2.7 差异：挑战者出现房间

**LPC：** `ob->move("/d/city/guangchang")` —— 固定中央广场  
**ex：** `Gift.random_player()` 找随机在线玩家所在房间，无人则回退 `liuxi:guangchang`

**影响：** ex 版挑战者出现位置随机，与 LPC 固定 `/d/city/guangchang` 不符。

---

### 2.8 差异：挑战者 NPC 生成方式

**LPC：** `NPC_D->create_challenger()` —— 通过 NPC 工厂创建，可配置 `nation`、`opinion/msg`、`challenge()` 等  
**ex：** `Challenger.build_character/4` 直接构造 `%Kalevala.Character{}`，硬编码属性（str 45, dex 45, combat_exp 200_000 等），无 `nation` 概念

**影响：** 无法区分 "日本鬼子" 等特殊挑战者，`CHALLENGER_KILLED_BY_ULTRA` 分支无法实现。

---

### 2.9 差异：战斗发起方式

**LPC：** `cob->competition_with(me)` —— LPC 原生竞赛/战斗机制  
**ex：** 走既有 `combat/start` → `combat/tick` 战斗引擎（由 `CombatEvent.die` 处理死亡）

**影响：** 战斗机制不同，但 ex 侧复用现有战斗引擎是合理的架构选择，不算缺口。

---

### 2.10 差异：挑战者 `remove/0` 清理

**LPC：** `remove/0` 向挑战者所在房间广播离开消息，`destruct(cob)`  
**ex：** `Challenger.on_died/2` 广播胜利消息并清空登记；`Challenger.despawn/2` 手工收摊

**影响：** 基本对齐，但 ex 缺少 LPC `remove/0` 中的离开场景广播。

---

## 3. 缺口分级

| 编号 | 缺口 | 严重度 | 建议处理 |
|------|------|--------|----------|
| G-1 | 大宗师点评阶段（`master_opinion`） | 中 | 新增 story 步骤，模拟 4 位大宗师依次点评 |
| G-2 | 玩家资格筛选（`find_respond`） | 高 | `Challenger.accept/2` 增加经验区间检查 |
| G-3 | 应战校验（`cannot_accept`） | 中 | `Challenger.accept/2` 增加 6 重拒绝条件 |
| G-4 | 超时/无人应战处理（`continue_story` 状态机） | 中 | 新增 `Story.Challenge` 状态机步骤 |
| G-5 | 战斗中 taunt（`fenco`/`menco`） | 低 | 在 `CHALLENGER_IS_FIGHTING` 等效步骤加入随机 taunt |
| G-6 | 传闻频道应为 "rumor" | 低 | `Challenger` 的 `announce/1` 改用 "rumor" 频道 |
| G-7 | 挑战者固定出现 `/d/city/guangchang` | 低 | `spawn_random` 回退或固定房间 |
| G-8 | 日本鬼子 / `nation` 概念 | 低 | 挑战者 NPC 增加 `nation` 字段 |

---

## 4. 建议移植计划

按 `AGENTS.md` §0.1 与 `docs/剧情守护进程移植计划.zh-CN.md` §5（S-05 只做复核不擅自改动），建议：

1. **建立独立 Task**（如 Task #1371）：`challenge.c` 全量移植缺口 G-1~G-8
2. **优先级**：G-2（资格筛选）→ G-3（应战校验）→ G-1（大宗师点评）→ G-4（超时处理）→ G-6（频道）→ G-5/G-7/G-8
3. **实施模式**：沿用 S-01~S-04 已落地模式：
   - `Story.Challenge.step/2` 增加 `{:action, ...}` 步骤
   - `Challenger` GenServer 增加 `find_respond/2`、`cannot_accept/2`、`too_cheap` 标记
   - 传闻频道改为 "rumor"
   - 测试注入随机源以利 `!random` / `random` 可测试
4. **验证**：新增 `test/kantele/world/story_challenger_gap_test.exs`（或扩展现有 `story_challenger_test.exs`）

---

## 5. 与现有测试的关系

现有 `test/kantele/world/story_challenger_test.exs`（9 项）：
- spawn / 房间过滤 / 房间不存在 / accept 登记 / on_died 命中 / on_died 不命中 / despawn

这些测试覆盖的是 ex 现有功能，与上述缺口 G-1~G-8 无直接重叠。新增缺口的测试应另建或追加到该文件。

---

**下一步**：等待用户审阅本报告，确认后按 `AGENTS.md` §0.4 登记到 `docs/待全量回归清单.zh-CN.md`，并建立 Task #1371 逐项实施。
