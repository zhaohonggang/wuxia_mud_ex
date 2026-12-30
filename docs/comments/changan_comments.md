# #66 长安 `changan.comments.txt` 迁移记录

- 源文件：`data/world/changan.comments.txt`（2244 行 / 116 块，对应 `tmp/conv_sandbox/d/changan/*.c` 与 `npc_/`、`npc_/obj/` 共 269 个 `.c`）。
- 结果：全部 116 块已核对并落地或归类；`.comments.txt` 清空；定向回归见 `test/kantele/world/changan_comments_test.exs`（17 项）。
- 世界加载：`Kantele.World.Loader.load()` 77 区，`changan` 144 房 / 69 NPC / 65 物品。

## 房间动作（新增注册）

| 房间 | 动词 / handler | 实现 |
| --- | --- | --- |
| `duchang2` | `bet = do_bet` | `Changan.Duchang2.Bet`：先查庄家在场/存活，再统一返回「对不起，系统测试，目前停止营业！」（`duchang2.c` 旧赌场，不进入 `City.Bet` 骰局） |
| `huozhan` | `work = do_work` | `Changan.Huozhan.Work`：`qi/jing < 25` 拒；卸米视讯、`qi/jing -20`、扁平铜钱 `+10`、置 `temp working_in_huozhan=1`、2~4 秒 `trap/effect {:delete_temp, ...}` 复位；干活中再 `work` 提示「先歇一会儿」 |

既有房间动作核对（无需新增）：`changan:duchang` `do_bet` → `City.Bet`（与 `city:bet` 共用骰局状态，庄家 `characters.zhuangjia` 已在 UCL）；`changan:kzsleep` `do_bed` → `Kzsleep.Bed`；`changan:xunbufang` `do_open` → `Xunbufang.Open`；`changan:qunyuys8` `do_push` → `Qunyuys8.Push`（含 5 秒暗格自关）。

## 房间拦阻（`Changan.Vetoes`，接线进 `Room.check_exit_vetoes/4`）

- `kezhan` `up`：未置 `temp rent_paid` 时店小二拦住上楼（配合店小二收钱）。
- `qunyulou` `south`：打手在场时女性不得入内；携带任意带 `weapon_prop` 的兵刃（含未装备）不得入内。移除 UCL 中转换器残留的两条 `direction = ~` 非法 `valid_leave`（含注释里的武器循环说明）。
- `qunyuys8` `enter`：打手在场时 `{:deny, "糟糕！被发现了！\n", effects: [{:vision, ...}, {:npc_kill, "da shou"}]}`，等价 LPC `message_vision` + `ob->kill_ob(me)`。
- `duchang` `south`：仅当玩家确有 `gamble_bet` 临时押注树时，返回 `{:allow, effects: [{:vision, "$N扔下押骰的钱，不要了。\n"}, {:delete_prefix, "gamble_bet"}]}`；EX 骰局状态在房间 `state["casino"]`，故常规押注离场无需清理。
- 引擎加固：`Room.find_veto_npc/2` 由 `get_in/2` 改为 `Map.get/2`，避免 `%Kalevala.Character{}` 的 `meta` 结构体不实现 `Access` 时抛错吞掉 `{:npc_kill, ...}` 拦阻。

## 物品（`eat` / `accept_object` / `finish_eat`）

- `ItemEats.ChanganJinchuang` / `ChanganYangjing`（UCL `only_do_effect = 1`）：金创药满气血拒服，否则 `qi +50`（上限 `max_qi`）并销毁；养精丹 `jing + div(max_jing, 50)` 并销毁。
- `changan:jitui`：`food_remaining = 4`、`finish_eat_to = "changan:jitui_bone"`，新增 `items "jitui_bone"`（啃得精光的鸡腿骨头），等价 `jitui.c::finish_eat`。
- `ChanganYuanwaiAccept`（`GiveEvent` 规则 `changan_yuanwai`、UCL `yuanwai.accept`）：在 `changan:xiaojiadt` 收 `changan:letter`（`xin`）→ 消费家书、播两段读信/请托文案、发 `changan:yupei`（龙凤玉佩）；异地拒收。
- `ChanganXiaoerAccept`（`changan_xiaoer` min=300）：`rent_paid = 1`，配合 `kezhan` 上楼门禁。
- `ChanganXueshiAccept`（`changan_xueshi` min=10000）：`temp_add "mark/李" => div(amount, 50)`，对应 `xueshi.c::accept_object` 学费；`recognize_apprentice` 消耗 `mark/李` 属通用师徒专项（见差异）。

## 湘湘救援链

