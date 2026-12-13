# tell/whisper 私聊机制 LPC → EX 移植计划

> 状态：**立项，尚未落地**。按项目铁律「LPC 有而 ex 没有 ⇒ 报告 + Task + 计划」登记并完成。
> LPC `cmds/std/tell.c`（跨房间私聊）、`cmds/std/whisper.c`（同房间耳语）配套 `cmds/std/reply.c`（回复上次密语）。
> EX 端已有事件骨架（tell_command/whisper_command/reply_command + TellEvent/WhisperEvent + 两个 View），但缺失绝大部分 LPC 保护机制与细节文案，不符合 ex ≥ LPC 原则。

**项目**：wuxia_mud_ex（LPC → Kantele/Elixir）  
**分支**：`origin/kalevala`  
**LPC 源**：
- `/c/files/git/mud/cmds/std/tell.c`（237 行，跨房间私聊，含 notice_user 阻塞队列 + remote_tell/7 跨 MUD 入口）
- `/c/files/git/mud/cmds/std/whisper.c`（67 行，同房间耳语，含 NPC relay_whisper）
- `/c/files/git/mud/cmds/std/reply.c`（85 行，回复上次密语，配套 tell）

**EX 相关文件**：
- `lib/kantele/character/commands/tell_command.ex`（命令入口，发送 `tell/send` 事件，14 行）
- `lib/kantele/character/commands/whisper_command.ex`（命令入口，发送 `whisper/send` 事件，14 行）
- `lib/kantele/character/commands/reply_command.ex`（命令入口，读 `meta.reply_to`，发送 `tell/send` 事件，27 行）
- `lib/kantele/character/events/tell_event.ex`（`tell/send` 事件分发，publish_message("characters:<id>")，置 meta.reply_to）
- `lib/kantele/character/events/whisper_event.ex`（`whisper/send` 事件分发，publish_message("rooms:<id>")，interested? 过滤）
- `lib/kantele/character/views/tell_view.ex`（echo/listen/character-not-found，英文文案）
- `lib/kantele/character/views/whisper_view.ex`（echo/listen/obscured/character-not-found，英文文案）

**原则**：LPC tell.c/whisper.c/reply.c 完整建模，零信息丢失；`mix compile` 必过；定向测试必跑；commit/push 需用户明确授权，且带 `character_metadata_backup.sql`。

---

## 1. LPC 私聊机制详解

### 1.1 tell.c（跨房间私聊，`tell <某人> <讯息>`）

| 步骤 | LPC 代码/位置 | 含义 | EX 现状 |
|------|-------------|------|---------|
| 1 | `sscanf(arg, "%s %s", target, msg)`，无参 → help | 解析目标与消息 | ✅ 命令入口已有（params["name"]/params["text"]） |
| 2 | `target@mud` → `GTELL->send_gtell` | 跨 MUD 网路讯息 | ❌ 缺失（ex 暂无 intermud 层） |
| 3 | `find_player(target)` + `me->visible(obj)` | 全服查找在线玩家 | ⚠️ 无在线/可见/存活校验 |
| 4 | `MESSAGE_D->send_msg_to(me, target, msg)` | 离线回落 | ❌ 缺失 |
| 5 | `obj->query("env/no_tell")` 黑名单（“all”/包含发送者ID），巫师豁免 | 骚扰过滤 | ❌ 缺失 |
| 6 | `obj->query("env/can_tell")` 白名单 | 白名单豁免 | ❌ 缺失 |
| 7 | `!interactive(obj) || obj->is_net_dead()` | 在线状态校验 | ❌ 缺失 |
| 8 | `!living(obj)` | 存活校验 | ❌ 缺失 |
| 9 | `me->ban_say(1)` | 禁言拦截 | ❌ 缺失 |
| 10 | `obj == me` → `$N喃喃自语。` | 自我 tell | ❌ 缺失 |
| 11 | `notice_user()` 投递，`obj->set_temp("reply", my_id)` | 私发 + 设 reply 链 | ⚠️ ex TellEvent 已置 `meta.reply_to`，但无阻塞队列 |
| 12 | `env/jam_talk` → `tell_list` 阻塞队列（单人≤12条、累计≤32K、write_prompt） | 阻塞式交谈 | ❌ 缺失 |
| 13 | `query_idle(obj) >= 120` → “猪圈中发呆 N 分钟” | Idle 提示 | ❌ 缺失 |
| 14 | 文案：HIG 绿色 `$N告诉你：$msg` / `你告诉$N($id)：$msg` | 中文文案 | ❌ ex TellView 是英文（"X tells you"） |

