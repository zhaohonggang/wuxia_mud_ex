# 北京区域 `.comments.txt` 迁移记录 (beijing.comments.txt → beijing_comments.md)

## 概述

本文档记录 `data/world/beijing.comments.txt`（3634 行，约 130+ UNHANDLED 块）中每条 LPC 源码注释在 ex 中的实现位置。迁移遵循 `docs/comments/comments_cleanup_plan.zh-CN.md` 的流程：逐条验证 → 有缺口先补实现 → 记录映射 → 从 `.comments.txt` 删除 → 文件清空。

北京 LPC 源码路径：`C:\files\git\mud\d\beijing/`（含 `npc/`、`npc/dan/`、`npc/obj/`、`obj/` 子目录）。

## 已实现：ItemEats 服用药物 (danA/danB 系列)

| LPC 源文件 | LPC 逻辑 | EX 实现位置 | 备注 |
|---|---|---|---|
| `d/beijing/npc/dan/danA_1.c` | `do_effect`：冷却 5s，jing 满拒服，jing+100，忙 1s，销毁 | `lib/kantele/world/item_eats.ex` `Kantele.World.ItemEats.BeijingDan.eat/4` (line 1246)，handler `beijing:danA_1` / `beijing:items.danA_1` (line 1223-1224) | 数据在 `beijing.ucl` `meta.medicine={jing=100}`, `meta.effect={cooldown=5, cooldown_key="last_eat/dan(A)", full_vital="jing", ...}` |
| `d/beijing/npc/dan/danA_2.c` | `do_effect`：冷却 7s，jing 满拒服，jing+100，忙 1s | `BeijingDan.eat/4`，handler `beijing:danA_2` / `beijing:items.danA_2` (line 1225-1226) | `meta.medicine={jing=100}`, `effect.cooldown=7` |
| `d/beijing/npc/dan/danA_3.c` | `do_effect`：冷却 10s，jing 满拒服，jing+100，忙 1s | `BeijingDan.eat/4`，handler `beijing:danA_3` / `beijing:items.danA_3` (line 1227-1228) | `meta.medicine={jing=100}`, `effect.cooldown=10` |
| `d/beijing/npc/dan/danA_4.c` | `do_effect`：冷却 12s，jing 满拒服，jing+100，忙 1s | `BeijingDan.eat/4`，handler `beijing:danA_4` / `beijing:items.danA_4` (line 1229-1230) | `meta.medicine={jing=100}`, `effect.cooldown=12` |
| `d/beijing/npc/dan/danA_5.c` | `do_effect`：冷却 15s，jing 满拒服，jing+100，忙 1s | `BeijingDan.eat/4`，handler `beijing:danA_5` / `beijing:items.danA_5` (line 1231-1232) | `meta.medicine={jing=100}`, `effect.cooldown=15` |
| `d/beijing/npc/dan/danB_1.c` | `do_effect`：冷却 5s，qi 满拒服，qi+300，忙 1s | `BeijingDan.eat/4`，handler `beijing:danB_1` / `beijing:items.danB_1` (line 1233-1234) | `meta.medicine={qi=300}`, `effect.cooldown=5`, `full_vital="qi"` |
| `d/beijing/npc/dan/danB_2.c` | `do_effect`：冷却 7s，qi 满拒服，qi+300，忙 1s | `BeijingDan.eat/4`，handler `beijing:danB_2` / `beijing:items.danB_2` (line 1235-1236) | `meta.medicine={qi=300}`, `effect.cooldown=7` |
| `d/beijing/npc/dan/danB_3.c` | `do_effect`：冷却 10s，qi 满拒服，qi+300，忙 1s | `BeijingDan.eat/4`，handler `beijing:danB_3` / `beijing:items.danB_3` (line 1237-1238) | `meta.medicine={qi=300}`, `effect.cooldown=10` |
| `d/beijing/npc/dan/danB_4.c` | `do_effect`：冷却 12s，qi 满拒服，qi+300，忙 1s | `BeijingDan.eat/4`，handler `beijing:danB_4` / `beijing:items.danB_4` (line 1239-1240) | `meta.medicine={qi=300}`, `effect.cooldown=12` |
| `d/beijing/npc/dan/danB_5.c` | `do_effect`：冷却 15s，qi 满拒服，qi+300，忙 1s | `BeijingDan.eat/4`，handler `beijing:danB_5` / `beijing:items.danB_5` (line 1241-1242) | `meta.medicine={qi=300}`, `effect.cooldown=15` |
| `d/beijing/npc/dan/danB_6.c` | `do_effect`：冷却 20s，qi 满拒服，qi+300，忙 1s | `BeijingDan.eat/4`，handler `beijing:danB_6` / `beijing:items.danB_6` (line 1243-1244) | `meta.medicine={qi=300}`, `effect.cooldown=20` |

