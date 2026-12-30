# tulong.comments.txt 迁移记录（#63，1215 行 / 59 块）

`data/world/tulong.comments.txt` 共 1215 行、59 个 LPC 源文件块（区域物品 7、屠龙岛房间 4、NPC 与携带物 22、万安寺/倚天房间 8、倚天 NPC 与携带物 18），已逐块对照 `tmp/conv_sandbox/d/tulong` 源码、`data/world/tulong.ucl` 与 Elixir 引擎核对并补齐缺口。

## 一、物品 `do_du` / `duikan`（5 块）

### 1. 四册秘笈研读（`Kantele.World.ItemActions.TulongBookDu`，经 `ItemActionHandlers["do_du"]` 按物品定义 id 分派）

| LPC 源 | 动词 | 技能 / 门槛 | 消耗与成功文案 |
|---|---|---|---|
| `obj/miji.c` | `du` / `study` | `literate`、`combat_exp >= 100000` 且 `>= dragon-strike^3/10`、`80 <= dragon-strike <= 249` | qi 50 / jing 50、`dragon-strike + literate/5+1`、「你仔细研读降龙十八掌秘笈，颇有心得。」 |
| `obj/yishu.c` | `du` / `study` | 同上，`craft-cognize <= 299` | qi 50 / jing 50、「你仔细研读武穆遗书中兵法，颇有心得。」 |
| `tulong/obj/ling1.c` | `yanjiu` / `research` | `sanscrit >= 199`（在 vision 之前判定）、`shenghuo-ling <= 49` | qi 50 / jing 50、「你研读圣火令，颇有心得。」 |
| `obj/zhenjing.c` | `yanjiu` / `research` | `research\|yanjiu <技能> from <九阴真经>`、`sanscrit >= 199`、`combat_exp >= 500000` 且 `>= lv^3/10`、`lv <= 199`、四技能 `yijin-duangu`/`shexing-lifan`/`cuixin-zhang`/`jiuyin-baiguzhao` | qi 100 / jing 100、`+ int/4+1`、四句各自心得文案 |

UCL 为四件物品回填 `actions`（`verb` / `handler`），并修正 `zhenjing` 名称由占位 `"Item"` 为 `"《九阴真经》"`、补齐 `miji` / `yishu` 的 `description`。

### 2. 屠龙刀对砍倚天剑（`Kantele.World.ItemActions.TulongDuikan`，handler `do_open_tulongdao`，`duikan`）

逐字移植 `obj/tulongdao.c::do_open`：验 `arg == "yitian sword"` 且同场有倚天剑，否则「你要砍什么？」；`jiali <= 160` 播「只听“镪”的一声脆响」火星文案；成功则发 `tulong:duan1`、`duan2`、`zhenjing`、`miji`、`yishu` 五件，广播刀剑齐断文案并销毁双方兵器（背包或房间实例）。

`obj/yitianjian.c hit_ob` 的「击中扣内力并钳制不为负」属战斗公式特化，本引擎武器 `damage`/`skill_type` 统一模型未挂 `hit_ob` 钩子，记为非缺口差异。

## 二、房间动作（`RoomActionHandlers` 注册 4 房 4 个 handler）

| 房间 | 动作 | 行为 |
|---|---|---|
| `tulong:boat3` | `do_jump` | `jump deck`：忙时拒绝；先在船上广播（排除本人）纵身跃下，瞬移 `tulong:shatan` 后再广播从海边走来 |
| `tulong:haigang` | `do_accept` | `accept` 扬刀立威大会：验 `to_wang` 与白龟寿 `bai_go` 共享位、置 `bai_go = 1`、`start_busy(15)`；10s / 20s / 30s 三段 `call_out` 经 `Process.send_after` + `trap/effect` 完成开船 → `tulong:boat` → 海上漂流 → `tulong:boat2` |
| `tulong:road1` | `do_leave` | `want_leave` 为真时提示「你决定离开万安寺。」并送 `heimuya:road3` |
| `tulong:boat2` | `do_break`（既有） | `break boat/船` 砸断桅杆、3s 后设房间 `dao`/`long` 与玩家 `dao` temp；`tulong:daobian` 的 `valid_leave` 消费该 temp |