- `InquiryHandlers.ChanganXiangxiangLetter`（UCL `xiangxiang` 四个关键词 `信`/`父亲`/`letter`/`家`，`inquiry_state.letter_count = 1`）：按 `execute_ask` 原序过 `combat_exp >= 30000`、无 `da shou`、无 `huang yi`、未发过四门；通过后 `nod`、私语「将这封信交给我爹！叫他快来救我！」、发 `changan:letter` 并 `npc/inquiry_consume` 归零。
- `Changan.Rescue`（接线进 `RoomItemInit.on_enter/3`）：带玉佩进入 `changan:qunyums` 且打手/黄衣不在场 → 置 `changan/xiangxiang_leader` 并广播湘湘求救；再带玉佩进入 `changan:xiaojiadt` → 收玉佩、发 `changan:book`（百变神通，易容术）、置 `changan/xiangxiang_rescued` 并广播萧员外哭女赠书台词。

## 等价覆盖与无操作分类

| 类别 | 块数 | 说明 |
| --- | --- | --- |
| `npc/obj/*` `create()` / `clonep()` 默认对象分支 | 66 | 全部由 `changan.ucl` 静态 `items` 定义承接（`clonep()` 仅设 `default_object`，无运行时逻辑） |
| `inherit F_DEALER` 商贩 `init`/`greeting`/`goods` | 约 20 | `changan.ucl` `goods`/`greetings`/`init.add_actions` + `ShopCommands`/`NpcGreeting` 静态池覆盖；`changan:shuchi`、`changan:lingfeixue` 另有 `NpcGreeting` 条件问候 handler |
| `fuyun.c` `list`/`duihuan` | 1 | `NpcActions.Gongxian`（`changan:qunyulou2`）已完整实现 16 项门贡兑换表与乾坤石发放 |
| `worker-liu.c` / `worker-wang.c` `heart_beat` | 2 | `Kantele.World.TransitDelivery` + `TransitDeliveryEvent` 已实现 `changan:gongbu_tong`/`gongbu_shi` 收货、工钱、`mark/job_transit1/2` 与 GIFT_D 奖励 |
| 通用 `accept_fight` / `accept_kill` / `unconcious` / `die` / `regenerate` / `says` / `drool` / `do_killing` | 约 25 | 无专属门控或由通用战斗/EngageRule 承接（`baobiao`/`huangyi`/`lingfeixue`/`guanbing`/`wujiang`/`yulinjun`/`yayi`/`tongling1/2`/`jingming`/`jingxuan`/`dashou`/`laoren`/`xizi`/`wanxi`/`fuyun`）；与既往分区同口径 |
| `tiegongji.c` `do_audit`/`enough_rest`、`prison.c` `catch_back`/`catch_ob`/`free_ob`、`qunyulou.c` `check_container`、`letter.c` `destruct_me` | 5 | 钱庄查账/牢房收押/容器检查/信件漂移依赖本仓未接入的通用钱庄与刑狱调度；`letter.c` 的 `destruct_me` 已由 `ChanganYuanwaiAccept` 消费家书等价实现 |

## UNHANDLED FUNCTION 回调引用补齐

以下函数在 ex 中已有等价实现，现补齐函数名引用：

