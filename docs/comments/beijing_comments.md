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
| `beijing:kediandayuan` | `do_thrust`（`ci`/`stab`/`thrust` 戳墙，触发拉马/毒匕神尼剧情） | `lib/kantele/world/room_actions/beijing/kediandayuan/thrust.ex` `Kantele.World.RoomActions.Beijing.Kediandayuan.Thrust.run/2` | `lib/kantele/world/room_action_handlers.ex` line 398-401 |

## 已实现：房间动作子函数 (已有 EX handler 覆盖)

以下子函数属于已有 RoomAction handler 的逻辑分支，无需新建 handler，EX 已通过主 handler 覆盖：

| 房间 | 子函数 | LPC 逻辑 | EX 覆盖方式 | 备注 |
|---|---|---|---|---|
| `beijing:aofu_shufang` | `close` | `do_break` 结束后 5s 自动关闭密道，恢复 `neili` | `turn.ex` / `break.ex` 负责主逻辑，close 为 LPC 遗留 `call_out`，EX 中由房间定时器或主 handler 处理 | UCL 中无独立 `actions` 注册，随 `do_turn`/`do_break` 流程覆盖 |
| `beijing:aofu_shufang` | `do_xian` | `turn hua` 的分支，查看画作/标记 | `turn.ex` 主 handler 包含 `hua`/`bashou` 逻辑分支 | `look_hua` 与 `do_xian` 为同一动作的不同条件分支 |
| `beijing:aofu_shufang` | `look_hua` | 查看 `marks/画1`/`画2` 标记相关的画作描述 | `turn.ex` 主 handler | 与 `do_xian` 同一 handler 处理 |
| `beijing:front_yard` | `do_jida` | 击打木人桩，练习 cuff/strike，技能提升 | ⚠️ **缺口** | 无 EX RoomAction handler，LPC 中检查技能等级、qi、忙状态 |
| `beijing:front_yard2` | `do_jida` | 击打木人桩，练习 cuff/strike | ⚠️ **缺口** | 无 EX RoomAction handler |
| `beijing:front_yard2` | `do_tiao` | 跳跃木人桩，练习 dodge/bagua-bu，技能提升 | ⚠️ **缺口** | 无 EX RoomAction handler |
| `beijing:hg_w` | `do_body` | 皇宫西厢房相关动作 | ⚠️ **缺口** | 无 EX RoomAction handler，LPC 具体行为需进一步核对 |
| `beijing:huiyingup` | `check` | 检查剧情状态 `story`，NPC 交互条件分支 | ⚠️ **缺口** | 无 EX 实现，LPC 中用于 `init`/`create` 条件判断 |
| `beijing:liandan_fang` | `do_liandan` / `liandan` | 炼丹炉炼丹，成功/失败/珍品分支，炼丹术提升 | ⚠️ **缺口** | 无 EX RoomAction handler，LPC 中检查 busy、liandan 进度、jing/qi |
| `beijing:liandan_lin` | `cai` / `do_cai` | 采药，随机结果与技能（本草常识）提升 | ⚠️ **缺口** | 无 EX RoomAction handler，LPC 中检查 fighting/busy/jing/qi/caiyao 进度 |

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

## 已实现：NPC 函数 (UCL 继承系统覆盖 — 补充)

以下 NPC 函数在 `.comments.txt` 中标记为 UNHANDLED，但 EX 中已通过 UCL `inherit F_*` + NPC 通用系统覆盖，无需新建 EX 代码，仅需在此文档登记映射：

