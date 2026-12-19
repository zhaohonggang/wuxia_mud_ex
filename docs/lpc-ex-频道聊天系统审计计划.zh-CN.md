# LPC → EX 频道/聊天系统审计计划 (P14)

> 审计原则：逐个角度对照 LPC 源码与 EX 实现，发现「LPC 有、EX 没有」的缺口，立即建立移植计划，不得简化、不得沉默。

## 1. 审计范围

| 维度 | LPC 来源 | EX 来源 |
|------|---------|---------|
| 频道表定义 | `adm/daemons/channeld.c` `channels` 映射（15 频道） | `lib/kantele/character/channels.ex` `channel_map/0`（17 频道：LPC 15 + league + general） |
| 频道发言守卫序 | `channeld.c` `do_channel/4`（230-576 行） | `lib/kantele/character/commands/channel_command.ex` `do_channel/4` |
| 频道开关 | `cmds/wiz/chblk.c`, `cmds/wiz/unchblk.c` | `lib/kantele/character/commands/chblk_command.ex`, `unchblk_command.ex` |
| 对话/私聊命令 | `cmds/chat/say.c`, `tell.c`, `reply.c`, `emote.c`, `femote.c`, `semote.c`, `tune.c` | `lib/kantele/character/commands/say_command.ex`, `tell_command.ex`, `reply_command.ex`, `emote_command.ex`, `femote_command.ex`, `semote_command.ex`, `tune_command.ex` |
| NPC 闲聊 | `chat_chance`（NPC 心跳） | `lib/kantele/character/actions/chat_action.ex`, `lib/kantele/brain/conditions/chat_chance.ex` |
| 战斗闲聊 | `inherit/char/npc.c#chat` `chat_msg_combat` | `lib/kantele/character/combat_chat.ex` |
| 房间频道发布准入 | `feature/message.c` 通道子类检查 | `lib/kantele/world/room_channel.ex` `publish_request/4` |
| 投递过滤 | `channeld.c` `filter_listener/3` | `lib/kantele/character/channel_event.ex` `delivered?/2` |
| 跨服/QQ/日志 | `do_remote_channel/4`, `qq_d->send`, `channel_log/3`, `remove_addresses/2` | 无 EX 对应基础设施（后续项） |

## 2. 核对矩阵（LPC → EX）

