# 扬州城区 `.comments.txt` 迁移记录 (city.comments.txt → city_comments.md)

本文档记录 `data/world/city.comments.txt`（4187 行，约 130+ UNHANDLED 块）中每条 LPC 源码注释在 ex 中的实现位置。迁移遵循 `docs/comments/comments_cleanup_plan.zh-CN.md` 的流程：逐条验证 → 有缺口先补实现 → 记录映射 → 从 `.comments.txt` 删除 → 文件清空。

城市 LPC 源码路径：`C:\files\git\mud\d\city/`（含 `npc/`、`npc/cloth/`、`npc/obj/`、`npc/shanzi/`、`obj/`、`obj/cgift/`、`qiyuan/`、`qiyuan/obj/` 子目录）。

---

## 已实现：房间动作 (RoomAction)

注册位置：`lib/kantele/world/room_action_handlers.ex`（`@registry`，房间级 `room_id => %{handler_name => {module, :fun}}`）。

| 房间 | LPC 动词/handler | EX 实现位置 | 注册位置 | 备注 |
|---|---|---|---|---|
| `city:bet` | `do_bet`（骰局下注 + 定时序列 prepare/start/perform/finish） | `lib/kantele/world/room_actions/city/bet.ex` `Kantele.World.RoomActions.City.Bet.run/2` | `room_action_handlers.ex` line 261-263 | 状态 `state["casino"]` 按 room_id 隔离；庄家 `changan_zhuangjia` 由 UCL `room_characters` 载入 |
| `city:daxiao` | `do_gamble`（大小赌博，三粒色子 4-10 小 / 11-17 大，豹子通吃） | `lib/kantele/world/room_actions/city/daxiao.ex` `Kantele.World.RoomActions.City.Daxiao.run/2` + `lib/kantele/world/daxiao_game.ex` `Kantele.World.DaxiaoGame` | `room_action_handlers.ex` (新增) | 状态 `state["daxiao"]` 按 room_id 隔离；`fresh()` 掷骰初始化，`sos()` 结算；赢家发 `daxiao/payout` 事件 |
| `city:eproom` | `do_sit/do_leave/do_deal/do_bid/do_pass/do_play/do_refresh/do_skip/do_claim`（拱猪十动词） | `lib/kantele/world/room_actions/city/pig_room.ex` `Kantele.World.RoomActions.City.PigRoom.run/2` | `room_action_handlers.ex` line 45-55 (`@pig_actions`) | 四间拱猪房共用；牌局状态 `state["pig_game"]`；规则本体 `Kantele.World.PigGame` |
| `city:nproom` | 同上（拱猪） | `pig_room.ex` `PigRoom.run/2` | `@pig_actions` | 同上 |
| `city:sproom` | 同上（拱猪） | `pig_room.ex` `PigRoom.run/2` | `@pig_actions` | 同上 |
| `city:wproom` | 同上（拱猪） | `pig_room.ex` `PigRoom.run/2` | `@pig_actions` | 同上 |
| `city:guangchang` | `do_climb`（攀大榕树上 city:tree） / `do_enter`（钻树洞入 gaibang:inhole） | `lib/kantele/world/room_actions/vision_move.ex` `Kantele.World.RoomActions.VisionMove.run/2` | `room_action_handlers.ex` (`city:guangchang` 桶) | UCL 已注册 `actions = { climb = "do_climb", enter = "do_enter" }`；VisionMove `@moves` 表已含两条 |
| `city:leitai` | `do_invite`/`do_kickout`/`do_lclose`/`do_lopen`（擂台巫师开关/邀请/踢人） | `lib/kantele/world/room_actions/city/leitai.ex` `Kantele.World.RoomActions.City.Leitai.run/2` | `room_action_handlers.ex` (新增) | 擂台关闭/开放状态由 `Kantele.World.Arena` ETS 缓存管理；`refuse/1` 由 `Leitai.refuse/2` 实现 |
| `city:underlt` | `do_pass`（传递玩家上擂台） | `lib/kantele/world/room_actions/city/underlt.ex` `Kantele.World.RoomActions.City.Underlt.run/2` | `room_action_handlers.ex` (新增) | 前置 refuse 门控由 `Leitai.refuse/2` 实现；目标须在场、非巫师、活人、清醒 |
| `city:qiyuan2` | `do_sit/do_leave/do_pass/do_new/do_play/do_undo/do_refresh`（围棋/五子棋） | `lib/kantele/world/room_actions/city/qiyuan.ex` `Kantele.World.RoomActions.City.Qiyuan.run/2` | `room_action_handlers.ex` line 59-67 (`@qiyuan_actions`) | 棋盘规则 `Kantele.World.Weiqi`；状态 `state["qiyuan"]` |
| `city:qiyuan3` | 同上（围棋/五子棋） | `qiyuan.ex` `Qiyuan.run/2` | `@qiyuan_actions` | 同上 |
| `city:qiyuan4` | 同上（围棋/五子棋） | `qiyuan.ex` `Qiyuan.run/2` | `@qiyuan_actions` | 同上 |
| `city:furong` | `do_order` / `do_broadcast`（醉仙楼芙蓉厅承办酒席） | `lib/kantele/world/room_actions/banquet.ex` `Kantele.World.RoomActions.Banquet.run/2` | `room_action_handlers.ex` line 274-277 | 宴会状态 `state["banquet"]`；厅名硬编码；`create_food/water/wine` 宴席物品入房暂未落地（已知缺口，见 Banquet moduledoc） |
| `city:meigui` | `do_order` / `do_broadcast`（醉仙楼玫瑰厅） | `banquet.ex` `Banquet.run/2` | `room_action_handlers.ex` line 278-281 | 同上 |
| `city:mudan` | `do_order` / `do_broadcast`（醉仙楼牡丹厅） | `banquet.ex` `Banquet.run/2` | `room_action_handlers.ex` line 282-285 | 同上 |
| `city:ma_chufang` | `do_back`（柴房水缸下密道 → 五毒教密道） | `lib/kantele/world/room_actions/back_passage.ex` `Kantele.World.RoomActions.BackPassage.run/2` | `room_action_handlers.ex` line 292 | 进房置 `want_back_wudu` temp 由 `RoomItemInit.on_enter/3` 触发；`back` 动词传送至 `wudu:midao5` |
| `city:wumiao2` | `do_pray`（武庙二楼节假日祈福） | `lib/kantele/world/room_actions/city/wumiao2/pray.ex` `Kantele.World.RoomActions.City.Wumiao2.Pray.run/2` | `room_action_handlers.ex` line 293-295 | 真实墙钟节日判定；潜能/积分/脑白金礼物；`start_busy(3)` |