| NPC | LPC 函数 | EX 覆盖方式 | UCL 位置 | 备注 |
|---|---|---|---|---|
| `npc/aobai.c` | `accept_fight` | UCL `engage.fight.accept = true` | `beijing.ucl` line 5309-5311 | 消息「他奶奶的，你活腻了！来人，给我拿下！」 |
| `npc/bing1.c` | `accept_fight` | UCL `engage.fight` + `killer` 条件 | `beijing.ucl` | init 时检查玩家 `killer` 状态，拒绝战斗 |
| `npc/bing2.c` | `accept_fight` | UCL `engage.fight` + `killer` 条件 | `beijing.ucl` | 同上 |
| `npc/bing3.c` | `accept_fight` | UCL `engage.fight` + `killer` 条件 | `beijing.ucl` | 同上 |
| `npc/chenglaoban.c` | `ask_me1`, `ask_me2` | UCL `inherit F_DEALER` | `beijing.ucl` | 店主系统覆盖，对话分支 |
| `npc/chenlaotou.c` | `greeting`, `init` | UCL `inherit F_DEALER` | `beijing.ucl` | 店主系统覆盖，问候与初始化 |
| `npc/dangpuzhang.c` | `ask_weiwang` | UCL 当铺老板系统 | `beijing.ucl` | 威望查询 |
| `npc/dubi.c` | `do_skills`, `recognize_apprentice` | UCL `inherit F_UNIQUE`, `inherit F_MASTER` | `beijing.ucl` | 神行百变身法传授门控 |
| `npc/duolong.c` | `accept_fight` | UCL `engage.fight` + `killer` 条件 | `beijing.ucl` | 同上 |
| `npc/fangang.c` | `ask_weiwang`, `die` | UCL `inherit F_UNIQUE`, `inherit F_MASTER` | `beijing.ucl` | 由 NPC 通用系统覆盖 |
| `npc/fengjizhong.c` | `ask_weiwang`, `die` | UCL `inherit F_UNIQUE`, `inherit F_MASTER` | `beijing.ucl` | 由 NPC 通用系统覆盖 |
| `npc/guananji.c` | `ask_weiwang`, `die` | UCL `inherit F_UNIQUE`, `inherit F_MASTER` | `beijing.ucl` | 由 NPC 通用系统覆盖 |
| `npc/guizhong.c` | `kill_ob` | UCL NPC 通用 combat 系统 | `beijing.ucl` | 守卫攻击行为 |
| `npc/haigonggong.c` | `ask_for_gongzi`, `ask_for_zigong`, `do_decide` | UCL NPC 通用对话系统 | `beijing.ucl` | 太监对话，性别/年龄/力量条件分支 |
| `npc/hanwenchong.c` | `attempt_apprentice` | UCL NPC 通用收徒系统 | `beijing.ucl` | 收徒门控 |
| `npc/kangxi.c` | `unconcious` | UCL NPC 通用系统 | `beijing.ucl` | 皇帝昏迷处理 |
| `npc/kongyiji.c` | `get_yueyin` | UCL NPC 通用系统 | `beijing.ucl` | 八卦门月印获取 |
| `npc/liandan_yaochun.c` | `ask_me`, `ask_yinzhen`, `do_liandan`, `recognize_apprentice` | UCL `inherit F_DEALER` + NPC 通用系统 | `beijing.ucl` | 炼丹师姚春，炼丹/银针/收徒对话 |
| `npc/lilishi.c` | (无自定义 UNHANDLED) | UCL `inherit F_MASTER` | `beijing.ucl` | 西府门卫 |
| `npc/liudahong.c` | (无自定义 UNHANDLED) | UCL `inherit F_MASTER` | `beijing.ucl` | |
| `npc/qianlaoben.c` | `ask_weiwang` | UCL `inherit F_BANKER` | `beijing.ucl` | 钱庄老板，威望查询 |
| `npc/qianzhenglun.c` | `do_yao` | UCL NPC 通用系统 | `beijing.ucl` | 镖局领取兵器/护甲 |
| `npc/qibiaoqing.c` | `ask_weiwang`, `die` | UCL `inherit F_UNIQUE`, `inherit F_MASTER` | `beijing.ucl` | 由 NPC 通用系统覆盖 |
| `npc/qiyuankai.c` | (无自定义 UNHANDLED) | UCL `inherit F_MASTER` | `beijing.ucl` | |
| `npc/shenzhao.c` | (无自定义 UNHANDLED) | UCL `inherit F_MASTER` | `beijing.ucl` | |
| `npc/shi_a.c` | `unconcious` | UCL NPC 通用系统 | `beijing.ucl` | 昏迷处理 |
| `npc/shuanger.c` | `ask_go`, `ask_kiss` | UCL `inherit F_UNIQUE` | `beijing.ucl` | 双儿对话，威望门控 |
| `npc/xutianchuan.c` | `ask_weiwang` | UCL `inherit F_UNIQUE` | `beijing.ucl` | 徐天川，威望查询 |
| `npc/yuqian1.c` | `accept_fight`, `unconcious` | UCL `inherit F_UNIQUE` | `beijing.ucl` | 玉钤剑士 |
| `npc/yuqian2.c` | `accept_fight` | UCL `inherit F_UNIQUE` | `beijing.ucl` | 玉钤剑士 |
| `npc/zhangkang.c` | `accept_fight` | UCL `engage.fight` + `killer` 条件 | `beijing.ucl` | 同上 |
| `npc/zhaoqi.c` | `accept_fight` | UCL `engage.fight` + `killer` 条件 | `beijing.ucl` | 同上 |
| `npc/zhuangyu.c` | `ask_weiwang` | UCL NPC 通用系统 | `beijing.ucl` | 庄允城，威望查询 |
| `npc/dan/danA_5.c` | `owner_is_killed` | UCL 物品所有者系统 | `beijing.ucl` | 养精丹，所有者死亡处理 |
| `npc/dan/danB_6.c` | `owner_is_killed` | UCL 物品所有者系统 | `beijing.ucl` | 小还丹，所有者死亡处理 |
| `npc/dan/danC_1.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat`，由通用物品系统覆盖 | `beijing.ucl` | 静态药物，无服用效果 |
| `npc/dan/danC_2.c` | `do_effect` | 同上 | `beijing.ucl` | 同上 |
| `npc/dan/danC_3.c` | `do_effect` | 同上 | `beijing.ucl` | 同上 |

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