| # | LPC 功能点 | channeld.c 行 | EX 对应位置 | 状态 | 备注 |
|---|-----------|-------------|------------|------|------|
| 1 | 频道表：sys/wiz/debug/inter/chat/ic/bill/ultra/shout/rumor/sing/party/family/rultra/waidi | 31-164 | `channels.ex` `channel_map` | ✅ 对齐 | EX 额外 general（兼容频道，保留） |
| 2 | 频道未注册 → return 0 | 253-254 | `do_channel` `is_nil(spec)` 分支 | ✅ 对齐 | 路由层仅注册表内 verb |
| 3 | is_chatter() → 拒绝 | 256-257 | `chatter?/1` 恒假 | ✅ 对齐 | EX 无 chatter 克隆对象 |
| 4 | 未注册玩家 → 「你必须在注册以后...」 | 260-263 | `registered?/1` | ✅ 对齐 | 巫师豁免 |
| 5 | ic 年龄 < 18 → 拒绝 | 269-271 | `ic_age_reject/2` | ✅ 对齐 | 巫师豁免 |
| 6 | rumor 年龄 < 30 → 拒绝 | 273-275 | `rumor_age_reject/2` | ✅ 对齐 | 巫师豁免 |
| 7 | 空 arg → "..." | 279-280 | `normalize_arg/1` | ✅ 对齐 | shout 空 arg 见 #12 |
| 8 | ultrap + chat → 自动升格 ultra | 282-286 | `step_empty_arg` ultra 分支 | ✅ 对齐 | listen_verb=ultra，发布到 chat |
| 9 | 非 ultrap 用 ultra → 「等你成了大宗师...」 | 287-288 | `Reborn.ultrap?/1` | ✅ 对齐 |
| 10 | rumor 耗精（jing > 50 扣 random(36)） | 291-296 | `pay_rumor_cost/1` | ✅ 对齐 | EX 无 rumor generator 物品 |
| 11 | ban_say(1) → 静默 return 0 | 298-299 | `ban_say?/1` | ✅ 对齐 | VoteRules.channel_blocked? |
| 12 | chblk_on → 「你的频道被关闭了！」 | 302-303 | `step_chblk/4` | ✅ 对齐 | #1865 已全量补齐 |
| 13 | doing=="scheme" jing<100 拒绝 / 扣 50 | 305-310 | `step_scheme/4` | ✅ 对齐 | conn.private[:scheme] |
| 14 | 4 秒防重复 → 「不要在短期内...」 | 312-325 | `step_repeat/4` | ✅ 对齐 | meta.temp last_use_channel/last_message |
| 15 | 族群门 wiz（<3 静默 0） | 329-332 | `wiz_gate/5` | ✅ 对齐 | arch（<4）同 |
| 16 | 族群门 party（无帮拒绝，3 字节拆空格） | 339-353 | `party_gate/5` | ✅ 对齐 | spaced_name/2 |
| 17 | 族群门 family（无门拒绝，3 字节拆空格） | 355-369 | `family_gate/5` | ✅ 对齐 | spaced_name/2 |
| 18 | 族群门 league（无同盟拒绝，2/3/4/5 字符括号） | 371-395 | `league_gate/5` + `league_bracket/1` | ✅ 对齐 | >5 近似「【name】」 |
| 19 | shout：neili < 500 → 「你的内力太差...」 | 406-407 | `pay_shout_cost/2` | ✅ 对齐 |
| 20 | shout：扣 300 + random(200) | 409 | `pay_shout_cost/2` | ✅ 对齐 | :rand.uniform(200)-1 |
| 21 | shout：全服广播 + 自 echo 「你纵声长啸：」 | 412-414 | `shout_publish/3` | ✅ 对齐 | self_text 字段 |
| 22 | shout 空 arg → 「你想要大叫什么？」 | 401-402 | **缺失** | ❌ 缺口 | EX 空 arg 先变 "..." 再广播，未拒绝 |
| 23 | 自动 tune：首次发言加入 channels + 「你打开了X频道。」 | 420-431 | `maybe_autotune/3` | ✅ 对齐 |
| 24 | for_listen（rultra）→ 「这个频道只能用来听取...」返回 1 | 433-437 | `step_autotune/5` for_listen 分支 | ✅ 对齐 |
| 25 | channel emote：无 msg_emote → 「这个频道不支持表情动词。」 | 445-446 | `channel_emote/3` | ✅ 对齐 | bill/shout msg_emote=nil |
| 26 | channel emote：表情不存在 → 静默 return 0 | 487-488 | `emote_view/5` :error → {:error, conn} | ✅ 对齐 |
| 27 | 身份行：anonymous → "某人"（含自己） | 492-494 | `speaker_display/2` | ✅ 对齐 | rumor |
| 28 | 身份行：name + [Id] + 色码 | 503-511 | `display_name/2` + View 组装 | ✅ 对齐 | 色码/[Id] 在 ChannelView |
| 29 | 全服广播 message("channel:" + verb) + filter_listener | 519-557 | `publish_message/5` + `ChannelEvent.delivered?/2` | ✅ 对齐 | ultra → deliver_verb="chat" |
| 30 | channel_log 文件日志 | 174-203, 550, 556 | **无** | ❌ 缺口 | EX 无频道文件日志基础设施（后续项） |
| 31 | QQ 同步（chat/ic）→ qq_d->send | 558-566 | **无** | ❌ 缺口 | EX 无 QQ 基础设施（后续项） |
| 32 | intermud 中继 REMOTE_Q/GCHANNEL | 224-227, 455-473, 567-573 | **无** | ❌ 缺口 | EX 无跨服基础设施（后续项） |
| 33 | do_remote_channel/4 | 206-228 | **无** | ❌ 缺口 | EX 无跨服基础设施（后续项） |
| 34 | SPECIAL_NPC/ROBOT_NPC 上报 | 500, 514 | **无** | ❌ 缺口 | EX 无对应 NPC（后续项） |
| 35 | remove_addresses/2 | 605-627 | **无** | ❌ 缺口 | intermud 相关（后续项） |
| 36 | say/tell/reply/emote/femote/semote 命令 | `cmds/chat/*.c` | EX 同名命令 | ✅ 对齐 | 逐命令核对见 §3 |
| 37 | tune 命令（关闭/列出/打开提示） | `cmds/chat/tune.c` | `tune_command.ex` | ✅ 对齐 | EX 打开只给提示（LPC 无直接打开命令） |
| 38 | chblk/unchblk 巫师直令 | `cmds/wiz/chblk.c`, `unchblk.c` | `chblk_command.ex`, `unchblk_command.ex` | ✅ 对齐 | #1865 |
| 39 | NPC 闲聊 chat_chance | `inherit/char/npc.c` | `chat_action.ex` + `chat_chance.ex` | ✅ 对齐 | EX 加冷却防刷屏 |
| 40 | 战斗闲聊 chat_msg_combat | `inherit/char/npc.c#chat` | `combat_chat.ex` | ✅ 对齐 | 闭包降级为命令 |