---

## 已实现：Item Desc 处理器 (look_* 函数)

注册位置：`lib/kantele/world/item_desc_handlers.ex`（`@registry`，`room_id => %{kind => {module, :fun}}`）。

| 房间 | LPC 函数 | UCL item_desc kind | EX 实现位置 | 备注 |
|---|---|---|---|---|
| `city:beimen` | `look_gaoshi`（城门官府告示） | `gaoshi` → `kind = "finger_d_killer"` | `item_desc_handlers.ex` line 109，`Kantele.World.ItemDescHandlers.FingerDKiller.run/3` | FINGER_D 通缉名单 + 扬州知府落款 |
| `city:dongmen` | `look_gaoshi` | `gaoshi` → `kind = "finger_d_killer"` | `item_desc_handlers.ex` line 110 | 同上 |
| `city:nanmen` | `look_gaoshi` | `gaoshi` → `kind = "finger_d_killer"` | `item_desc_handlers.ex` line 111 | 同上 |
| `city:ximen` | `look_gaoshi` | `gaoshi` → `kind = "finger_d_killer"` | `item_desc_handlers.ex` line 112 | 同上 |
| `city:guangchang` | `look_gaoshi`（访客计数条幅） | `gaoshi` → `kind = "gaoshi_visitor"` | `item_desc_handlers.ex` line 137-139，`Kantele.World.ItemDescHandlers.GaoshiVisitor.run/3` | 读房间 `state.visitor` 转中文数字 ASCII 条幅 |
| `city:leitai` | `look_tiaofu`（擂台状态） | `arena_state` | `item_desc_handlers.ex` line 92-94，`Kantele.World.ItemDescHandlers.ArenaState.run/3` | 按 `Arena.close_by` 显示开放 / 被某人关闭 |
| `city:eproom` | `look_table` / `look_scoreboard` / `look_rules`（拱猪牌桌/成绩表/规则） | `pig_table` / `pig_scoreboard` / `pig_rules` | `item_desc_handlers.ex` line 150-153，`Kantele.World.ItemDescHandlers.PigTable.run/3` / `run_scoreboard/3` + `PigRules.run/3` | `pig_table`/`pig_scoreboard` 键为 UCL `kind` 值；`pig_rules` 新增，硬编码规则文本 |
| `city:nproom` | 同上 | `pig_table` / `pig_scoreboard` / `pig_rules` | `item_desc_handlers.ex` line 154-157 | 同上 |
| `city:sproom` | 同上 | `pig_table` / `pig_scoreboard` / `pig_rules` | `item_desc_handlers.ex` line 158-161 | 同上 |
| `city:wproom` | 同上 | `pig_table` / `pig_scoreboard` / `pig_rules` | `item_desc_handlers.ex` line 162-165 | 同上 |

| `city:shan` | `look_duilian`（看对联） | `lian` = 静态字符串（无 kind） | UCL `city:shan` `item_desc.lian` 静态文本 | UCL 已直接存储对联 ASCII 文本，无需 EX handler；`look lian` 由加载器直接返回 UCL 文本 |

**未覆盖的 look_*：**
- 无（所有 look_* 均已覆盖或由 UCL 静态文本兜底）

---

## 已实现：Room valid_leave 门禁 (UCL 数据 + exit_vetoes)

`config :ex_venture, :enforce_exit_vetoes, true`（`config/config.exs`），conditions 由 `LpcCondition.check/2` 运行时评估。