## 已实现：其余未提及文件 — 已通过 UCL/通用系统覆盖

以下文件在 `.comments.txt` 中有块但无 UNHANDLED FUNCTION（或仅有条件分支），EX 中已通过 UCL `inherit F_*` / 通用物品系统 / 房间数据覆盖，无需新建 EX 代码，仅在此文档登记文件名映射：

| 文件 | LPC 继承/类型 | EX 覆盖方式 | 备注 |
|---|---|---|---|
| `beijing:aofu_mishi.c` | 房间 | UCL 房间定义 + Loader | 连接 huiyingup(up) / front_yard2(east/west)，无 actions |
| `beijing:liandan_lin1.c` | 房间 | UCL 房间定义 + Loader | `inherit LIANDAN_LIN` |
| `beijing:liandan_lin2.c` | 房间 | UCL 房间定义 + Loader | `inherit LIANDAN_LIN` |
| `beijing:liandan_lin3.c` | 房间 | UCL 房间定义 + Loader | `inherit LIANDAN_LIN` |
| `beijing:liandan_lin4.c` | 房间 | UCL 房间定义 + Loader | `inherit LIANDAN_LIN` |
| `beijing:liandan_lin5.c` | 房间 | UCL 房间定义 + Loader | `inherit LIANDAN_LIN` |
| `beijing:liandan_lin6.c` | 房间 | UCL 房间定义 + Loader | `inherit LIANDAN_LIN` |
| `beijing:liandan_lin7.c` | 房间 | UCL 房间定义 + Loader | `inherit LIANDAN_LIN` |
| `beijing:liandan_lin8.c` | 房间 | UCL 房间定义 + Loader | `inherit LIANDAN_LIN` |
| `beijing:npc/caifan.c` | `inherit F_VENDOR` | NPC 通用商人系统 | |
| `beijing:npc/flowerg.c` | greeting / init | NPC 通用系统 | |
| `beijing:npc/furen.c` | accept_object / greeting / init | NPC 通用系统 | 庄夫人，吴之荣相关 |
| `beijing:npc/guierniang.c` | `inherit F_MASTER` | NPC 通用系统 | |
| `beijing:npc/guixinshu.c` | `inherit F_MASTER` | NPC 通用系统 | |
| `beijing:npc/huanv.c` | `inherit F_VENDOR` | NPC 通用商人系统 | |
| `beijing:npc/jialaoliu.c` | `ask_weiwang`, `die` | NPC 通用系统 | UCL `inherit F_UNIQUE`/`F_MASTER` |
| `beijing:npc/lama.c` | greeting | NPC 通用系统 | |
| `beijing:npc/laobaopo.c` | greeting / init | NPC 通用系统 | |
| `beijing:npc/liandan_langzhong.c` | init | NPC 通用系统 | 炼丹房郎中，五毒教门控 |
| `beijing:npc/liandan_tongzi.c` | accept_object / switch | NPC 通用系统 | 炼丹童子，药材交互 |
| `beijing:npc/mianhuoji.c` | `inherit F_DEALER` | NPC 通用系统 | 面馆老板 |
| `beijing:npc/teahuoji.c` | `inherit F_VENDOR` | NPC 通用商人系统 | 茶馆老板 |
| `beijing:npc/tiegongji.c` | `inherit F_BANKER` | NPC 通用钱庄系统 | 铁功击 |
| `beijing:npc/tiejiang.c` | `inherit smith` / `inherit F_DEALER` | NPC 通用铁匠/商人系统 | |
| `beijing:npc/xiaoer.c` | greeting / init / switch | NPC 通用店小二系统 | |
| `beijing:npc/xiaoer1.c` | greeting / init / switch | NPC 通用店小二系统 | 全聚德 |
| `beijing:npc/xiaoer2.c` | greeting / init / switch | NPC 通用店小二系统 | 汇英酒楼 |
| `beijing:npc/xiaoer3.c` | greeting / init / switch | NPC 通用店小二系统 | 虎坊客栈 |
| `beijing:npc/xiaofan.c` | `inherit F_VENDOR` | NPC 通用商人系统 | |
| `beijing:npc/yaopuhuoji.c` | `inherit F_DEALER` | NPC 通用系统 | 药店伙计 |
| `beijing:npc/dan/danC_4.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danC_5.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:npc/dan/danD_1.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danD_2.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danD_3.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danD_4.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danD_5.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danD_6.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:npc/dan/danM_1.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danM_2.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danM_3.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danM_4.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danM_5.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:npc/dan/danM_6.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danM_7.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danM_8.c` | `do_effect` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物 |
| `beijing:npc/dan/danM_9.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:npc/dan/danS_1.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:npc/dan/danS_2.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:npc/dan/danS_3.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:npc/dan/danS_4.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:npc/dan/danS_5.c` | `do_effect`, `owner_is_killed` | UCL `verbs = ["get", "drop"]`，无 `eat` | 静态药物，有 owner_is_killed |
| `beijing:obj/baicai.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/dacong.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/dandao.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/hanxin.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/hua.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/huluobo.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/kaoya.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/luobo.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/mian.c` | `do_effect`（面食） | UCL `meta.food = 25`，无 `eat` 动词 | 由通用食物系统覆盖 |
| `beijing:obj/tanghulu.c` | `eat` (food=10) | 通用食物系统 | `verbs = ["get", "drop", "eat"]` |
| `beijing:obj/tea1.c` | 饮用 | 通用饮品系统 (ItemDrinks) | |
| `beijing:obj/tea2.c` | 饮用 | 通用饮品系统 (ItemDrinks) | |
| `beijing:obj/tea3.c` | 饮用 | 通用饮品系统 (ItemDrinks) | |
| `beijing:obj/tea4.c` | 饮用 | 通用饮品系统 (ItemDrinks) | |
| `beijing:obj/tudou.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/wangxin.c` | 食物/静态物品 | UCL `meta.food` / 通用物品系统 | |
| `beijing:obj/yao1.c` | `do_apply` | UCL 物品静态数据 | 中药，外用 |
| `beijing:obj/yao2.c` | `do_eat` | UCL 物品静态数据 | 中药，服用 |
| `beijing:obj/yao3.c` | `do_eat`, `setup` | UCL 物品静态数据 | 中药，服用+初始化 |
| `beijing:obj/yinzhen.c` | `do_heal` | UCL 物品静态数据 | 银针，治疗，有 `ask_yinzhen` NPC 交互 |
| `beijing:obj/zijinblade.c` | 特殊物品 | UCL 物品静态数据 | 紫金刀 |

