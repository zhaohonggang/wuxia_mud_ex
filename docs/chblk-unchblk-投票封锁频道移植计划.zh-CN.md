# chblk / unchblk 投票封锁频道子系统移植计划（#1865）

> LPC 权威源：`C:\files\git\mud`
> EX 落点：`C:\files\git\wuxia_mud_ex`
> 状态：**已落地，待定向测试最终确认**（2026-12-13）

## 一、为什么这是真缺口

审计 §9.2 原判「chblk/unchblk 属非缺口」（理由：EX 已有 `VoteCommand`），
逐行核对后推翻：

| 事实 | LPC | EX 原状 |
|---|---|---|
| 动议状态 | 挂在**被投票者**：`vote/count`/`reason`/`juror/user\|ip` | 挂在 daemon 的 `votes` 列表，与被投票者无关 |
| `Vote.tally/1` | 通过时落地 `chblk_on`/删 `chblk_on` | 只翻 `status`，全库仅测试调用 |
| `chblk_on` | `channeld.c:302` 封**所有频道动词** | 完全未建模，频道发布无门 |
| 巫师直令 | `cmds/wiz/{chblk,unchblk}.c`，可作用离线玩家 | 缺失 |
| `query_info()` | 「频道已经被 X 关闭。」/「频道被关闭中。」 | 无展示 |
| `vote_clear` | 到期取消投票并提示 | 条件与 daemon 都未注册 |

## 二、LPC 语义清单（逐条）

### 2.1 `cmds/std/vote.c`
1. `age < 18 && !wizardp(me)` → 「民主不是儿戏！小孩子一边玩去！\n」
2. `vote/deprived` 是**时间戳**：`time() - ts >= 86400` 则惰性删除，否则
   「你想起当初玩弄民主、被剥夺投票权的事，追悔莫及。\n」
3. `sscanf(arg,"%s %s") != 2` → 「这神圣的一票，要想清楚了才能投。\n」
4. `find_player(victim_name)` 失败则**交换两个词**再查；仍失败
   「你要投谁的票？\n」
5. 巫师目标 → 「你要投巫师的票？\n」；act 文件不存在 → 「你要投票干什么？\n」
6. act 返回 ≤0 时 `vote/abuse + 1`；`> 50`（第 51 次）写 `vote/deprived`
   并删 abuse，提示「你因为胡乱投票，投票权被暂时剥夺24小时！\n」
7. `valid_voters()`：在线、有环境、未成年非巫师跳过、剥夺者跳过。

### 2.2 `cmds/std/vote/chblk.c`
- 自投 → abuse +1 +「你不是开玩笑吧？当心被剥夺表决权！\n」
- 已有别的动议 → 「要把当前的表决完成以后才可以提新的动议。\n」
- 已封锁 → 「X的频道已经是关闭的了。\n」
- 门槛 `vv = valid/2`；`vv<3→3`；`vv>10→10`；`mud_age<86400→3`
- IP 同票拒绝 / id 重复则 abuse +1
- 未达门槛广播「【人民公决】X投票关闭Y的交谈频道，还差N票。\n」+
  `apply_condition("vote_clear", 10)`
- 达标广播「…Y的交谈频道被关闭了！\n」+ `set("chblk_on",1)`
  （**不写 `chblk_by`**）

### 2.3 `cmds/std/vote/unchblk.c`
- **无自投禁令**：`v_name = "自己"`，且不计 abuse
- 未封锁 → 「X的频道已经是打开的了。\n」
- 门槛 `vv = valid/2`；`vv<3→3`；`vv>10→15`；**无** `mud_age` 特例
- 达标只 `delete("chblk_on")`，**不删 `chblk_by`**

### 2.4 `cmds/wiz/{chblk,unchblk}.c`
- `(wizard)` 权限门；`global_find_player()` 可作用**离线**玩家
- chblk 写 `chblk_on=1` + `chblk_by=geteuid(me)`；unchblk 两个属性都删
- 双向提示：「你关闭了X的频道。\n」/「Y关闭了你的频道。\n」

### 2.5 消费点
- `channeld.c:302`：`chblk_on` 封每个频道动词，`waidi` 同样被封。
- `clone/user/user.c::query_info()`：有 `chblk_by` 写名字，否则「频道被关闭中。」
- `kungfu/condition/vote_clear.c`：`dispel()` 恒 0；到期删
  `vote/reason`/`juror`/`count` 并提示「因为响应的人不多，对你的投票取消了。」
- `kungfu/condition/vote_suspension.c`：**全库无调用点**，LPC 实际剥夺靠时间戳。

## 三、EX 落地映射

| LPC | EX |
|---|---|
| `vote/*` 属性 | `meta.env` 的 atom 键（`:vote_abuse`/`:vote_deprived`/`:chblk_on`/`:chblk_by`） |
| 被投票者状态 | `Kantele.Character.Vote` daemon，`motions` 以**角色名**为键 |
| 门槛与门控 | `Kantele.Character.VoteRules`（纯函数，可注入角色列表测试） |
| 命令 | `Kantele.Character.VoteCommand` |
| 跨角色副作用 | `Kantele.Character.VoteEvent`（`vote/block` / `vote/unblock` / `vote/expired`） |
| 条件 | `Kantele.Character.VoteClear` + `ConditionRegistry` 注册 |
| 广播 | `Kantele.Communication.announce("general", …)` |
| 频道门 | `ChannelCommand.general/2`、`WaidiCommand.waidi/2` |
| 巫师直令 | `ChblkCommand` / `UnchblkCommand` / `ChblkTarget`（在线 `:sys.get_state/1`，离线 `Records.load/1`） |
| 展示 | `InfoCommand` / `InfoView` 的 `channel_status` 条件行 |

## 四、有意差异（不可移植）

1. **IP 去重**：EX 无 IP 访问器，只保留角色名维度「一人一票」。
2. **`apply/name` 掩码**：EX 不建模；LPC `name()`/`name(1)` 的差异在 EX 消失。
3. **条件时长**：LPC 10 心跳 × 5–14s ≈ 95s；EX 1s tick → 95 跳。
4. **公告颜色**：LPC `HIG/NOR` 绿字；EX 公告模板黄字，正文原样。
5. **`vote_suspension`**：LPC 死代码，不移植。
6. **身份键**：EX `character.id` 每次登录随机，juror 用稳定角色名。

## 五、验证

- 编译：`mix compile --no-start` ✅（无新增 error）
- 定向测试：`test/kantele/character/vote_command_test.exs` **33 tests / 0 failures**；
  连同 `channel_command_test.exs` / `channel_event_test.exs` / `info_command_test.exs` /
  `commands_command_test.exs` / `condition_event_outbox_test.exs` 共 **46 tests / 0 failures**
- 未运行全量回归（`AGENTS.md §0.4`：由用户决定）