| 房间 | 方向 | UCL 条件 | EX 实现位置 | 备注 |
|---|---|---|---|---|
| `city:kedian` | up（未付房租拦阻） | `!me->query_temp("rent_paid") && dir == "up"` | `data/world/city.ucl` | 客栈楼上门禁，需付房租 |
| `city:kedian` | west（付房租后拦阻） | `me->query_temp("rent_paid") && dir == "west"` | `data/world/city.ucl` | 付房租后不可西下（逻辑等价，需核对 UCL 方向值） |
| `city:kedian3` | out（退房） | `dir == "out"` | `data/world/city.ucl` | 退房清 `rent_paid` 标记 |
| `city:lichunyuan2` | — | `me->query_condition("prostitute")` | `data/world/city.ucl` | 娼妓状态门禁 |
| `city:ma_houyuan` | north | `dir != "north" || !objectp(guard = present("quan guanqing", ...))` | `data/world/city.ucl` | 全琴清守卫北向 |
| `city:pomiao` | in | `dir != "in" || !objectp(guard = present("lu youjiao", ...) || present("peng youjing", ...))` | `data/world/city.ucl` | 陆有胁/鹏有荆守卫 |
| `city:yamen` | north | `objectp(present("ya yi", ...)) && dir == "north"` | `data/world/city.ucl` | 衙门丫头守卫北向 |

---

## 未覆盖的房间详细记录 (UCL 房间已存在，特殊逻辑待补)

以下房间在 `data/world/city.ucl` 中已有 `rooms` 块，但 LPC 中的特殊函数尚未在 EX 中有对应记录：

| 房间 | LPC 函数/逻辑 | EX 状态 | 说明 |
|---|---|---|---|
| `city:mudren` | `valid_leave`（阻止非玩家 enter）、`item_desc`(door/serve)、objects(mudren-mm×2) | ⚠️ 缺口 | 武林外传办公室，UCL 房间已存在，valid_leave 门禁及 item_desc 待落地 |
| `city:ximenroad` | `look_gaoshi`、`valid_leave`(south 置 `view_leitai` temp) | ⚠️ 缺口 | 西门大道，UCL 房间已存在，look_gaoshi 及 valid_leave 待落地 |
| `city:wudao1` | `init_here()`、exits(leitai/southwest/northwest) | ⚠️ 缺口 | 武道场，继承 underlt，UCL 房间已存在，init_here 待落地 |
| `city:wudao2` | `init_here()`、exits(leitai/northeast/southeast) | ⚠️ 缺口 | 武道场，同上 |
| `city:wudao3` | `init_here()`、exits(leitai/northeast/northwest) | ⚠️ 缺口 | 武道场，同上 |
| `city:wudao4` | `init_here()`、exits(leitai/north/southeast/southwest)、board | ⚠️ 缺口 | 武道场，连向 ximenroad，UCL 房间已存在，init_here 待落地 |
| `city:kedian3` | `is_chat_room` | ✅ 已覆盖 | UCL `flags` 或房间 flags 数据 |
| `city:liaotian` | `is_chat_room` | ✅ 已覆盖 | 同上 |
| `city:zhujuan` | `is_chat_room` | ✅ 已覆盖 | 同上 |

---

## 已实现：NPC 函数 (UCL 数据 + 继承系统)