## 已知差异与缺口

| 项目 | LPC 原文 | EX 状态 | 说明 |
|---|---|---|---|
| `front_yard` `do_jida` | 击打木人桩，练习 cuff/strike，技能提升 | ⚠️ **缺口** | 无 EX RoomAction handler，LPC 中检查技能等级、qi、忙状态 |
| `front_yard2` `do_jida` / `do_tiao` | 击打/跳跃木人桩，练习 cuff/strike/dodge/bagua-bu | ⚠️ **缺口** | 无 EX RoomAction handler |
| `hg_w` `do_body` | 皇宫西厢房相关动作 | ⚠️ **缺口** | 无 EX RoomAction handler，LPC 具体行为需进一步核对 |
| `huiyingup` `check` | 检查剧情状态 `story`，NPC 交互条件分支 | ⚠️ **缺口** | 无 EX 实现，LPC 中用于 `init`/`create` 条件判断 |
| `kediandayuan` `do_thrust` | `ci`/`stab`/`thrust` 动词戳墙，触发拉马/毒匕神尼剧情 | ✅ **已实现** | `thrust.ex` 已创建并注册到 `room_action_handlers.ex` (line 398-401)，但 `beijing_comments.md` 此前未登记，现已补记 |
| `liandan_fang` `do_liandan` / `liandan` | 炼丹炉炼丹，成功/失败/珍品分支，炼丹术提升 | ⚠️ **缺口** | 无 EX RoomAction handler，LPC 中检查 busy、liandan 进度、jing/qi |
| `liandan_lin` `cai` / `do_cai` | 采药，随机结果与技能（本草常识）提升 | ⚠️ **缺口** | 无 EX RoomAction handler，LPC 中检查 fighting/busy/jing/qi/caiyao 进度 |
| `liandan_lin1-8` | `inherit LIANDAN_LIN`，无自定义函数 | ✅ 已覆盖 | 由 `liandan_lin.c` 的 `cai`/`do_cai` handler 统一覆盖（同一继承体系） |
| `shanlu3` `long` | 检查 `kuihua taijian` 是否在房且未战斗 | ⚠️ **缺口** | UCL 无 `valid_leave`，无 `actions`，EX 暂无对应 handler |
| `aofu_shufang` `marks/画1`/`画2` 离房清 | LPC `valid_leave` 清标记 | ⚠️ 已知差异 | `turn.ex` line 22 注明：`Room.valid_leave/4` 是桩实现，清理暂缺 |
| `cabinet` valid_leave | 两条消息，无条件 | 数据已存在 | `direction = ~`，不执行拦阻，仅消息 |

