# fight 玩家对玩家双向确认机制 LPC → EX 移植计划

> 状态：**已落地**（2026-11-XX）。所有 5 项缺口均已实现并通过定向测试。
> LPC `fight.c` + `user.c` 中，玩家对玩家的挑战需要**双向确认**：挑战者发起 fight 后，被挑战者必须也对挑战者下一次 fight 指令，战斗才会开始。EX 端目前 fight 挑战是原子完成的（同一次 dispatch 中完成广播 + 接受决策），缺乏跨命令周期的双向确认。

**项目**：wuxia_mud_ex（LPC → Kantele/Elixir）  
**分支**：`origin/kalevala`  
**LPC 源**：
- `/c/files/git/mud/cmds/std/fight.c`（76 行，挑战发起方）
- `/c/files/git/mud/clone/user/user.c`（L635-647，`accept_fight`，玩家对象的接受逻辑）

**EX 相关文件**：
- `lib/kantele/world/room.ex`（`combat/attack` 事件分发，需插入双向确认逻辑）
- `lib/kantele/character.ex`（`PlayerMeta.temp` 已有，支持 `get_temp/put_temp`，对应 LPC `query_temp/set_temp`）

**原则**：LPC `fight.c` + `user.c` 完整建模，零信息丢失；`mix compile` 必过；定向测试必跑；commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。

---

## 1. LPC 双向确认机制详解

### 1.1 fight.c（挑战发起方，`me` 对 `obj`）

```c
if (obj->query("can_speak"))
{
    message_vision("\n$N对著$n说道：...领教…的高招！\n\n", me, obj);

    if (objectp(old_target = me->query_temp("pending/fight")))
        tell_object(old_target, YEL + me->name() + "取消了和你比试的念头。\n" NOR);
    me->set_temp("pending/fight", obj);  // 记录：me 正在挑战 obj

    notify_fail("看起来" + obj->name() + "并不想跟你较量。\n");
    switch (obj->accept_fight(me))  // 调用目标的 accept_fight
    {
    case 0:
        return userp(obj);  // 目标拒绝
    case -1:
        return 1;
    default:
    }

    me->fight_ob(obj);
    obj->fight_ob(me);  // 仅 accept_fight 返回非 0 时才到这里
}
```

### 1.2 user.c accept_fight（玩家对象，`this_object()` 是被挑战方）

```c
int accept_fight(object ob)
{
    if (query_temp("pending/fight") == ob)
        return 1;  // 被挑战方之前已经对挑战者下过 fight，双向确认 → 接受

    tell_object(this_object(), YEL "如果你愿意和对方进行比试，请你也对" +
                               ob->name() + "(" + (string)ob->query("id") + ")" +
                               "下一次 fight 指令。\n" NOR);

    tell_object(ob, YEL "由于对方是由玩家控制的人物，你必须等对方同意才" +
                       "能进行比试。\n" NOR);

    return 0;  // 第一次挑战，拒绝
}
```

### 1.3 完整双向确认流程

| 步骤 | A 玩家操作 | B 玩家收到/状态 | 结果 |
|------|-----------|----------------|------|
| 1 | `fight B` | B 收到："如果你愿意和对方进行比试，请你也对 A 下一次 fight 指令。" | ❌ 不开战，A 收到"必须等对方同意" |
| 2 | B 执行 `fight A` | B.temp["pending/fight"] = A | |
| 3 | | A.accept_fight(B) 检查 A.temp["pending/fight"] == B？是 → 返回 1 | ✅ 双向确认，双方入战 |

**关键点**：
- `set_temp("pending/fight")` 设置在 **挑战者** 身上（A.temp["pending/fight"] = B）
- `accept_fight` 检查在 **被挑战者** 身上（B.temp["pending/fight"] == A？）
- 只有双方都对对方下过 `fight`，`accept_fight` 才返回 1，战斗才开始
- `can_speak=false` 的目标不走此流程，直接 kill_ob

### 1.4 与 NPC 的对比

| 挑战方 → 目标方 | 走哪个 accept_fight | 行为 |
|---------------|-------------------|------|
| 玩家 → 玩家 | `user.c` | 必须双向确认 |
| 玩家 → NPC | `npc.c` | 基于态度 + 气血内力门槛（EX 已实现） |
| NPC → 玩家 | `user.c` | 同上，必须玩家双向确认 |
| NPC → NPC | `npc.c` | 基于态度 + 气血内力门槛（EX 已实现） |

---

## 2. EX 端差距分析