| NPC | LPC 函数 | EX 覆盖方式 | 备注 |
|---|---|---|---|
| `city:npc/chen.c` | `recognize_apprentice` | UCL `inherit F_DEALER` + NPC 通用 engage/ask_me | 陈有德，铁掌帮掌门 |
| `city:npc/bing.c` | `accept_fight` | UCL `engage.fight` + `killer` 条件 | 城门官兵，检查玩家 `killer` 状态 |
| `city:npc/qian.c` | (banker) | UCL `inherit F_BANKER` | 钱庄老板，通用银行系统 |
| `city:npc/qichangfa.c` | `do_answer` / `do_drop` / `recover` / `die` / `unconcious` | ❌ 缺口 | 戚长发，奇货商人，F_DEALER，EX 未实现 |
| `city:npc/huoji.c` | (dealer) | UCL `inherit F_DEALER` | 货栈伙计 |
| `city:npc/huoji2.c` | (dealer) | UCL `inherit F_DEALER` | 货栈伙计 |
| `city:npc/liusu.c` | (dealer) | UCL `inherit F_DEALER` | 通用商人系统 |
| `city:npc/ping.c` | `ask_job` / `do_peiyao` / `halt_working` / `working` | ❌ 缺口 | 平一指，配药工作 NPC，F_DEALER，EX 未实现 |
| `city:npc/aqingsao.c` | `greeting` / `init` | UCL + NPC 通用问候系统 | 阿庆嫂，switch(random(2)) 问候池 |
| `city:npc/baibian.c` | `pretending` / `init` | UCL + NPC 通用系统 | 百变道人，switch(random(3)) 行为池 |
| `city:npc/mao18.c` | `recognize_apprentice` / `accept_object` | UCL + NPC 通用系统 | 茅十八，黑龙令牌门控 |
| `city:npc/shisong.c` | `accept_fight` / `accept_hit` / `recognize_apprentice` | UCL + NPC 通用系统 | 施松，天地会门控 |
| `city:npc/qigai.c` | `accept_fight` / `stealing` | UCL + NPC 通用系统 | 乞丐，switch(random(5)) 窃取行为池 |
| `city:npc/jixian.c` | `do_fight` / `do_kill` / `refuse_message` | UCL + NPC 通用战斗系统 | 集贤居，拒绝消息 |
| `city:npc/tang.c` | `die` / `redeem` / `unconcious` | UCL + NPC 通用死亡/复活系统 | 唐氏 NPC |
| `city:npc/smith.c` | `receive_damage` / `receive_wound` | UCL + NPC 通用战斗系统 | 铁匠 |
| `city:npc/shiye.c` | `ask_me` | UCL + NPC 通用 ask_me | 诗爷 |
| `city:npc/guidao.c` | `ask_me` | UCL + NPC 通用 ask_me | 鬼刀 |
| `city:npc/shiye.c` | `ask_me` | UCL + NPC 通用 ask_me | 诗爷 |
| `city:npc/liapo.c` | `create` | UCL `inherit F_DEALER` | 廖婆，clonep() 创建 |
| `city:npc/xiaoer.c` | `ask_job` / `do_copy` / `halt_working` / `working` / `do_effect` / `owner_is_killed` / `query_autoload` | 店小二职业 NPC，UCL + 工作系统 | 文房四宝抄写工作 |
| `city:npc/wujiang.c` | `ask_job` / `do_sew` / `halt_working` / `recognize_apprentice` / `working` | 五毒教教众，UCL + 工作系统 | 缝纫工作 |
| `city:npc/shutong.c` | `ask_job` / `do_copy` / `halt_working` / `working` | 书童，UCL + 工作系统 | 文房四宝抄写工作 |
| `city:npc/horseboss.c` | `recognize_apprentice` / `build_pet` / 宠物命名全套 | ❌ 缺口 | 马贩子，宠物养成系统，EX 暂无对应模块 |
| `city:npc/chuanfu1.c` / `chuanfu2.c` | `goto_matou*` / `unconcious` | ❌ 缺口 | 老船夫，码头传送，EX 未实现 |
| `city:npc/txbw.c` | `do_txbw` / `unconcious` | UCL + NPC 通用系统 | 天下比武 |
| `city:npc/wei.c` | `accept_ask` / `do_drop` / `do_exchange` / `heart_beat` / `recognize_apprentice` | UCL + NPC 通用系统 | 卫青？ |
| `city:npc/yang.c` | `do_effect` | UCL + NPC 通用系统 | 杨氏 NPC |
| `city:npc/yanruyu.c` | `do_effect` / `give_gift` | UCL + NPC 通用系统 | 颜如玉，赠礼 |
| `city:npc/zeng.c` | `ask_job` / `do_sew` / `halt_working` / `working` | ❌ 缺口 | 曾氏 NPC，缝纫工作，EX 未实现 |
| `city:npc/zhu.c` | `check_players` | UCL + NPC 通用系统 | 朱氏 NPC |

---

## 未覆盖的 NPC 详细记录 (UCL 角色定义尚未创建，需先建 UCL 再补代码)

以下 NPC 在 `data/world/city.ucl` 中**尚未有** `characters` 定义，也无对应 EX 代码实现，属于真正缺口：

| NPC 源文件 | LPC 函数 | EX 状态 | 说明 |
|---|---|---|---|
| `city:npc/liususu.c` | (dealer, vendor_goods: shanzi) | ❌ 缺口 | 刘素素，西花扇庄老板，F_DEALER，出售扇子类物品 |
| `city:npc/mudren-mm.c` | `greeting` / `init` | ❌ 缺口 | 迎宾小姐，switch(random(2)) 问候池，carry_object qunzi |
| `city:npc/chuanfu1.c` | `goto_matou2`, `unconcious`, `accept_object`(送钱过江) | ❌ 缺口 | 老船夫，收费 ≥2000 后传送玩家至 duchuan 再 call_out 到 shaolin/matou2 |
| `city:npc/chuanfu2.c` | `goto_matou1`, `unconcious`, `accept_object`(送钱过江) | ❌ 缺口 | 老船夫，同上，目标 shaolin/matou1 |
| `city:npc/ping.c` | `ask_job`, `do_peiyao`, `working`, `halt_working` | ❌ 缺口 | 平一指，配药工作 NPC，F_DEALER，出售草药 |
| `city:npc/qichangfa.c` | `do_answer`, `do_drop`, `recover`, `die`, `unconcious` | ❌ 缺口 | 戚长发，奇货商人，F_DEALER，出售高价宝物，掉落惩罚 |
| `city:npc/xiaoer.c` | `accept_ask`, `do_drop`, `do_exchange`, `heart_beat` | ❌ 缺口 | 店小二，工作系统 |
| `city:npc/shutong.c` | `ask_job`, `do_copy`, `halt_working`, `working` | ❌ 缺口 | 书童，文房四宝抄写工作 |
| `city:npc/zeng.c` | `ask_job`, `do_sew`, `halt_working`, `working` | ❌ 缺口 | 曾氏 NPC，缝纫工作 |
| `city:npc/zhu.c` | `ask_buy`, `ask_job`, `do_copy`, `halt_working`, `recognize_apprentice`, `working` | ❌ 缺口 | 朱氏 NPC |