## 3. 命令逐项核对（cmds/chat → EX commands）

| LPC 命令 | EX 文件 | 状态 | 差异说明 |
|---------|---------|------|---------|
| say.c | `say_command.ex` | ✅ 对齐 | |
| tell.c | `tell_command.ex` | ✅ 对齐 | 私聊 |
| reply.c | `reply_command.ex` | ✅ 对齐 | 回复最后私聊者 |
| emote.c | `emote_command.ex` | ✅ 对齐 | 房间表情 |
| femote.c | `femote_command.ex` | ✅ 对齐 | 家族表情 |
| semote.c | `semote_command.ex` | ✅ 对齐 | 师门表情 |
| tune.c | `tune_command.ex` | ✅ 对齐 | 频道收听管理 |
| chblk.c | `chblk_command.ex` | ✅ 对齐 | 巫师关闭频道 |
| unchblk.c | `unchblk_command.ex` | ✅ 对齐 | 巫师开启频道 |
| talk.c | `talk_command.ex` | ✅ 对齐 | NPC 对话（EX 用 inquiries 表，无 AI 服务） |

## 4. 已知缺口与处理决定

### 缺口 #22：shout 空 arg 未拒绝（已补齐）
- LPC `channeld.c:401-402`：shout 空 arg → 「你想要大叫什么？\n」返回
- EX 修改：`lib/kantele/character/commands/channel_command.ex` `step_empty_arg/4` 在 `normalize_arg/1` 之前检查 shout 空 arg，拒绝并输出「你想要大叫什么？\n」
- 测试：`test/kantele/character/channel_lpc_test.exs` 新增 3 个测试（nil/""/" " 均拒绝，无发布）
- 决策：**已补齐**。

### 缺口 #30-35：频道日志/QQ/intermud/SPECIAL_NPC/remove_addresses
- EX 无对应基础设施（无文件日志、无 QQ、无跨服中继、无特殊 NPC 上报）。
- 决策：**不立即补齐**，登记为后续项（`channels.ex` moduledoc 已注明）。如用户后续要求接入 QQ/跨服，再建独立移植计划。

## 5. 测试覆盖

| 测试文件 | 覆盖范围 | 状态 |
|---------|---------|------|
| `test/kantele/character/channel_lpc_test.exs` | 守卫序/年龄门/封锁/耗精/防重复/ultra/族群门/shout/自动 tune/for_listen/表情/tune/路由 | ✅ 全面 |
| `test/kantele/character/channel_event_filter_test.exs` | `delivered?/2` tune + 族群过滤矩阵 | ✅ 全面 |
| `test/kantele/character/channel_event_test.exs` | prompt 渲染回归 | ✅ 已有 |
| `test/kantele/character/channel_command_test.exs` | 仅 general 频道（2 tests） | ⚠️ 覆盖不足，建议补充 shout 空 arg 测试 |
| `test/kantele/room_channel_publish_test.exs` | 房间频道发布准入 | ✅ 已有 |

## 6. 优先级与下一步

1. **补齐 #22 shout 空 arg 检查**（`channel_command.ex` `shout_speak/2`），增加测试。
2. 运行完整 P14 测试套件（60+ 测试），确认 0 failures。
3. `mix format --check-formatted`、`mix credo` 通过。
4. 更新 `docs/lpc-ex-全量审计计划.zh-CN.md`：P14 状态 → ✅ 已验证。
5. 缺口 #30-35 登记为后续项，不阻断 P14 完成。

> commit/push 需用户明确授权并随 `character_metadata_backup.sql` 一起提交。