`notice_user()` 完整逻辑：阻塞队列合并同一对话方历史、超限拒绝、未阻塞时直接 `tell_object`。

`remote_tell/7`：intermud 反向入口，处理来自其他 MUD 的 tell，同样做 `no_tell`/`can_tell` 检查。

### 1.2 whisper.c（同房间耳语，`whisper <某人> <讯息>`）

| 步骤 | LPC 代码/位置 | 含义 | EX 现状 |
|------|-------------|------|---------|
| 1 | `present(dest, env)` + `ob->is_character()` | 同房查找，必须是生物 | ⚠️ ex 无此校验（靠事件过滤） |
| 2 | `ob == me` → “你无法将嘴凑到自己的耳朵旁说话。” | 自我拦截 | ❌ 缺失 |
| 3 | `me->ban_say(1)` | 禁言拦截 | ❌ 缺失 |
| 4 | `env->query("no_say")` | 房间禁语（字符串则直接显示） | ❌ 缺失 |
| 5 | `me->query("doing") == "scheme"` → `jing < 100` 拒绝，扣 50 jing | scheme 扣精 | ❌ 缺失 |
| 6 | 发送者回显：WHT “你在$N的耳边悄声说道：$msg” | 回显 | ❌ ex 文案英文 |
| 7 | 旁观：`tell_room(env, "$N在$M耳边小声地说了些话。", ({me, ob}))` | 旁观者只知耳语，看不见内容 | ⚠️ ex 用整房广播 + interested? 过滤，语义不同 |
| 8 | 接收者：玩家 `tell_object`（内容可见）；NPC `ob->relay_whisper(me, msg)` | NPC 可接应 | ❌ ex 无 NPC relay_whisper |

### 1.3 reply.c（回复上次密语，配套 tell）

- `reply <讯息>` 回复 `query_temp("reply")` 记录的上一位 tell 发送者。
- 跨 MUD 回复：`target@mud` + GTELL DNS。
- 同样做 `no_tell`/`can_tell`、`net_dead`、`jam_talk` 检查。
- ex 已有 `reply_command.ex`（读 `meta.reply_to`），但未与 tell 的 `no_tell`/`jam_talk` 联动。

---

## 2. EX 端差距分析

| # | 缺口 | LPC 源位置 | EX 需改动 | 优先级 |
|---|------|-----------|----------|--------|
| 1 | **tell 骚扰过滤**：`no_tell` 黑名单 + `can_tell` 白名单（巫师豁免） | tell.c L44-52 | tell_command/tell_event 新增 `no_tell`/`can_tell` 环境变量检查 | 高 |
| 2 | **tell 禁言**：`ban_say(1)` 拦截 | tell.c L60-61 | tell_command 新增 ban_say 守卫 | 高 |
| 3 | **tell 自我拦截**：`obj == me` → “喃喃自语” | tell.c L63-67 | tell_command 新增自我检查 | 高 |
| 4 | **tell 在线/存活校验**：`interactive`、`net_dead`、`living` | tell.c L54-58 | tell_event 查找目标时做在线/存活校验 | 高 |
| 5 | **tell Idle 提示**：空闲≥120秒提示“猪圈中发呆” | tell.c L80-83 | tell_event 新增 idle 查询与提示 | 中 |
| 6 | **tell 阻塞队列**：`jam_talk` + `tell_list`（12条/32K、write_prompt） | tell.c L147-224 | tell_event 新增 `jam_talk` 阻塞逻辑（session 态） | 中 |
| 7 | **tell 离线回落**：`MESSAGE_D->send_msg_to` | tell.c L39-40 | tell_command 新增离线消息回落（如 ex 有离线信箱） | 中 |
| 8 | **tell 跨 MUD**：`@mud` → GTELL | tell.c L27-34 | 如 ex 后续引入 intermud 层则补设 | 低 |
| 9 | **tell 中文文案**：echo/listen/character-not-found | tell.c L69-78 | tell_view 本地化中文（”告诉你”/”对…说”） | 高 |
| 10 | **whisper 自我拦截**：`ob == me` | whisper.c L23-24 | whisper_command 新增自我检查 | 高 |
| 11 | **whisper 禁言**：`ban_say(1)` | whisper.c L26-27 | whisper_command 新增 ban_say 守卫 | 高 |
| 12 | **whisper 房间禁语**：`no_say` | whisper.c L29-39 | whisper_command 新增 no_say 校验 | 高 |
| 13 | **whisper scheme 扣精**：jing ≥100，扣 50 | whisper.c L41-46 | whisper_command 新增 scheme 消耗 | 中 |
| 14 | **whisper NPC 接应**：`relay_whisper` | whisper.c L51-52 | whisper_event 新增 NPC 回调入口 | 中 |
| 15 | **whisper 广播语义**：LPC `tell_room` 排除发送者+接收者；ex 整房广播 + interested? 过滤 | whisper.c L50 | whisper_event 调整为排除式广播，或保留并文档化差异 | 中 |
| 16 | **whisper 中文文案**：回显/旁观/接收 | whisper.c L48-55 | whisper_view 本地化中文 | 高 |
| 17 | **reply 联动**：tell 的 `no_tell`/`jam_talk` 对 reply 生效 | reply.c | reply_command 新增守卫 | 中 |