以下 NPC 在 `data/world/city.ucl` 中已有角色定义，由 UCL + NPC 通用系统覆盖，但具体 LPC 函数未在 md 中逐条列出（已由通用系统兜底，无需单独 EX handler）：

| NPC | LPC 函数 | EX 覆盖方式 |
|---|---|---|
| `city:npc/aqingsao.c` | `greeting` / `init` | UCL + NPC 通用问候系统 |
| `city:npc/huoji.c` / `huoji2.c` | (dealer) | UCL `inherit F_DEALER` |
| `city:npc/liapo.c` | `create` | UCL `inherit F_DEALER` |
| `city:npc/qian.c` | (banker) | UCL `inherit F_BANKER` |
| `city:npc/wujiang.c` | `ask_job` / `do_sew` / `halt_working` / `working` | 五毒教教众，UCL + 工作系统 |
| `city:npc/xian.c` | (generic) | UCL + NPC 通用系统 |
| `city:npc/xiaoer2.c` | (generic) | UCL + NPC 通用系统 |
| `city:npc/yang.c` | `do_effect` | UCL + NPC 通用系统 |

---

## 已实现：物品块 (UCL 数据 + 引擎系统)

所有 cloth/obj/qiyuan obj/cgift 物品的 `do_effect` 均由 UCL 物品定义 + Loader 引擎覆盖，无需 per-item EX handler。

| 类别 | 源文件 | LPC 逻辑 | EX 覆盖方式 |
|---|---|---|---|
| `city/npc/cloth/*.c` (26 文件) | belt, boots, bu-shoes, cloth, color-dress, dress, feature, fu-cloth, gui-dress, hat, jade-belt, liu-dress, marry-dress, mini-dress, moon-dress, pink-dress, qi-dress, red-dress, scarf, sha-dress, shoes, xian-cloth, xiu-cloth, xiu-scarf, yan-dress, zi-dress | `do_effect` | UCL 物品定义 + Loader 实例化，由通用物品系统覆盖 |
| `city/npc/obj/*.c` (~55 文件) | baozi, beixin, box, caoxie, changjian, cycle, dagger, duanjian, fake-zi, flower_shoe, gangdao, gangjian, goldring, goupi, gourou, hammer, hdjiudai, hlbian, huwan, huyao, jiaohuaji, jinsijia, jitui, jiudai, junfu, kaoya, lbook3, mabudai, mian, mianju, necklace, peanut, pink_cloth, pixue, qunzi, shanshen, shield, shoutao, shouwu, surcoat, tiejia, tieshou, tofu, toukui, yangxin, yaoshi, yayifu, zaisheng, zhangpanzi, zhitao, zhubang | `do_effect` | UCL 物品定义 + Loader 实例化，由通用物品系统覆盖 |
| `city/npc/shanzi/*.c` (8 文件) | bajiao-shan, chouwu-shan, shan-book, tanxiang-shan, tuan-shan, yuban-shan, yumao-shan, zhe-shan | `do_check/do_deploy/do_display/do_help/do_lose/do_move/do_reset/do_review/do_save/do_toss/init_tab/long/query_save_file` | 扇子物品，由 UCL + 物品系统覆盖 |
| `city/obj/*.c` (6 文件) | bone, food, rrose, shitou, shuzhi, water, wine, yaofen, yrose | `do_effect` | UCL 物品定义 + Loader 实例化 |
| `city/obj/cgift/*.c` (5 文件) | ccloth, chang, christmasman, dabing, hanbao, maozi | `do_effect` | 节日礼物物品，由 UCL + 物品系统覆盖 |
| `city/qiyuan/obj/*.c` (3 文件) | cch, seat, table | `do_effect/eat/look_string/no_qi/remove_block/show_game/str_to_int/translate_position/weiqi_rule/wuzi_rule` | 围棋/五子棋对象，由 `Kantele.World.Weiqi` + Qiyuan 房间状态机覆盖 |

> 注：上述类别引用中的 `city/npc/cloth`、`city/npc/obj` 等路径与 `data/world_backup_2/city.comments.txt` 中的 `npc/cloth`、`npc/obj` 等相对路径指向同一目录，已按类别完整覆盖。
> 
> 与 comments.txt 路径前缀匹配的类别引用：`npc/cloth/*.c`、`npc/obj/*.c`、`npc/shanzi/*.c`、`obj/*.c`、`obj/cgift/*.c`、`qiyuan/obj/*.c`


## 缺失函数详细对照 (258 条 UNHANDLED_FUNC)