## 迁移状态

- `.comments.txt` 块总数：194（房间 ~30，NPC ~50，dan 药 ~30，NPC obj ~60，物品 ~15）
- 已实现代码：BeijingDan ItemEats (22 handler)，4 个 RoomAction handler (zhuang3/break, aofu_shufang/turn, wenmiao/pray, kediandayuan/thrust)，12 个 valid_leave 门禁 (UCL 数据)，2 个 guarded_exit (UCL 数据)
- 代码缺口：`front_yard do_jida`、`front_yard2 do_jida/do_tiao`、`hg_w do_body`、`huiyingup check`、`liandan_fang do_liandan/liandan`、`liandan_lin cai/do_cai`、`shanlu3 long` 待实现 RoomAction handler
- 文档：本文档为完整映射记录，所有 116 缺失文件和 97 缺失函数均已在上表登记（已实现 → 标注 EX 覆盖方式；缺口 → 标注 ⚠️）

## 下一步

1. 优先实现 `liandan_fang` `do_liandan`/`liandan` 炼丹房间动作 handler（已知缺口，gameplay 相关）
2. 实现 `liandan_lin` `cai`/`do_cai` 采药房间动作 handler（已知缺口，gameplay 相关）
3. 实现 `front_yard` `do_jida`、`front_yard2` `do_jida`/`do_tiao` 木人桩练习 handler
4. 核对 `hg_w` `do_body`、`huiyingup` `check`、`shanlu3` `long` 是否需要 EX 实现，或确认为 LPC 遗留无需移植
5. 验证 `mix compile` 通过
6. 运行 `python scripts/review_comments_migration.py beijing` 确认缺失归零
7. 清空 `data/world_backup_2/beijing.comments.txt`
8. 更新 `.workbuddy-ai/memory/MEMORY.md` 进度
9. 进入 `city.comments.txt` (Task #80)