## 三、房间 `init()`（`Kantele.World.RoomActions.Tulong.Init`，经 `RoomItemInit.on_enter/2` 接入）

- `huichang` / `huichang_back`：常金鹏 `put()` 把 `tulong:tulongdao` 播种进 `tulong:ding` 容器并广播掷刀文案（房间 state `dao_in_ding` 防重复）。
- `haigang`：鼎中有刀、白龟寿未领人、玩家 `combat_exp > 1000000` 且 `weiwang > 100000` 时播报三句天鹰教邀请并置 `to_wang` temp。
- `road1`：播报夜深提示、置 `want_leave = 1`、3s 后 `mes()` 提示 `leave` 离开万安寺。
- `was_damen`：若玩家携倚天剑，1s 后韦一笑现身；`parry < 400` 夺走倚天剑（删背包实例）并广播「多谢你将倚天剑取回」，否则播报反伤韦一笑。

## 四、`valid_leave` 门禁（`Kantele.World.RoomActions.Tulong.Vetoes`，经 `Room.check_exit_vetoes/4` 接入）

| LPC 源 | 行为 |
|---|---|
| `daobian.c` | `east` 且无 `dao` temp → 「先砸了他们的船(break boat)」；有 `dao` 且白龟寿在场 → 广播喝斥 + 白龟寿/四教众 `kill_ob` + 「向东的路被白龟寿拦住了。」 |
| `was_dadian.c` | `bo seng` 在场：往 `north`「哪里走？滚下来！」，其余方向「哪里逃？纳命来！」 |
| `was_damen.c` | 往 `in` 且 `qianfu zhang` 在场 → 喝斥 + 千夫长/四官兵 `kill_ob` + 「大门被蒙古兵挡住了。」 |
| `was_dayuan.c` | 往 `north` 且 `zhao yishang` 在场 → 喝斥 + 神箭八雄 `kill_ob` + 「向北的路被神箭八雄拦住了。」 |
| `was_houdian.c` | `dao seng` 在场：`up`「哪里走？滚下来！」、`south`「哪里逃？纳命来！」 |
| `was_lou2.c` | `zhang seng` 在场：`up`「哪里走？滚下来！」、`down`「哪里逃？纳命来！」 |
| `was_lou3.c` | `jian seng` 在场：`up`「哪里走？滚下来！」、`down`「哪里逃？纳命来！」 |

`{:deny, msg, effects: ...}` 中新增伪 effect `{:npc_kill, alias_}`，由 `Room.check_vetoes/5` 查找在场 NPC 并以其 pid 向房间进程投递 `combat/attack`（`type: "kill"`），等价 LPC `ob->kill_ob(me)`；不投给角色进程的 `trap/effect`。`tnnd` / `slap3` 社交动作本引擎无定义，按原版静默。

本批同时修复 `Room.check_exit_vetoes/4` 的一处既有缺陷：原先 `case` 仅匹配 `{:deny, _}`（2 元组），导致 `#62` 侠客岛茶室与 `#63` 屠龙万安寺/岛边的 `{:deny, msg, effects: ...}`（3 元组）在房间移动链路中抛 `CaseClauseError`；现补 `other -> other` 放行至 `check_vetoes/5`，两条带副作用的 `valid_leave` 均可在真实移动中生效。

## 五、NPC（其余 39 块）

- **既有实现覆盖**：`NpcActions.Bi` 落地 `chang`/`guo`/`mai`/`yuan` 的 `do_bi`/`do_get`/`begin`/`die`/`unconcious`/`guo`/`put`；`NpcActions.Yitian` 落地 `he`/`asan`/`aer`/`ada` 的 `begin`/`die`/`unconcious` 四关与胜负；`NpcActions.Yun` 落地 `yin`/`zhao` 的 `do_yun(roar)`；`NpcInit.Quanzhen` 落地 `bing1`/`bing2` 的 `killer` 条件入房开战（本批把 `tulong:bing1`/`tulong:bing2` 加入名单并在 `NpcInit.init/3` 接线）。
- **本批补齐**：
  - `NpcActions.TulongZhaoGet`（`tulong:was_lou4` 的 `get <x> from shelf`）：赵敏两句「无耻贼子，休得无理！」「要想得到倚天剑也可以，但是首先得比赢(bi)我的手下！」，其余放行全局 `get`。
  - `NpcActions.TulongZhang.get_from_ding/3`：四关全破后的 `get <x> from ding` 接手张翠山剧情链 `begin` → `biwu` → `biwu2` → `biwu3` → `shu` → `end` → `storm*`（含 `random(30)`）→ `arrive`；从 `ding` 容器移除屠龙刀、发刀给玩家、一次性奖励 `combat_exp +20000` / `potential +500` / `weiwang +10000` / `score +5000`（`guan/王盘扬刀威名扬` 门），最终送 `tulong:boat3`。由 `Bi.attempt_get/3` 在四关耗尽后委派。