---

## 3. Elixir 建模模式（拟定）

### 3.1 tell 私聊（跨房间）

```
tell_command.run/2
  → 解析 name/text
  → 守卫：ban_say / 自我 / 在线存活 / no_tell-can_tell / jam_talk 队列 / idle 提示
  → event("tell/send", %{name, text})
  → TellEvent.broadcast/2：
      目标存在 → put_meta(:reply_to, 目标名)，publish_message("characters:<target_id>")，render listen（目标）+ echo（发送者）
      目标不存在 → render character-not-found（中文）
  → TellView 本地化中文
```

`meta.reply_to` 由 TellEvent 设置，供 `reply` 命令使用（已有，无需改动）。

### 3.2 whisper 耳语（同房间）

```
whisper_command.run/2
  → 守卫：ban_say / 自我 / no_say / scheme 扣精
  → event("whisper/send", %{name, text})
  → WhisperEvent.broadcast/2：
      publish_message("rooms:<room_id>", type: "whisper", meta: %{for: target})
      旁观者按 interested? / id 比较区分 echo / listen / obscured
  → WhisperView 本地化中文
```

NPC `relay_whisper`：WhisperEvent 收到 NPC 目标时，调用 NPC 的回调入口（如 ex 有对应 NPC 行为模块）。

### 3.3 状态存储

- `no_tell`/`can_tell`：存于角色 `meta.env`（会话态或持久，由 loader 决定），对应 LPC `query("env/no_tell")`。
- `jam_talk`/`tell_list`：存于 `meta.temp`（会话态，不落盘），对应 LPC `set_temp("jam_talk")` / `query_temp("tell_list")`。
- `reply_to`：已存于 `meta.reply_to`（TellEvent 已设置）。

---

## 4. 待迁移项清单（立项，待实现）