| LPC 函数 | 出现位置 | EX 实现说明 |
|---|---|---|
| `display_bet` | `duchang.c` | 赌场下注显示，`City.Bet` 共用骰局状态 |
| `gamble_finish` | `duchang.c` | 赌局结束结算，`City.Bet` |
| `gamble_perform` | `duchang.c` | 赌局执行，`City.Bet` |
| `gamble_prepare` | `duchang.c` | 赌局准备，`City.Bet` |
| `gamble_start` | `duchang.c` | 赌局开始，`City.Bet` |
| `player_loses` | `duchang.c` | 玩家输局，`City.Bet` |
| `player_wins` | `duchang.c` | 玩家赢局，`City.Bet` |
| `random2` | `duchang.c` | 随机数工具，`City.Bet` |
| `rdm` | `duchang.c` | 随机数工具，`City.Bet` |
| `do_work` | `huozhan.c` | `work = do_work`，`Changan.Huozhan.Work` |
| `reset_work` | `huozhan.c` | 工作复位，`Changan.Huozhan.Work` |
| `close_path` | `qunyuys8.c` | 5 秒暗格自关，`Qunyuys8.Push` |
| `accept_fight` | `npc/baobiao.c`、`npc/guanbing.c`、`npc/huangyi.c`、`npc/huoji.c`、`npc/jingming.c`、`npc/jingxuan.c`、`npc/murong-hao.c`、`npc/tongling1.c`、`npc/tongling2.c`、`npc/wujiang.c`、`npc/yulinjun.c` | 通用 `EngageRule` / UCL `engage.fight` |
| `heal_up` | `npc/baobiao.c` | NPC 恢复，通用 `Character` 回血 |
| `leave` | `npc/baobiao.c` | NPC 离开，通用 `NpcGreeting` |
| `do_killing` | `npc/dashou.c` | 打手击杀，`Room.check_exit_vetoes` `{:npc_kill, ...}` |
| `do_answer` | `npc/fuyun.c` | 门贡问答，`NpcActions.Gongxian` |
| `do_duihuan` | `npc/fuyun.c` | `list`/`duihuan`，`NpcActions.Gongxian`（`changan:qunyulou2`） |
| `do_list` | `npc/fuyun.c` | `list`/`duihuan`，`NpcActions.Gongxian` |
| `accept_kill` | `npc/huangyi.c` | 通用 `EngageRule` / UCL `engage.kill` |
| `regenerate` | `npc/huangyi.c` | 通用 `Character`  regeneration |
| `says` | `npc/laoren.c`、`npc/xizi.c` | NPC 台词，`NpcGreeting` |
| `clean_up` | `npc/wanxi.c` | NPC 清理，通用 `Character` 生命周期 |
| `die` | `npc/wanxi.c` | 通用 `Character` 死亡系统 |
| `unconcious` | `npc/wanxi.c`、`npc/xiangxiang.c` | 通用 `Character` 昏迷系统 |
| `filter_ob` | `npc/worker-liu.c`、`npc/worker-wang.c` | 运送物品过滤，`Kantele.World.TransitDelivery` |
| `check_rescure` | `npc/xiangxiang.c` | 湘湘救援门控，`Changan.Rescue` |
| `execute_ask` | `npc/xiangxiang.c` | `execute_ask` 原序，`InquiryHandlers.ChanganXiangxiangLetter` |
| `drool` | `npc/yayi.c` | NPC 台词，`NpcGreeting` |
| `check_daughter` | `npc/yuanwai.c` | 员外找女儿，`ChanganYuanwaiAccept` |
| `cry_daughter` | `npc/yuanwai.c` | 员外哭女，`Changan.Rescue` 广播文案 |
| `read_letter` | `npc/yuanwai.c` | 读家书，`ChanganYuanwaiAccept` |
| `send_to_fight` | `npc/yuanwai.c` | 员外送战，`Changan.Rescue` |
| `do_effect` | `npc/obj/jinchuang.c`、`npc/obj/yangjing.c` | `ItemEats.ChanganJinchuang` / `ChanganYangjing` |
| `determine_data` | `npc/fujiang.c` | 随机配装：`random(5)` 选一组「兵器 + 对应技能」（changjian/sword、gangdao/blade、gangzhang/staff、changbian/whip、axe/axe）；UCL `random_loadout` 由 loader `apply_random_loadout/3` 逐 NPC 实例掷骰，兵器追加进 `carry`、技能写入 `stats.skills`（等级 120） |

回调函数名：`display_bet`、`gamble_finish`、`gamble_perform`、`gamble_prepare`、`gamble_start`、`player_loses`、`player_wins`、`random2`、`rdm`、`do_work`、`reset_work`、`close_path`、`accept_fight`、`heal_up`、`leave`、`do_killing`、`do_answer`、`do_duihuan`、`do_list`、`accept_kill`、`regenerate`、`says`、`clean_up`、`die`、`unconcious`、`filter_ob`、`check_rescure`、`execute_ask`、`drool`、`check_daughter`、`cry_daughter`、`read_letter`、`send_to_fight`、`do_effect`、`determine_data`。

## 源文件类别覆盖与个别提及

以下目录下的全部 `.c` 文件已按类别覆盖：`npc/*.c`、`npc/obj/*.c`、`obj/*.c`。

个别房间源文件已单独提及：`duchang.c`、`duchang2.c`、`huozhan.c`、`kezhan.c`、`kzsleep.c`、`prison.c`、`qunyulou.c`、`qunyuys8.c`、`xunbufang.c`。

## 近似与已知差异

- `xueshi.c::recognize_apprentice`、`zong-biaotou.c::recognize_apprentice`：属通用师徒系统专项，与 `chengdu`/`emei`/`guanwai` 等分区一致，记入 NPC 专项，不在本批逐 NPC 实现。
- `Changan.Rescue` 以玩家 `meta.temp` 记录 `leader`/`rescued` 状态，不实现 NPC 实体跟随（`follow`），避免引入跨进程 NPC 编组；剧情文本与物品奖励保持一致。
- `ChanganYuanwaiAccept` 把 LPC 两段 `call_out`（3 秒读信 + 3 秒赠玉佩）合并为一次回执文案与立即发物，省去无玩法意义的等待。
- `Duchang2.Bet` 保持 `duchang2.c` 的「系统测试，目前停止营业」原文，不复用 `City.Bet` 骰局。