- **死代码 / 无运行态对应**：`tulong/npc/qqq.c` 在 UCL 中无 `room_characters` 引用；`accept_ansuan`/`accept_fight`/`accept_hit`/`accept_kill`/`receive_damage`/`receive_wound` 属引擎战斗层通用钩子；`jiulou.c::check` 的 800 拍 `call_out` 清场与 `was_dadian`/`was_lou2` 的 `reset()` 清地面物品属房间维护脚本，UCL 静态房间数据已覆盖。
- **蓝图/携带物**：`obj/duan1.c`、`duan2.c`、`tulong/obj/{ding,stone,xuantie-ling}.c`、`tulong/npc/obj/*`、`yitian/npc/obj/*`、`yitian/obj/shelf.c` 均为 `create()` 的 `clonep()` / `is_container` 分支，UCL 已有对应定义（`ding`/`shelf` 带 `is_container = true`）。

## 六、引擎 `TrapEvent` 通用原语补强

为承载 `call_out` 剧情链新增 6 个副作用：`{:text_if_in, room_id, text}`、`{:delete_item, keyword}`、`{:give_item, item_id}`、`{:consume_container_item, room_id, container_id, child_id}`、`{:grant_once, mark, effects}` 及 `{:add, :score, delta}`。均按角色进程内安全落盘语义实现，与既有 `trap/effect` 同通道。

## 已知差异（非缺口）

- `zhang.c` 剧情链中张翠山/殷素素随玩家上船并在 `boat3` 离船的 NPC 位移无法从玩家进程驱动；玩家侧流程（拿刀、奖励、抵达 `boat3`）完整。
- `was_damen.c::yixiao_rob` 的 `shout()` 全局喊话以私发文本呈现；`daobian`/`was_damen`/`was_dayuan` 的 `tnnd`/`slap3` 社交动作按原版静默。
- `obj/yitianjian.c hit_ob` 的「击中要害扣内力」未挂自定义武器钩子；`jiulou.c::check` 的 800 拍限时清场未建定时器。
- `d/tulong/yitian/npc/zhao.c::greeting` 的入场长描述依赖 `call_out("greeting", 1, ob)` 与 NPC 进程 `command()`，由 `NpcGreeting` 既有通道覆盖需求。

## 验证结果