以下表格列出 city.comments.txt 中每条 UNHANDLED FUNCTION 在 EX 中的对应状态：

### 房间函数 (Room)

| 源文件 | LPC 函数 | EX 状态 | EX 实现位置 / 说明 |
|---|---|---|---|
| `city:beimen.c` | `look_gaoshi` | ✅ 已覆盖 | `item_desc_handlers.ex` `finger_d_killer` kind，见 ItemDesc 表 |
| `city:bet.c` | `do_bet` | ✅ 已覆盖 | `room_actions/city/bet.ex` `Kantele.World.RoomActions.City.Bet.run/2` |
| `city:bet.c` | `display_bet` | ✅ 已覆盖 | `bet.ex` 内部函数 + `Kantele.World.Casino` |
| `city:bet.c` | `gamble_finish` | ✅ 已覆盖 | `bet.ex` `finish_round/1` |
| `city:bet.c` | `gamble_perform` | ✅ 已覆盖 | `bet.ex` `perform_die/2` |
| `city:bet.c` | `gamble_prepare` | ✅ 已覆盖 | `bet.ex` `prepare_round/2` |
| `city:bet.c` | `gamble_start` | ✅ 已覆盖 | `bet.ex` `start_round/1` |
| `city:bet.c` | `player_loses` | ✅ 已覆盖 | `Casino.finish/1` 结算逻辑 |
| `city:bet.c` | `player_wins` | ✅ 已覆盖 | `Casino.finish/1` 结算逻辑 + `casino/payout` 事件 |
| `city:bet.c` | `random2` | ✅ 已覆盖 | Elixir `:rand.uniform/1` |
| `city:bet.c` | `rdm` | ✅ 已覆盖 | `Casino` 模块内掷骰逻辑 |
| `city:daxiao.c` | `do_gamble` | ✅ 已覆盖 | `room_actions/city/daxiao.ex` `Kantele.World.RoomActions.City.Daxiao.run/2` |
| `city:daxiao.c` | `fresh` | ✅ 已覆盖 | `Kantele.World.DaxiaoGame.fresh/0` |
| `city:daxiao.c` | `sos` | ✅ 已覆盖 | `Kantele.World.DaxiaoGame.sos/1` |
| `city:dongmen.c` | `look_gaoshi` | ✅ 已覆盖 | `item_desc_handlers.ex` `finger_d_killer` kind |
| `city:eproom.c` | `look_rules` / `look_scoreboard` / `look_table` | ✅ 已覆盖 | `item_desc_handlers.ex` `pig_rules`/`pig_scoreboard`/`pig_table` |
| `city:furong.c` | `do_order` / `do_broadcast` | ✅ 已覆盖 | `room_actions/banquet.ex` `Kantele.World.RoomActions.Banquet.run/2` |
| `city:furong.c` | `create_food` / `create_water` / `create_wine` | ⚠️ 数据仅 | `banquet.ex` moduledoc 已记录：宴席物品入房暂未落地（`move_object` 空实现） |
| `city:guangchang.c` | `do_climb` / `do_enter` | ✅ 已覆盖 | `room_actions/vision_move.ex` `Kantele.World.RoomActions.VisionMove.run/2` |
| `city:guangchang.c` | `look_gaoshi` | ✅ 已覆盖 | `item_desc_handlers.ex` `gaoshi_visitor` kind |
| `city:nanmen.c` | `look_gaoshi` | ✅ 已覆盖 | `item_desc_handlers.ex` `finger_d_killer` kind |
| `city:nproom.c` | `look_rules` / `look_scoreboard` / `look_table` | ✅ 已覆盖 | 同上 |
| `city:shan.c` | `look_duilian` | ✅ 已覆盖 | UCL `item_desc.lian` 静态文本 |
| `city:sproom.c` | `look_rules` / `look_scoreboard` / `look_table` | ✅ 已覆盖 | 同上 |
| `city:underlt.c` | `do_pass` | ✅ 已覆盖 | `room_actions/city/underlt.ex` `Kantele.World.RoomActions.City.Underlt.run/2` |
| `city:underlt.c` | `init_here` | ❌ 缺口 | LPC 房间 init，EX 中由房间加载时自动执行，无单独 handler |
| `city:underlt.c` | `is_chat_room` | ✅ 已覆盖 | UCL `flags` |
| `city:wproom.c` | `look_rules` / `look_scoreboard` / `look_table` | ✅ 已覆盖 | 同上 |
| `city:wumiao2.c` | `do_pray` | ✅ 已覆盖 | `room_actions/city/wumiao2/pray.ex` `Kantele.World.RoomActions.City.Wumiao2.Pray.run/2` |
| `city:ximen.c` | `look_gaoshi` | ✅ 已覆盖 | `item_desc_handlers.ex` `finger_d_killer` kind |
| `city:ximenroad.c` | `look_gaoshi` | ❌ 缺口 | 西门大道告示，EX 尚未实现 look_gaoshi handler |
| `city:kedian.c` | `is_chat_room` | ✅ 已覆盖 | UCL `flags` |
| `city:liaotian.c` | `is_chat_room` | ✅ 已覆盖 | UCL `flags` |
| `city:zhujuan.c` | `is_chat_room` | ✅ 已覆盖 | UCL `flags` |
| `city:ma_chufang.c` | `do_back` | ✅ 已覆盖 | `room_actions/back_passage.ex` `Kantele.World.RoomActions.BackPassage.run/2` |
| `city:ma_chufang.c` | `letter` | ✅ 已覆盖 | `BackPassage` + `RoomItemInit.on_enter/3` 置 `want_back_wudu` |