| 缺口 | LPC 源 | EX 现状 | 优先级 |
|------|--------|---------|--------|
| pending/fight 状态字段 | `me->set_temp("pending/fight", obj)` | EX `PlayerMeta.temp` / `NonPlayerMeta.temp` 已有，可直接用 | 高 |
| 玩家对玩家双向确认 | `user.c accept_fight`：检查 `query_temp("pending/fight") == ob` | EX 没有，fight 挑战原子完成，无跨命令周期确认 | 高 |
| 旧 pending 取消通知 | `tell_object(old_target, "...取消了和你比试的念头。")` | EX 没有 | 中 |
| 玩家对玩家拒绝提示 | `tell_object(ob, "...必须等对方同意...")` | EX 没有 | 高 |
| 被挑战方提示 | `tell_object(this_object(), "...请你也对...下一次 fight...")` | EX 没有 | 高 |

---

## 3. Elixir 建模模式

### 3.1 状态存储

在 `character.meta.temp["pending/fight"]` 存储字符串 id（挑战目标的 character id），会话态，不落盘。

- `PlayerMeta` 已有 `temp: %{}`，支持 `PlayerMeta.get_temp/2` / `put_temp/3`
- `NonPlayerMeta` 已有 `temp: %{}`（行405），支持通用 map 访问

### 3.2 双向确认逻辑（room.ex dispatch/3，fight 类型）

在挑战广播之后、attitude_decision 之前插入：

```elixir
# 仅当目标是玩家时才需要双向确认；NPC 走 EngageRule + Attitude 决策（已有）
if type == "fight" and not is_nil(target) and fight_is_player?(target) do
  case fight_mutual_confirm?(target, attacker) do
    {:confirmed, ctx} -> ctx  # 双向确认通过，继续进入 engage
    {:pending, ctx} -> ctx    # 还未确认，已设置 pending 并提示，不开战（返回 halt）
  end
end
```

`fight_mutual_confirm?/2`：
1. 检查 `target.meta.temp["pending/fight"] == attacker.id`
   - 是 → `{:confirmed, ctx}`（双向确认通过）
   - 否 → 进入下一步
2. 设置 `attacker.meta.temp["pending/fight"] = target.id`（替换旧的）
3. 如 attacker 之前有 pending/fight 目标 old_id，向 old_id 发送取消通知
4. 向 attacker 发送："由于对方是由玩家控制的人物，你必须等对方同意才能进行比试。"
5. 向 target 发送："如果你愿意和对方进行比试，请你也对 {attacker.name} 下一次 fight 指令。"
6. 返回 `{:pending, ctx}`（不开战）

### 3.3 如何判断玩家 vs NPC

- `match?(%Kantele.Character.PlayerMeta{}, target.meta)` → 玩家
- `match?(%Kantele.Character.NonPlayerMeta{}, target.meta)` → NPC

### 3.4 can_speak=false 分支（不变）

不会说话的目标直接 kill 语义开战，不走双向确认，与 LPC 一致。

---

## 4. 待迁移项清单

| # | 缺口 | LPC 源位置 | EX 需改动 | 优先级 | 状态 |
|---|------|-----------|----------|--------|------|
| 1 | pending/fight 状态字段 | `user.c` / `fight.c` | 存于 `context.data["pending/fight"]`，会话态 | 高 | ✅ |
| 2 | 玩家对玩家双向确认检查 | `user.c accept_fight` | `room.ex` 插入 `fight_player_confirm/4` | 高 | ✅ |
| 3 | 旧 pending 取消通知 | `fight.c` L39-40 | `room.ex` 设置 pending 前通知旧目标 | 中 | ✅ |
| 4 | 玩家对玩家拒绝提示（挑战者视角） | `user.c` L644 | `room.ex` 向 attacker 渲染提示 | 高 | ✅ |
| 5 | 被挑战方提示（目标视角） | `user.c` L640-642 | `room.ex` 向 target 渲染提示 | 高 | ✅ |

---

## 5. 验收标准

- [x] `mix compile` 零错误
- [x] `mix format --check-formatted` 通过修改文件
- [x] 新增 `test/kantele/world/fight_player_confirm_test.exs` 覆盖：
  - [x] 玩家 A 对 玩家 B 第一次 fight → 拒绝，提示等待同意，不开战
  - [x] 玩家 B 对 玩家 A 第二次 fight（双向确认） → 接受，双方入战（combat/start ×2）
  - [x] 旧 pending 取消通知（A 先挑战 B，再挑战 C → B 收到取消通知）
  - [x] 玩家对 NPC fight → 走现有 EngageRule/Attitude 决策（不受双向确认影响）
  - [x] can_speak=false 目标 → 直接 kill 语义（不受双向确认影响）
- [x] 定向测试全部绿，0 新增失败（18 tests total: 5 new + 8 fight_challenge + 5 fight_command）
- [ ] `character_metadata_backup.sql` 随提交一并提供（由用户确认后 commit/push）