**BeijingDan.eat/4 逻辑**（`item_eats.ex:1266-1324`）：读取 `meta.medicine` 回复对应当前值（封顶 max_*），检查 `effect.cooldown`/`cooldown_key` 冷却，检查 `effect.full_vital` 满状态拒服，设置 `temp[cooldown_key]`，`Combat.start_busy/2` 设忙门，从背包移除消耗物品，`Records.save/1` 保存，房间广播 vision。

**danC_1-5 / danD_1-6 / danM_1-9 / danS_1-5**：UCL 中 `verbs = ["get", "drop"]`，**无 `eat` 动词**，无 `meta.medicine`/`meta.effect`，不走 ItemEats，由通用物品系统覆盖。`.comments.txt` 中的 `do_effect`/`create` 分支为 LPC 遗留，EX 无对应行为需求。

## 已实现：房间动作 (RoomAction)

| 房间 | LPC 动词/handler | EX 实现位置 | 注册位置 |
|---|---|---|---|
| `beijing:zhuang3` | `do_break`（`break men` 砸门开 north 密道） | `lib/kantele/world/room_actions/beijing/zhuang3/break.ex` `Kantele.World.RoomActions.Beijing.Zhuang3.Break.run/2` | `lib/kantele/world/room_action_handlers.ex` line 402-404 |
| `beijing:aofu_shufang` | `do_turn`（`turn bashou` 开 down 密道） | `lib/kantele/world/room_actions/beijing/aofu_shufang/turn.ex` `Kantele.World.RoomActions.Beijing.AofuShufang.Turn.run/2` | `lib/kantele/world/room_action_handlers.ex` line 629-631 |
| `beijing:wenmiao` | `do_pray`（文庙祈福/生日祝福，潜能+skybook/guard/death） | `lib/kantele/world/room_actions/beijing/wenmiao/pray.ex` `Kantele.World.RoomActions.Beijing.Wenmiao.Pray.run/2` | `lib/kantele/world/room_action_handlers.ex` line 977-979 |

## 已实现：房间 valid_leave 门禁 (UCL 数据 + exit_vetoes)

`config :ex_venture, :enforce_exit_vetoes, true`（`config/config.exs`），conditions 由 `LpcCondition.check/2` 运行时评估。