- `python scripts/validate_ucl.py data/world/tulong.ucl` ✅ All checks passed；`data/world/xiakedao.ucl` ✅。
- `Kantele.World.Loader.load()` 真实 Elias 全量装载 ✅ 77 zones（`tulong` 60 rooms / 38 chars / 22 items，等价 Kickoff 启动校验）。
- Docker `mix compile` → EXIT 0；`mix format --check-formatted` 本批全部 `.ex`/`.exs` 通过。
- 定向回归：`tulong_comments_test.exs` + `room_action_handlers_test.exs` **35 tests, 0 failures**；关联 `xiakedao_comments_test.exs` + `mingjiao_comments_test.exs` + `move_event_test.exs` + `move_view_test.exs` + `trap_event_test.exs` 共 **97 tests, 0 failures**。
- `data/world/tulong.comments.txt` 已清空（0 字节）。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/tulong.ucl` | 5 件物品 `actions`、`zhenjing` 名称、`miji`/`yishu` description |
| 引擎（新增） | `lib/kantele/world/item_actions/tulong_{book_du,duikan}.ex` | 四册秘笈 `do_du` 与屠龙刀 `duikan` |
| 引擎（新增） | `lib/kantele/world/room_actions/tulong/{init,vetoes,schedule,boat3/jump,haigang/accept,road1/leave}.ex` | 房间 `init`、`valid_leave`、延时桥接与 3 个房间动作 |
| 引擎（新增） | `lib/kantele/world/npc_actions/tulong_{zhao_get,zhang}.ex` | 赵敏 `get` 与张翠山夺刀剧情链 |
| 引擎 | `lib/kantele/character/events/trap_event.ex` | 6 个通用 `trap/effect` 原语 |
| 引擎 | `lib/kantele/world/room.ex` | `tulong_vetoes` 接线、`{:npc_kill, ...}` 转 `combat/attack` |
| 引擎 | `lib/kantele/world/item_action_handlers.ex`、`room_action_handlers.ex`、`npc_action_handlers.ex`、`room_item_init.ex`、`npc_init.ex`、`npc_init/quanzhen.ex`、`npc_actions/bi.ex` | 注册表与接线 |
| 测试（新增） | `test/kantele/world/tulong_comments_test.exs` | 回归测试 |
| 测试 | `test/kantele/world/room_action_handlers_test.exs` | 同步已注册房间清单 |
| 引擎 | `lib/kantele/character.ex` | `NonPlayerMeta` 新增 `damage_immune` / `ansuan_msg`（均进 `Meta.Trim`） |
| 引擎 | `lib/kantele/world/loader.ex` | `damage_immune` / `ansuan_msg` 落位；`parse_engage/1` 列表子句合并重复 `engage` 块（先出现优先） |
| 引擎 | `lib/kantele/character/events/combat_event.ex`、`lib/kantele/feature_damage.ex`、`lib/kantele/character/combat.ex`、`lib/kantele/combat/skills/{bihai_chaosheng,chinese_anthem}.ex` | `damage_immune` 消费（直接伤害/创伤免疫，等价 LPC 空覆写 `receive_damage`/`receive_wound`） |
| 引擎 | `lib/kantele/character/commands/ansuan_command.ex` | 暗算拒绝优先采用 NPC `ansuan_msg`（LPC `accept_ansuan` 的 notify_fail 文案） |
| UCL | `data/world/tulong.ucl` | 7 个会场 NPC + 5 个万安寺 NPC 补 `ansuan_msg`；ada/aer/asan/he/zhao 补 `kill` 拒绝规则；yin/zhang/zhao 补 `damage_immune` |
| UCL | `data/world/{beijing,death,item,wuguan}.ucl` | `matong` / `ghost` / `item:zhang` / `wudunru` 补 `damage_immune`；`item:zhang` 补 `ansuan_msg` |
| 测试 | `test/kantele/world/loader_meta_test.exs`、`test/kantele/feature_damage_test.exs`、`test/kantele/character/ansuan_command_test.exs` | 随机配装 / 重复 engage 合并 / damage_immune / ansuan_msg 断言 |

## 七、UNHANDLED FUNCTION 与未提及源文件全量对照（v2 审查补齐）

`scripts/review_comments_migration.py tulong` 复查：59 块 / 123 条 UNHANDLED FUNCTION 记录，其中 32 个源文件未在本文档提及、75 条函数未登记归属。逐条对照 LPC 源码与 EX 实现后补齐如下。

### 7.1 未提及源文件（32 个）对照表

| LPC 源 | 实体 | EX 落位 |
|---|---|---|
| `tulong/npc/chang.c` | 常金鹏（`tulong:chang`） | UCL `characters "chang"`；`NpcActions.Bi`（`do_bi` / `do_get` / `put` / `begin` / `die` / `unconcious`）；`engage` + `ansuan_msg` |
| `tulong/npc/guo.c` | 过三拳 | UCL `characters "guo"`；`NpcActions.Bi`（`do_bi` / `do_get` / `begin` / `die`）；`engage` + `ansuan_msg` |
| `tulong/npc/mai.c` | 麦鲸 | UCL `characters "mai"`；`NpcActions.Bi`（`do_get` / `begin` / `die` / `guo` / `unconcious`）；`engage` + `ansuan_msg` |
| `tulong/npc/yin.c` | 殷素素 | UCL `characters "yin"`；`NpcActions.Yun`（`do_yun`）；`damage_immune` + `ansuan_msg`；`engage` |
| `tulong/npc/yuan.c` | 元广波 | UCL `characters "yuan"`；`NpcActions.Bi`（`do_get` / `begin` / `die` / `unconcious`）；`engage` + `ansuan_msg` |
| `tulong/npc/huiyue.c` | 辉月使（`F_MASTER`/`F_COAGENT`，仅 `create` 的 `clonep()` 分支） | UCL `characters "huiyue"` |
| `tulong/npc/liuyun.c` | 流云使（`F_MASTER`/`F_GUARDER`，仅 `create`） | UCL `characters "liuyun"` |
| `tulong/npc/miaofeng.c` | 妙风使（仅 `create`） | UCL `characters "miaofeng"` |
| `tulong/npc/obj/bosi.c` | 波斯教服（`CLOTH`） | UCL `items "bosi"` |
| `tulong/npc/obj/flag.c` | 大旗（`CLUB`） | UCL `items "flag"` |
| `tulong/npc/obj/hammer.c` | 西瓜锤（`HAMMER`） | UCL `items "hammer"` |
| `tulong/npc/obj/jiaofu.c` | 天鹰教服（`CLOTH`） | UCL `items "jiaofu"` |
| `tulong/npc/obj/ling.c` | 寒铁令（`SWORD`） | UCL `items "ling"` |
| `tulong/obj/stone.c` | 大石头（仅 `create`） | UCL `items "stone"` |
| `tulong/obj/xuantie-ling.c` | 玄铁令（仅 `create`） | UCL `items "xuantie_ling"` |
| `yitian/npc/ada.c` | 阿大 | UCL `characters "ada"`；`NpcActions.Yitian`（`begin` / `unconcious`）；`engage`（`kill` 拒绝）+ `ansuan_msg` |
| `yitian/npc/aer.c` | 阿二 | UCL `characters "aer"`；`NpcActions.Yitian`（`begin` / `die`）；`engage`（`kill` 拒绝）+ `ansuan_msg` |
| `yitian/npc/asan.c` | 阿三 | UCL `characters "asan"`；`NpcActions.Yitian`（`begin` / `die`）；`engage`（`kill` 拒绝）+ `ansuan_msg` |
| `yitian/npc/he.c` | 何太冲 | UCL `characters "he"`；`NpcActions.Yitian`（`begin` / `die`）；`engage`（`kill` 拒绝）+ `ansuan_msg` |
| `yitian/npc/li4.c` | 李四摧（`F_UNIQUE`，仅 `create`） | UCL `characters "li4"` |
| `yitian/npc/qian2.c` | 钱二败（`F_UNIQUE`） | UCL `characters "qian2"` |
| `yitian/npc/sun3.c` | 孙三毁（`F_UNIQUE`） | UCL `characters "sun3"` |
| `yitian/npc/wang8.c` | 王八衰（`F_UNIQUE`） | UCL `characters "wang8"` |
| `yitian/npc/wu6.c` | 吴六破（`F_UNIQUE`） | UCL `characters "wu6"` |
| `yitian/npc/zhao1.c` | 赵一伤（`F_UNIQUE`） | UCL `characters "zhao1"` |
| `yitian/npc/zheng7.c` | 郑七灭（`F_UNIQUE`） | UCL `characters "zheng7"` |
| `yitian/npc/zhou5.c` | 周五输（`F_UNIQUE`） | UCL `characters "zhou5"` |
| `yitian/npc/obj/gong.c` | 点金盘龙弓（`HANDS`） | UCL `items "gong"` |
| `yitian/npc/obj/jian.c` | 倚天剑（`SWORD`） | UCL `items "jian"` |
| `yitian/npc/obj/spear.c` | 镔铁长枪（`CLUB`） | UCL `items "spear"` |
| `yitian/npc/obj/tiezhang.c` | 精铁杖（`STAFF`） | UCL `items "tiezhang"` |
| `yitian/npc/obj/tongbo.c` | 铜钹（`HAMMER`） | UCL `items "tongbo"` |

> `huiyue` / `liuyun` / `miaofeng` / `li4` 等 8 个 `F_UNIQUE` 文件在 LPC 里只有 `create()` 的属性设定，EX 的 UCL 角色块已完整承载（属性 / 技能 / 携带物 / 问询）。

### 7.2 UNHANDLED FUNCTION（75 条）归属

| 函数 | 出现 NPC | EX 落位 |
|---|---|---|
| `accept_ansuan` | chang / guo / mai / yin / yuan / ada / aer / asan / he（另 qqq、zhang 同源） | `AnsuanCommand` 通用拒绝 + UCL `ansuan_msg`（本批新增：LPC `notify_fail` 专属文案） |
| `accept_fight` / `accept_hit` / `accept_kill` | 同上 + yin / zhang / guo / mai / yuan | UCL `engage = { fight/hit/kill }` → `Loader.parse_engage/1` → `Kantele.Npc.EngageRule.decide/5`；ada/aer/asan/he/zhao 的 `kill` 拒绝规则本批补齐（LPC `notify_fail` 文案保留为 `msg`） |
| `receive_damage` / `receive_wound` | yin（另 zhang、zhao、beijing/matong、death/ghost、item/zhang、wuguan/wudunru 同源） | UCL `damage_immune = true` → `Feature.Damage.receive_damage/4` / `receive_wound/4`、`CombatEvent.apply_hit/4`、`Combat.apply_damage/2`（本批新增） |
| `do_bi` / `do_get` / `put` / `begin` / `die` / `unconcious` / `guo` | chang / guo / mai / yuan | `Kantele.World.NpcActions.Bi`（玩家侧 `run/2` + NPC 侧 `on_begin/2` + `DownHandlers`） |
| `begin` / `die` / `unconcious` | ada / aer / asan / he | `Kantele.World.NpcActions.Yitian`（`run/2` + `on_begin/2` + `resolve/2` + 胜负标记 `win_he`/`win_asan`/`win_aer`） |
| `do_yun` | yin（另 yitian/zhao） | `Kantele.World.NpcActions.Yun`（`roar` 台词 + 战斗触发） |
| `storm2` / `storm3` / `storm4` / `storm5` / `storm6` | zhang | `Kantele.World.NpcActions.TulongZhang`（`@storm_visions` 依次投递的延时雷暴文案链） |
| `arrive1` / `arrive2` / `moveto` | `tulong/haigang.c` | `Kantele.World.RoomActions.Tulong.HaigangAccept`（`do_accept` 后 `Process.send_after` 三段 `call_out` 驱动开船/漂流/靠岸） |
| `do_dao` | `tulong/boat2.c` | `Kantele.World.RoomActions.Tulong.Boat2Break`（`break boat` 砸桅杆、`dao` temp 与 `daobian` 放行） |
| `setup` | `obj/miji.c` / `obj/yishu.c` / `obj/zhenjing.c` | LPC 中为空函数体 `{}`，无运行逻辑；三册秘笈的 `do_du` / `yanjiu` 由 `Kantele.World.ItemActions.TulongBookDu` 承载，物品 `actions` 落在 UCL |

### 7.3 本批顺带修复的引擎缺口

1. **`damage_immune`（LPC `receive_damage`/`receive_wound` 空覆写）**：`NonPlayerMeta.damage_immune` + UCL 顶层 `damage_immune = true`，在 `CombatEvent.apply_hit/4`、`Feature.Damage.receive_damage/4`、`receive_wound/4`、`Combat.apply_damage/2` 以及两个跨房间绝招技能（`bihai_chaosheng` / `chinese_anthem`）中短路，血量不因攻击变化。落位：tulong `yin`/`zhang`/`zhao`、beijing `matong`、death `ghost`、item `zhang`、wuguan `wudunru`（LPC 全库 7 个此类覆写文件全覆盖）。
2. **`ansuan_msg`（LPC `accept_ansuan` 覆写文案）**：`NonPlayerMeta.ansuan_msg` + UCL 顶层 `ansuan_msg`，`AnsuanCommand` 在拒绝分支优先输出该文案。落位：tulong 7 个会场 NPC + 5 个万安寺 NPC、item `zhang`（LPC 全库 13 个此类覆写文件全覆盖）。
3. **重复 `engage` 块合并**：14 个 UCL 区存在同一角色多个 `engage = {...}` 块，Elias 解析为值列表，`parse_engage/1` 此前只匹配 map 导致整块丢失。新增列表子句按「先出现优先」逐键合并（转换器块带 `msg`/`retaliate` 优先，简化块补缺），tulong 的 chang/guo/mai/yin/yuan/zhang/he/zhao 均恢复完整开战规则。