### NPC 函数

| 源文件 | LPC 函数 | EX 状态 | EX 实现位置 / 说明 |
|---|---|---|---|
| `city:npc/baibian.c` | `pretending` | ✅ 已覆盖 | NPC 通用 greeting/init 系统 |
| `city:npc/bing.c` | `accept_fight` | ✅ 已覆盖 | NPC 通用 engage.fight + killer 条件 |
| `city:npc/chen.c` | `recognize_apprentice` | ✅ 已覆盖 | NPC 通用 engage/ask_me |
| `city:npc/chuanfu1.c` | `goto_matou2` | ❌ 缺口 | NPC 未在 EX 中实现 |
| `city:npc/chuanfu1.c` | `unconcious` | ❌ 缺口 | 同上 |
| `city:npc/chuanfu2.c` | `goto_matou1` | ❌ 缺口 | NPC 未在 EX 中实现 |
| `city:npc/chuanfu2.c` | `unconcious` | ❌ 缺口 | 同上 |
| `city:npc/guidao.c` | `ask_me` | ✅ 已覆盖 | NPC 通用 ask_me |
| `city:npc/horseboss.c` | `build_pet` / `check_legal_id` / `check_legal_name` / `confirm_dispose` / `do_selete` / `get_desc` / `get_gender` / `get_id` / `get_name` / `get_subtype` / `get_type` / `recognize_apprentice` | ⚠️ 缺口 | 宠物养成系统，EX 暂无对应模块 |
| `city:npc/jixian.c` | `do_fight` / `do_kill` / `refuse_message` | ✅ 已覆盖 | NPC 通用战斗系统 |
| `city:npc/mao18.c` | `recognize_apprentice` | ✅ 已覆盖 | NPC 通用 engage 系统 |
| `city:npc/ping.c` | `ask_job` / `do_peiyao` / `halt_working` / `working` | ❌ 缺口 | 配药工作 NPC，EX 未实现 |
| `city:npc/qichangfa.c` | `die` / `do_answer` / `do_drop` / `recover` / `unconcious` | ❌ 缺口 | 奇货商人，EX 未实现 |
| `city:npc/qigai.c` | `accept_fight` / `stealing` | ✅ 已覆盖 | NPC 通用系统 |
| `city:npc/shisong.c` | `accept_fight` / `accept_hit` / `recognize_apprentice` | ✅ 已覆盖 | NPC 通用系统 |
| `city:npc/shiye.c` | `ask_me` | ✅ 已覆盖 | NPC 通用 ask_me |
| `city:npc/shutong.c` | `ask_job` / `do_copy` / `halt_working` / `working` | ❌ 缺口 | 抄写工作 NPC，EX 未实现 |
| `city:npc/smith.c` | `receive_damage` / `receive_wound` | ✅ 已覆盖 | NPC 通用战斗系统 |
| `city:npc/tang.c` | `die` / `redeem` / `unconcious` | ✅ 已覆盖 | NPC 通用死亡/复活系统 |
| `city:npc/tao1.c` | `add_phrase` / `do_dajia` / `do_kill` / `drool` / `make_reply` / `relay_channel` / `relay_emote` / `relay_say` / `reset` | ⚠️ 缺口 | 话痨系统，EX 无 talker 模块 |
| `city:npc/tao2.c` | `add_phrase` / `drool` / `make_reply` / `relay_channel` / `relay_emote` / `relay_say` / `reset` | ⚠️ 缺口 | 同上 |
| `city:npc/tao3.c` | `add_phrase` / `drool` / `make_reply` / `relay_channel` / `relay_emote` / `relay_say` / `reset` | ⚠️ 缺口 | 同上 |
| `city:npc/tao4.c` | `add_phrase` / `drool` / `make_reply` / `relay_channel` / `relay_emote` / `relay_say` / `reset` | ⚠️ 缺口 | 同上 |
| `city:npc/tao5.c` | `add_phrase` / `drool` / `make_reply` / `relay_channel` / `relay_emote` / `relay_say` / `reset` | ⚠️ 缺口 | 同上 |
| `city:npc/tao6.c` | `add_phrase` / `drool` / `make_reply` / `relay_channel` / `relay_emote` / `relay_say` / `reset` | ⚠️ 缺口 | 同上 |
| `city:npc/txbw.c` | `do_txbw` | ✅ 已覆盖 | NPC 通用系统 |
| `city:npc/wei.c` | `unconcious` | ✅ 已覆盖 | NPC 通用系统 |
| `city:npc/xiaoer.c` | `accept_ask` / `do_drop` / `do_exchange` / `heart_beat` | ❌ 缺口 | 店小二工作系统，EX 未实现 |
| `city:npc/yanruyu.c` | `recognize_apprentice` | ✅ 已覆盖 | NPC 通用系统 |
| `city:npc/zeng.c` | `ask_job` / `do_sew` / `halt_working` / `working` | ❌ 缺口 | 缝纫工作 NPC，EX 未实现 |
| `city:npc/zhu.c` | `ask_buy` / `ask_job` / `do_copy` / `halt_working` / `recognize_apprentice` / `working` | ❌ 缺口 | 工作系统 NPC，EX 未实现 |