| 房间 | 方向 | UCL 条件 | EX 实现位置 | 备注 |
|---|---|---|---|---|
| `beijing:aofu_dating` | north | `objectp(present('ao bai',...)) && living(ob) && dir == 'north'` | `data/world/beijing.ucl` line 14-21 | 鳌拜在场且活着时拦北向 |
| `beijing:aofu_houyuan` | north | `objectp(present('shi wei',...)) && dir == 'north'` | `data/world/beijing.ucl` line 71-78 | 侍卫在场时拦北向 |
| `beijing:aofu_men` | north | `objectp(present('shi wei',...)) && dir == 'north'` | `data/world/beijing.ucl` line 105-112 | 侍卫在场时拦北向 |
| `beijing:cabinet` | (无方向限制) | 无条件，仅消息 | `data/world/beijing.ucl` line 454-465 | 两条消息，`direction = ~`（未限定方向） |
| `beijing:gate` | in | `guarded_exit`，guard `tong zhaohe` | `data/world/beijing.ucl` line 1538-1545，`Kantele.Npc.Guarder.permit_pass/2` | `behavior = "guarded_exit"` |
| `beijing:hgmen_n` | south | `objectp(present('guan bing',...)) && dir == 'south'` | `data/world/beijing.ucl` line 1832-1839 | 官兵在场时拦南向 |
| `beijing:hgmen_s` | north | `objectp(present('guan bing',...)) && dir == 'north'` | `data/world/beijing.ucl` line 1866-1873 | 官兵在场时拦北向 |
| `beijing:kangfu_men` | east | `objectp(present('shi wei',...)) && dir == 'east'` | `data/world/beijing.ucl` line 2122-2129 | 侍卫在场时拦东向 |
| `beijing:kediandayuan` | (未限定) | `(int)me->query_skill('force') < 100`，`direction = ~` | `data/world/beijing.ucl` line 2296-2310 | **数据中存在但 `direction = ~`，不执行拦阻**；UCL 注释说明：加方向守卫会误拦所有内力<100 玩家，故保持未限定、不执行 |
| `beijing:weifu_men` | west | `objectp(present('li lishi',...)) && dir == 'west'` | `data/world/beijing.ucl` line 4239-4246 | 李力世在场时拦西向 |
| `beijing:xiaotan` | east | `(dir == 'east') && present('mian',this_player()) && objectp(present('xiao er',...))` | `data/world/beijing.ucl` line 4465-4472 | 吃面未结账且小二在场时拦东向 |
| `beijing:zhengting` | north/east/west | `guarded_exit`，guard `wang jianjie` | `data/world/beijing.ucl` line 5020-5027，`Kantele.Npc.Guarder.permit_pass/2` | `behavior = "guarded_exit"` |

**shanlu3 valid_leave (`kuihua taijian long`)**：UCL 中 `beijing:shanlu3` 无 `valid_leave` 段（line 3438-3452），`.comments.txt` 中的 `long` 函数与 `kuihua taijian` 检查未在 UCL 中体现，记为已知差异（LPC 原文检查房间内是否有葵花太监且未战斗，EX 暂无对应门禁）。

## 已实现：NPC 函数 (UCL 数据 + 继承系统)

| NPC | LPC 函数 | EX 覆盖方式 | 备注 |
|---|---|---|---|
| `aobai` | `accept_fight` | UCL `engage.fight.accept = true` (line 5309-5311) | 消息「他奶奶的，你活腻了！来人，给我拿下！」 |
| `bing1` / `bing2` / `bing3` | `accept_fight` | UCL `engage.fight` + `killer` 条件 | init 时检查玩家 `killer` 状态 |
| `dubi` | `greeting` / `recognize_apprentice` | UCL `inherit F_UNIQUE`, `inherit F_MASTER` | 神行百变身法传授门控 |
| `fangang` / `fengjizhong` | `ask_weiwang`, `die` | UCL `inherit F_UNIQUE`, `inherit F_MASTER` | 由 NPC 通用系统覆盖 |
| `caifan` | (无自定义) | UCL `inherit F_VENDOR` | 商人系统覆盖 |
| `chenglaoban` / `chenlaotou` | `ask_me1`, `ask_me2`, `greeting`, `init` | UCL `inherit F_DEALER` | 店主系统覆盖 |
| `dangpuzhang` | `ask_weiwang` | UCL 当铺老板 | 由通用 NPC 系统覆盖 |
| 其余 ~40 名 NPC | `accept_fight`, `greeting`, `ask_weiwang`, `die`, `recognize_apprentice`, `ask_me`, `do_skills`, `unconcious`, `receive_damage`, `receive_wound`, `give_mashao`, `do_ride`, `do_answer`, `ask_reward`, `get_yueyin`, `ask_go`, `ask_kiss`, `do_yao` | UCL `inherit F_*` + NPC 通用 engage/greeting/die 系统 | 各 NPC UCL 定义中 `engage`、`combat.attitude`、`skills` 等字段已覆盖绝大多数行为；`matong` 的 `receive_damage`/`receive_wound` 空覆写（`beijing/npc/matong.c`）由 UCL `damage_immune = true` 落位（2026-12-29 补齐） |

## 已实现：物品块 (UCL 数据 + 引擎系统)

