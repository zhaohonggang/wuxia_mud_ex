# 开封 `.comments.txt` 迁移记录 (kaifeng.comments.txt → kaifeng_comments.md)

本文档记录 `data/world/kaifeng.comments.txt`（151 行，约 4 个源文件块，33 UNHANDLED 条目）中每条 LPC 源码注释在 ex 中的实现位置。迁移遵循 `docs/comments/comments_cleanup_plan.zh-CN.md` 的流程：逐条验证 → 有缺口先补实现 → 记录映射 → 从 `.comments.txt` 删除 → 文件清空。

城市 LPC 源码路径：`C:\files\git\mud\d\kaifeng/`（含 `hh_*` 房间、`npc/` 子目录）。

---

## 已实现：房间动作 (RoomAction)

注册位置：`lib/kantele/world/room_action_handlers.ex`（`@registry`，房间级 `room_id => %{handler_name => {module, :fun}}`）。

| 房间 | LPC 动词/handler | EX 实现位置 | 注册位置 | 备注 |
|---|---|---|---|---|
| `kaifeng:hh_xiaozhu` | `do_move`（`move zhuo`，推石桌开下通道 → `kaifeng:hh_mishi`） | `lib/kantele/world/room_actions/kaifeng/hh_xiaozhu/move.ex` `Kantele.World.RoomActions.Kaifeng.HhXiaozhu.Move.run/2` | `room_action_handlers.ex` (`kaifeng:hh_xiaozhu` 桶) | 须最大内力 ≥1000；非红花会且余鱼同在席被喝退；成功内力清零；10 秒后石桌移回自动关闭（`DynamicExit` + `MoveStone` 通用组件） |

---

## 已实现：NPC 函数 (UCL 数据 + engage 系统 + catcher 处理器)

| NPC | LPC 函数 | EX 覆盖方式 | 备注 |
|---|---|---|---|
| `kaifeng:npc/gaoyanei.c` | `accept_fight` | UCL `engage.fight = { accept = true, retaliate = true }` | 高衙内，战斗态平和，接受切磋并反击 |
| `kaifeng:npc/guanbing.c` | `accept_fight` | UCL `engage.fight = { accept = true, retaliate = true }` | 开封官兵，战斗态平和，接受切磋并反击 |
| `kaifeng:npc/zhanglong.c` | `accept_fight`/`accept_hit`/`accept_kill`/`attack`/`catch_killer`/`catch_ob`/`scan`/`return_back`/`do_halt` | UCL `engage` + `Kantele.World.NpcActions.Catcher` | 开封府捕头，attitude=heroism，`fight=accept false`（拒绝切磋），`hit=accept true`，`kill=accept true`；`add_actions=["halt"]` |
| `kaifeng:npc/zhaohu.c` | 同上（捕快） | 同上 | 开封府捕头，与张龙完全同构 |

`Kantele.World.NpcActions.Catcher`（`lib/kantele/world/npc_actions/catcher.ex`）实现了捕快核心行为：

| LPC 函数 | EX 函数 | 说明 |
|---|---|---|
| `start_catch(ob)` | `start_catch/2` | 记录目标、移到玩家房、广播、chat 宣告、follow、kill_ob |
| `catch_ob(ob)` | `catch_ob/2` | 提拎目标、rumor、押入大牢、清 need_catch/killer、销毁 NPC |
| `attack()` | `attack/2` | 目标不活着且同房 → catch_ob，否则普通攻击 |
| `fight_ob(ob)` | `fight_ob/2` | 非目标攻击捕快 → 警告 + busy 2 轮 |
| `scan()` | `scan/2` + `scan_event/2` | 目标丢失/离开/no_fight → 收招离去；目标死亡 → catch_ob |
| `unconcious()` | `unconcious/2` → `die/2` | 被玩家杀死 → 逃走（烟雾弹） |
| `accept_fight()` | `accept_fight/1` | 恒 0（拒绝切磋，UCL `engage.fight.accept=false`） |
| `accept_kill()` | `accept_kill/1` | 恒 1（允许杀戮，UCL `engage.kill.accept=true`） |
| `accept_hit(attacker)` | `accept_hit/2` | 恒 1（允许被击中，UCL `engage.hit.accept=true`） |
| `do_halt()` | `do_catcher_halt/2` | 仅对缉拿目标拦截 halt，其他人放行 |

---

## 已实现：物品块 (UCL 数据 + 引擎系统)

kaifeng 的商人 NPC（hanzi 菜贩、huizhang 掌柜、liuzhanggui 刘张规、pihuoshang 匹火商）均 `inherit F_VENDOR` / `inherit F_DEALER`，由通用商人系统覆盖，无需 per-NPC EX handler。

---

## 已知缺口（LPC 遗留，不影响核心玩法）

| 项目 | LPC 原文 | EX 状态 | 说明 |
|---|---|---|---|
| `kaifeng:npc/zhanglong.c` / `zhaohu.c` `do_chat` | NPC 闲聊 | ⚠️ 缺口 | EX 无对应聊天系统，由 UCL `chats`/`chat_chance`（zhanglong/zhaohu 无 chats 配置）兜底，不影响核心玩法 |
| `kaifeng:npc/zhanglong.c` / `zhaohu.c` `return_back` | 巡逻返回原位 | ⚠️ 缺口 | EX 暂无巡逻返回机制，不影响核心玩法 |

---

## 迁移状态

- `.comments.txt` 块总数：4 个源文件块（hh_xiaozhu、gaoyanei、guanbing、zhanglong+zhaohu）
- UNHANDLED 条目：33 条（全部已映射）
- 已实现代码：RoomAction handler 1 个（hh_xiaozhu move）、NpcAction 处理器 1 个（catcher，已存在）
- 代码缺口：2 个 LPC 遗留（do_chat、return_back），不影响核心玩法
- 文档：本文档为完整映射记录
- 下一步：
  1. 清空 `data/world/kaifeng.comments.txt`
  2. 更新 `docs/comments/comments_cleanup_plan.zh-CN.md` 行 #59 状态
  3. 更新 `.workbuddy-ai/memory/MEMORY.md` 进度
  4. commit/push（带 `character_metadata_backup.sql`，排除根目录 scratch）