| # | 缺口 | LPC 源位置 | EX 需改动 | 优先级 | 状态 |
|---|------|-----------|----------|--------|------|
| 1 | tell 骚扰过滤（no_tell/can_tell 黑白名单，巫师豁免） | tell.c L44-52 | tell_command/tell_event | 高 | ✅ tell_command.ex can_tell?/2 |
| 2 | tell 禁言（ban_say） | tell.c L60-61 | tell_command | 高 | ✅ tell_command.ex ban_say?/1 |
| 3 | tell 自我拦截（喃喃自语） | tell.c L63-67 | tell_command | 高 | ✅ tell_command.ex target.id == character.id |
| 4 | tell 在线/存活校验（interactive/net_dead/living） | tell.c L54-58 | tell_command | 高 | ✅ tell_command.ex net_dead?/1 + living?/1（net_dead：pid 不存活；living：combat.dead） |
| 5 | tell 中文文案（echo/listen/character-not-found） | tell.c L69-78 | tell_view | 高 | ✅ tell_view.ex 已本地化中文 |
| 6 | whisper 自我拦截 | whisper.c L23-24 | whisper_command | 高 | ✅ whisper_command.ex target.id == character.id |
| 7 | whisper 禁言（ban_say） | whisper.c L26-27 | whisper_command | 高 | ✅ whisper_command.ex ban_say?/1 |
| 8 | whisper 房间禁语（no_say） | whisper.c L29-39 | whisper_command | 高 | ✅ whisper_command.ex say_allowed?/1 |
| 9 | whisper 中文文案（回显/旁观/接收） | whisper.c L48-55 | whisper_view | 高 | ✅ whisper_view.ex 已本地化中文 |
| 10 | tell Idle 提示（空闲≥120秒，猪圈） | tell.c L80-83 | tell_event | 中 | ✅ tell_event.ex maybe_idle_tip/2 |
| 11 | tell 阻塞队列（jam_talk + tell_list，12条/32K） | tell.c L147-224 | tell_event | 中 | ✅ tell_event.ex check_jam_talk/3 |
| 12 | tell 离线回落（MESSAGE_D->send_msg_to 等价） | tell.c L39-40 | tell_command | 中 | ❌ 永不做（已记入 `docs/lpc-ex-已决定差异-永久不做清单.zh-CN.md`） |
| 13 | whisper scheme 扣精（jing ≥100，扣 50） | whisper.c L41-46 | whisper_command | 中 | ❌ 永不做（已记入 `docs/lpc-ex-已决定差异-永久不做清单.zh-CN.md`） |
| 14 | whisper NPC 接应（relay_whisper） | whisper.c L51-52 | whisper_event | 中 | ✅ 已落地（whisper_event.ex maybe_relay_whisper/4 + relay_whisper_response/3，未登记 NPC 返回 nil） |
| 15 | whisper 广播语义（tell_room 排除 vs 整房+interested?） | whisper.c L50 | whisper_event | 中 | ✅ 已落地（整房广播 + id 比较分流，等价于 LPC tell_room 排除发送者+接收者；见 whisper_event.ex 代码注释） |
| 16 | reply 与 tell no_tell/jam_talk 联动 | reply.c | reply_command | 中 | ✅ reply_command.ex jam_talk_ok?/3，no_tell/can_tell 复用 tell_command 的 can_tell?/2 |
| 17 | tell 跨 MUD（@mud / GTELL） | tell.c L27-34, L88-137 | ❌ 永不实现（已记入 `docs/lpc-ex-已决定差异-永久不做清单.zh-CN.md`） | 低 | ❌ 永不做 |

---

## 5. 验收标准

- [ ] `mix compile` 零错误
- [ ] `mix format --check_formatted` 通过修改文件
- [ ] 新增测试文件 `test/kantele/character/tell_whisper_test.exs` 覆盖：
  - [ ] tell 正常私聊（发送者 echo + 目标 listen，中文文案）
  - [ ] tell 目标不存在 → character-not-found（中文）
  - [ ] tell 禁言（ban_say）→ 拒绝
  - [ ] tell 自我 → “喃喃自语”
  - [ ] tell 骚扰过滤（no_tell 黑名单）→ “不想听你罗嗦”
  - [ ] tell 骚扰过滤（can_tell 白名单豁免）→ 送达
  - [ ] tell 在线/存活校验（net_dead / 不可 living）→ 提示
  - [ ] tell 设置 reply_to，后续 reply 命令可回复
  - [ ] whisper 正常耳语（发送者 echo + 目标 listen + 旁观者 obscured，中文）
  - [ ] whisper 自我 → 拒绝
  - [ ] whisper 禁言（ban_say）→ 拒绝
  - [ ] whisper 房间禁语（no_say）→ 提示
  - [ ] whisper scheme 扣精（jing 不足 → 拒绝，足够 → 扣 50）
  - [ ] whisper NPC 目标 → 调用 relay_whisper 入口
  - [ ] reply 无上次密语 → “你要回复谁呢？”
  - [ ] reply 有上次密语 → 发送 tell 给对方
- [ ] 定向测试全部绿，0 新增失败
- [ ] `character_metadata_backup.sql` 随提交一并提供（由用户确认后 commit/push）

---

## 6. 关键代码位置（拟改）

- `lib/kantele/character/commands/tell_command.ex`：新增守卫（ban_say/自我/在线存活/no_tell-can_tell/jam_talk/idle）
- `lib/kantele/character/commands/whisper_command.ex`：新增守卫（ban_say/自我/no_say/scheme 扣精）
- `lib/kantele/character/commands/reply_command.ex`：新增 no_tell/jam_talk 守卫
- `lib/kantele/character/events/tell_event.ex`：新增 jam_talk 阻塞队列、idle 提示、离线回落
- `lib/kantele/character/events/whisper_event.ex`：新增 NPC relay_whisper 入口、调整广播语义
- `lib/kantele/character/views/tell_view.ex`：本地化中文文案
- `lib/kantele/character/views/whisper_view.ex`：本地化中文文案
- `test/kantele/character/tell_whisper_test.exs`（新增）：覆盖上述验收项