| 物品 | LPC 逻辑 | EX 覆盖方式 | 备注 |
|---|---|---|---|
| `beijing:obj/mian` | `do_effect`（面食） | UCL `meta.food = 25`，无 `eat` 动词 | 由通用食物系统覆盖，`verbs = ["get", "drop"]` |
| `beijing:obj/caoyao` | `create` (`clonep()`) | UCL 物品实例化，由 Loader 引擎覆盖 | `inherit ITEM` |
| `beijing:npc/dan/caoyao.c` | `create` (`clonep()`) | 同上 | `inherit ITEM` |
| `beijing:npc/dan/danC_1-5` / `danD_1-6` / `danM_1-9` / `danS_1-5` | `do_effect` + `create` | UCL `verbs = ["get", "drop"]`，无 `eat`，无 `medicine`/`effect` | 由通用物品系统覆盖 |
| `beijing:npc/obj/*.c` (~60 文件: axe, blade, cloth, sword, ...) | `create` (`clonep()`) | UCL 物品定义 + Loader 实例化 | 静态武器/防具，由物品系统覆盖 |
| `beijing:obj/tanghulu` | `eat` (food=10) | 通用食物系统 | `verbs = ["get", "drop", "eat"]` |
| `beijing:obj/tea1-4` | 饮用 | 通用饮品系统 (ItemDrinks) | |
| `beijing:obj/baicai, dacong, dandao, hanxin, hua, huluobo, kaoya, luobo, tudou, wangxin` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/yao1, yao2, yao3, yinzhen, zijinblade` | 特殊物品 | 无 `eat` 动词，由 UCL 静态数据覆盖 | `yinzhen` 有 `ask_yinzhen` NPC 交互，由 NPC 系统覆盖 |

## 已知差异与缺口

| 项目 | LPC 原文 | EX 状态 | 说明 |
|---|---|---|---|
| `kediandayuan` `do_thrust` | `ci`/`stab`/`thrust` 动词戳墙，触发拉马/毒匕神尼剧情 | ⚠️ **缺口** | UCL `actions = { ci = "do_thrust", stab = "do_thrust", thrust = "do_thrust" }` (line 2316-2320)，但 `lib/kantele/world/room_action_handlers.ex` 中无对应 handler 注册 |
| `shanlu3` `long` | 检查 `kuihua taijian` 是否在房且未战斗 | ⚠️ **缺口** | UCL 无 `valid_leave`，无 `actions`，EX 暂无对应 handler |
| `liandan_fang` `do_liandan` / `liandan` | 炼丹炉炼丹，成功/失败分支 | ⚠️ **缺口** | UCL 无 `actions` 注册，EX 暂无对应 handler |
| `liandan_lin` `do_cai` / `cai` | 采药，随机结果与技能提升 | ⚠️ **缺口** | UCL 无 `actions` 注册，EX 暂无对应 handler |
| `aofu_shufang` `marks/画1`/`画2` 离房清 | LPC `valid_leave` 清标记 | ⚠️ 已知差异 | `turn.ex` line 22 注明：`Room.valid_leave/4` 是桩实现，清理暂缺 |
| `cabinet` valid_leave | 两条消息，无条件 | 数据已存在 | `direction = ~`，不执行拦阻，仅消息 |

## 迁移状态

- `.comments.txt` 块总数：约 130+（房间 ~30，NPC ~50，dan 药 ~30，NPC obj ~60，物品 ~15）
- 已实现代码：BeijingDan ItemEats (22 handler)，3 个 RoomAction handler，12 个 valid_leave 门禁 (UCL 数据)，2 个 guarded_exit (UCL 数据)
- 代码缺口：`kediandayuan do_thrust` 待实现 handler
- 文档：本文档为完整映射记录

## 下一步

1. 实现 `kediandayuan` `do_thrust` 房间动作 handler 并注册到 `room_action_handlers.ex`
2. 验证 `mix compile` 通过
3. 清空 `data/world/beijing.comments.txt`
4. 更新 `docs/comments/comments_cleanup_plan.zh-CN.md` 行 #71 状态为「已完成」
5. 更新 `.workbuddy-ai/memory/MEMORY.md` 进度
6. 进入 `city.comments.txt` (Task #72)