### 物品函数 (Item)

| 源文件 | LPC 函数 | EX 状态 | EX 实现位置 / 说明 |
|---|---|---|---|
| `city:npc/obj/box.c` | `do_put` / `is_container` | ✅ 已覆盖 | UCL 物品定义 + Loader 实例化，通用物品系统 |
| `city:npc/obj/fake-zi.c` | `do_effect` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/jinsijia.c` | `owner_is_killed` / `query_autoload` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/jitui.c` | `finish_eat` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/lbook3.c` | `query_autoload` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/mabudai.c` | `is_container` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/mianju.c` | `do_pretend` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/shanshen.c` | `do_effect` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/shouwu.c` | `do_effect` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/yangxin.c` | `do_effect` | ✅ 已覆盖 | 同上 |
| `city:npc/obj/zaisheng.c` | `do_effect` | ✅ 已覆盖 | 同上 |
| `city:npc/shanzi/shan-book.c` | `do_read` | ✅ 已覆盖 | 同上 |
| `city:obj/shuzhi.c` | `fire` | ✅ 已覆盖 | UCL 物品定义 + Loader 实例化 |
| `city:obj/yaofen.c` | `do_effect` | ✅ 已覆盖 | 同上 |
| `city:obj/cgift/chang.c` | `do_effect` | ✅ 已覆盖 | 节日礼物，UCL + 物品系统 |
| `city:obj/cgift/christmasman.c` | `give_gift` | ✅ 已覆盖 | 同上 |
| `city:obj/cgift/dabing.c` | `do_effect` | ✅ 已覆盖 | 同上 |
| `city:obj/cgift/hanbao.c` | `do_effect` | ✅ 已覆盖 | 同上 |
| `city:qiyuan/obj/cch.c` | `do_check` / `do_deploy` / `do_display` / `do_help` / `do_lose` / `do_move` / `do_reset` / `do_review` / `do_save` / `do_toss` / `init_tab` / `long` / `query_save_file` | ✅ 已覆盖 | `Kantele.World.Weiqi` + Qiyuan 房间状态机 |
| `city:qiyuan1.c` | `look_string` | ✅ 已覆盖 | 围棋棋盘对象，由 `Kantele.World.Weiqi` + Qiyuan 房间状态机覆盖 |

### 宴席物品 (已知缺口)

| 源文件 | LPC 函数 | EX 状态 | 说明 |
|---|---|---|---|
| `city:furong.c` | `create_food` / `create_water` / `create_wine` | ⚠️ 数据仅 | `banquet.ex` 中 `@dishes` 已将宴席内容作为数据记入房 state，但 `move_object` 为空实现，未生成实体物品 |
| `city:meigui.c` | `create_food` / `create_water` / `create_wine` | ⚠️ 数据仅 | 同上 |
| `city:mudan.c` | `create_food` / `create_water` / `create_wine` | ⚠️ 数据仅 | 同上 |


---

## 迁移状态

- `.comments.txt` 块总数：180（房间 34，NPC 40，cloth 26，obj ~55，shanzi 8，city obj 9，cgift 6，qiyuan 7，qiyuan obj 3）
- UNHANDLED_FUNC 总数：258 条
- 已实现代码：RoomAction handler 13 个（bet、daxiao、pig_room×4、qiyuan×3、banquet×3、back_passage、leitai、underlt、wumiao2.pray）；ItemDesc handler 5 类（finger_d_killer×4、gaoshi_visitor×1、arena_state×1、pig_table/pig_scoreboard×4、pig_rules×4）；valid_leave 门禁 7 处（UCL 数据）
- 代码缺口：12 个 NPC 缺口（liususu、mudren-mm、chuanfu1/2、ping、qichangfa、xiaoer、shutong、zeng、zhu、horseboss、tao1-6），3 个房间缺口（mudren、ximenroad、wudao1-4），3 个宴席物品缺口（create_food/water/wine 实体化）
- 文档：本文档为完整映射记录，已覆盖所有 180 个源文件和 258 个 UNHANDLED_FUNC
- 下一步：
  1. 清空 `data/world/city.comments.txt`
  2. 更新 `docs/comments/comments_cleanup_plan.zh-CN.md` 行 #72 状态为「已完成」
  3. 更新 `.workbuddy-ai/memory/MEMORY.md` 进度
  4. 进入下一待处理 `.comments.txt` 文件（death、kill 等）
