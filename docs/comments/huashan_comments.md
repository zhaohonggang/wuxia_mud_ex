# #64 华山 `huashan.comments.txt` 迁移记录

- 源文件：`data/world/huashan.comments.txt`（1178 行 / 57 块，全部对应 `tmp/conv_sandbox/d/huashan/*.c`）。
- LPC 源：`tmp/conv_sandbox/d/huashan` 共 110 个 `.c`（NPC 位于 `npc_/`）。
- 结果：全部 57 块已核对并落地；`.comments.txt` 清空；定向回归见 `test/kantele/world/huashan_comments_test.exs`。

## 房间动作（UCL `actions` 全量回填与注册）

| 房间 | 动词 / handler | 实现 |
| --- | --- | --- |
| `buwei2` | `move = do_move` | `Huashan.Buwei2.Move`：房间 state `hs_trigger` 幂等推桌，首推生成 `huashan:paper` |
| `chufang` | `serve = do_serve` | `Huashan.Chufang.Serve`：华山派、无饭/汤、房间 `ricewater` 默认 5、发 `huashan:rice` + `huashan:soup` |
| `jinshedong` | `climb` / `ba` / `wa` | `Huashan.Jinshedong`：爬藤至 `huashan:chaoyang`；`str>=35` 拔金蛇剑；挖 `clone_lib:jinshe1`；`had_sword`/`had_miji` 建模 LPC 单例归属，动态剑描述 `room_state_tiers` |
| `jushi` | `move|push tai`、`pick|zhai sword` | `Huashan.Jushi`：岳夫人在场、师徒/经验 20000、房间 `had_yunu` / `had_sword` |
| `jzroad5` | `use fire`、`zuan` | `Huashan.Jzroad5`：点起火折写 `marks/钻1`，`zuan` 经 `huashan:jzroad6` 后清标 |
| `kuihua_1` | `view|wang = do_look` | `Huashan.Kuihua1`：无性 + `clone_lib:kuihua1` 未领时 20 步 `call_out` 偷听链；`SingletonItems.claim/2` + `trap/effect` 发经验/潜能/阅历/袈裟 |
| `kuihua_2` | `climb = do_climb` | `Huashan.Kuihua2`：`dodge > 100` 爬上 `kuihua_1`，否则昏厥 |
| `lianhua` | `jump = do_jump` | `Huashan.Lianhua.Jump`：`qi<300` / busy / fighting 三门；`dodge<200 || str<30` 摔落损 `qi/2`，否则上 `jianzhong` |
| `lockroom1..6` | `move = do_move` | `Huashan.LockPuzzle`：六室随机 A..F 分配（`tsr_dugu-jiujian.c` 对称差 `get_result/2`），满 6 把火炬开 `huashan:s` `enter → huashan:x`，180+rand(10) 秒复位 |
| `sgyhole` / `sgyhole2..4` | `mianbi = do_mianbi`、`think = do_think` | `Huashan.Sgyhole.Mianbi`：基本剑法/祝融剑法/天外玉龙(1/15)/万剑焚云(1/10) 四处分壁领悟 |
| `sgyhole1` | `break = do_break` | 既有 `Break` 原语（武器门 + 内力 200 + 5 秒封洞） |
| `shanhongpb` | `cross`、`jump stone` | `Huashan.Shanhongpb`：`dex/2 + random(dex) < 22` 落水，跳石需 `dodge >= 240` |
| `shufang` | `zhengli = do_zhengli` | `Huashan.Shufang`：`qi -5`，`book_count` 默认 1，`1/5` 得 `clone_lib:sword_book2` |
| `stone` | `jump = do_jump` | `Huashan.Stone` → `huashan:shanhongpb` |
| `xiaolu2` | `kick` / `knock` / `push` | `Huashan.Xiaolu2.Kick`（内力 <40 断趾昏厥、<100 反噬震伤、>=100 踹开并定时自关）+ 既有 Knock/Push；`look_men` 动态牌匾 |
| `xiuxishi` | `open` / `close` | 既有 Open/Close + `DoorTimer` 300 秒强制开门与 10 秒自动关门 |
| `yunuci` | `jump cliff` | `Huashan.Yunuci`：`dex < 30` 昏厥 |
| `ziqitai` | `climb teng` | `Huashan.Ziqitai` → `jinshe:shanbi` + `start_busy(2)` |

## 房间拦阻、动态描述与初始化

- `lib/kantele/world/room_actions/huashan/vetoes.ex`（经 `Room.check_exit_vetoes/4` 接线）：
  - `bingqifang`：背包竹剑 > 1 把拒绝带走；
  - `chaopath2`：`eastup` + 施戴子在场 → 非华山派 / `combat_exp < 100000` 拒绝并播视讯；
  - `square`：高根明 `beg_huashan` 奸细喝退；
  - `laojun`：劳德诺华山剑宗 `southup` 悔意门（`beg_huashan` 放行）；
  - `xiaolu2` / `xiuxishi`：小筑 `person_inside` 增减与强制开门定时器；
  - `shandong`：`in` 附过洞文案。
- `Room.dynamic_long/3`：`huashan:shandong` 按独孤求败在场/战斗状态动态渲染。
- `ItemDescHandlers`：`huashan:xiaolu2` `look_men`、`huashan:s` `look_door`（火炬状态）、`huashan:jinshedong` `room_state_tiers`。
- `Huashan.Init`（经 `RoomItemInit.on_enter/2`）：六间巡山房写 `xunshan/<room>`；`huashan:x` 1/5 概率经 `SingletonItems.claim/2` 生成 `clone_lib:dugubook`。
- UCL 清理：移除 `bingqifang` 的非法 `condition = "j > 1"` 与 `chaopath2` 两条无方向 `valid_leave`（会锁死房间）；`clone_lib.ucl` 补 `kuihua1` 袈裟。

## NPC 移植

- `Kantele.World.NpcActions.HuashanDoctor`（`huashan:doctorroom` `accept zigong`）：男性置 `marks/自宫 = 1` 且 `gender = 无性`，`chat` 频道播报。
- `Kantele.World.InquiryHandlers.HuashanTellerForge` + `Kantele.World.HuashanTellerAccept`：李铁嘴「伪造」问询与 `accept_object` 全状态机（`marks/李[234]`、信纸销毁、5000/500/50 文分档、成功发 `huashan:letter` 手信）；`give_command.ex` / `room.ex` 透传 `from_temp_marks_li*`。
- `Kantele.World.NpcGreeting.HuashanRenYingying`：任盈盈进屋 `say` + `dex>=25 && int>=25` 私发托付并置 `marks/feng-qingyang`，10 秒后 `goway()` 结束 NPC 进程。
- 既有机制承接：`dayou` / `gao_genming` / `lao_denuo` / `feng_buping` 的 `F_GUARDER` 由 UCL `behavior = "guarded_exit"` + `Kantele.Npc.Guarder.permit_pass/1` 与 `Huashan.Vetoes` 特化门共同覆盖；`lao_denuo.relay_emote` 见 `relay_emote.ex`；`lin_pingzhi.die` 由 UCL `loot = [clone_lib:pixie_book]` 承接；`accept_fight` 由 UCL `engage.fight.accept = false` 承接。

## 近似与已知差异

- `luoyan.c::create()` 的 `random(10) > 5` 随机生成华山弟子 Feng：UCL 恒放 `huashan_feng`，对应原版可能存在的两种房间状态之一。
- `kuihua_1.c` 的 `do_talk1..20` 以 20 步 `:timer.apply_after/4` 定时链等价 LPC `call_out` 逐句偷听对话，结尾发放奖励并竞争 `SingletonItems`。
- 物品 `create()` 中 `clonep()` 分支（局部副本默认对象）由 UCL 物品定义统一承接。

## UNHANDLED FUNCTION / 源文件全量对照（v2 审查补齐）

`scripts/review_comments_migration.py huashan` 复查：57 块 / 123 条 UNHANDLED FUNCTION，其中 42 个源文件与 76 条函数未在本文档登记归属。逐条对照 LPC 与 EX 实现后补齐如下。

### 1. 未提及源文件（42 个）

| LPC 源 | 实体 | EX 落位 |
|---|---|---|
| `bingqifang.c` | 兵器房 | UCL `rooms "bingqifang"` + `RoomActions.Huashan.Vetoes`（竹剑 > 1 拒带） |
| `buwei1.c` | 有所不为轩 | UCL `rooms "buwei1"` |
| `buwei2.c` | 寝室 | UCL `rooms "buwei2"` + `RoomActions.Huashan.Buwei2.Move` |
| `chaopath2.c` | 朝阳峰小路 | UCL + `Huashan.Vetoes`（施戴子门禁）+ `Huashan.Init`（巡山标记） |
| `chufang.c` | 厨房 | UCL + `Huashan.Chufang.Serve`（`do_serve` / `reset`） |
| `jianzhong.c` | 剑冢 | UCL + `Huashan.Jianzhong.{Move,Pick,Jump}` + `ItemDescHandlers.RoomStateTiers`（`fen` / `sec_sword` / `thi_sword`） |
| `jushi.c` | 居室 | UCL + `Huashan.Jushi`（`do_move` / `do_pick` / `reset`） |
| `jzroad5.c` | 中条山密林 | UCL + `Huashan.Jzroad5`（`do_use` / `do_zuan`） |
| `kuihua_2.c` | 山崖（葵花） | UCL + `Huashan.Kuihua2`（`do_climb`） |
| `laojun.c` | 老君沟 | UCL + `Huashan.Vetoes`（剑宗悔意门） |
| `lianhua.c` | 莲花峰 | UCL + `Huashan.Lianhua.{Jump,Tiao}` + `Huashan.Init` |
| `lockroom1.c` / `lockroom2.c` / `lockroom3.c` / `lockroom4.c` / `lockroom5.c` / `lockroom6.c` | 六间石室 | UCL + `Huashan.LockPuzzle`（六室随机分配 + 对称差解谜 + 复位） |
| `sgyhole.c` | 思过崖石洞 | UCL + `Huashan.Sgyhole.Mianbi`（基本剑法石壁） |
| `sgyhole1.c` | 石洞（风清扬壁） | UCL + `Huashan.Sgyhole1.Break`（`do_break` + 5 秒封洞 `close` / `close_out`） |
| `sgyhole2.c` | 石洞（祝融剑法壁） | UCL + `Huashan.Sgyhole.Mianbi`（`do_mianbi` / `do_think`） |
| `sgyhole3.c` | 石洞（天外玉龙壁） | UCL + `Huashan.Sgyhole.Mianbi` |
| `sgyhole4.c` | 石洞（基本剑法 100..150） | UCL + `Huashan.Sgyhole.Mianbi` |
| `shaluo.c` | 莎萝坪 | UCL + `Huashan.Init`（巡山标记） |
| `shufang.c` | 华山书房 | UCL + `Huashan.Shufang`（`do_zhengli` / `reset`） |
| `siguoya.c` | 思过崖 | UCL + `Huashan.Init`（巡山标记） |
| `square.c` | 广场 | UCL + `Huashan.Vetoes`（高根明奸细喝退） |
| `stone.c` | 巨石上 | UCL + `Huashan.Stone`（`do_jump` → `shanhongpb`） |
| `tsr_room_dugu-jiujian.c` | 独孤九剑解谜房（`tsr_dugu-jiujian.c` 管理对象） | UCL `rooms` / `items "tsr_dugu_jiujian"` + `Huashan.LockPuzzle` |
| `xiaowu.c` | 林间小屋 | UCL `rooms "xiaowu"` |
| `xiuxishi.c` | 华山小筑 | UCL + `Huashan.Xiuxishi.{Open,Close}` + `Huashan.DoorTimer`（`close_men`） |
| `yuntai.c` | 云台峰 | UCL `rooms "yuntai"` |
| `yunuci.c` | 玉女祠 | UCL + `Huashan.Yunuci`（`do_jump cliff`） |
| `ziqitai.c` | 紫气台 | UCL + `Huashan.Ziqitai`（`do_climb teng`） |
| `npc/dayou.c` | 陆大有 | UCL `characters "dayou"` |
| `npc/gao-genming.c` | 高根明 | UCL `characters "gao_genming"` + `Huashan.Vetoes` |
| `npc/lao-denuo.c` | 劳德诺 | UCL `characters "lao_denuo"` + `NpcActions.RelayEmote`（`relay_emote`）+ `Huashan.Vetoes` |
| `npc/lin-pingzhi.c` | 林平之 | UCL `characters "lin_pingzhi"` `loot = [clone_lib:pixie_book]`（`die` 掉落辟邪剑谱） |
| `npc/ren-yingying.c` | 任盈盈 | `NpcGreeting.HuashanRenYingying`（`goway` 结束 NPC 进程）+ UCL `engage.fight` |
| `npc/teller.c` | 李铁嘴 | `InquiryHandlers.HuashanTellerForge`（`do_forge`）+ `HuashanTellerAccept`（`accept_object` / `destroy`） |
| `npc/yue-lingshan.c` | 岳灵珊 | UCL `characters "yue_lingshan"` `engage.fight` |
| `npc/obj/green_water_sword.c` | 碧水剑 | UCL `items "green_water_sword"` |
| `obj/longquan.c` | 龙泉剑 | UCL `items "longquan"` |

### 2. UNHANDLED FUNCTION（76 条）归属

| 函数 | 源文件 | EX 落位 |
|---|---|---|
| `do_move` | `buwei2.c` / `jianzhong.c` / `jushi.c` / `tsr_room_dugu-jiujian.c` | `Huashan.Buwei2.Move`、`Huashan.Jianzhong.Move`、`Huashan.Jushi`、`Huashan.LockPuzzle` |
| `do_la` | `chaoyang.c` | `Huashan.Chaoyang`（`la teng` 置 `la_teng_huashan` temp + busy 2） |
| `do_jump` | `chaoyang.c` / `jianzhong.c` / `lianhua.c` / `stone.c` / `yunuci.c` | `Huashan.Chaoyang`、`Huashan.Jianzhong.Jump`、`Huashan.Lianhua.Jump`、`Huashan.Stone`、`Huashan.Yunuci` |
| `do_tiao` | `lianhua.c` | `Huashan.Lianhua.Tiao`（远眺剑冢长文） |
| `do_serve` | `chufang.c` | `Huashan.Chufang.Serve` |
| `do_pick` | `jianzhong.c` / `jushi.c` | `Huashan.Jianzhong.Pick`、`Huashan.Jushi` |
| `look_fen` / `look_stone` / `look_sword2` / `look_sword3` | `jianzhong.c` | UCL `item_desc`（`fen` / `sec_sword` / `thi_sword` 走 `RoomStateTiers`，`stone` 静态文案） |
| `do_ba` / `do_wa` / `look_sword` | `jinshedong.c` | `Huashan.Jinshedong` + UCL `item_desc.sword`（`RoomStateTiers`） |
| `do_use` / `do_zuan` | `jzroad5.c` | `Huashan.Jzroad5` |
| `do_climb` | `kuihua_2.c` / `ziqitai.c` | `Huashan.Kuihua2`、`Huashan.Ziqitai` |
| `do_talk2` `do_talk3` `do_talk4` `do_talk5` `do_talk6` `do_talk7` `do_talk8` `do_talk9` `do_talk10` `do_talk11` `do_talk12` `do_talk13` `do_talk14` `do_talk15` `do_talk16` `do_talk17` `do_talk18` `do_talk19` `do_talk20` | `kuihua_1.c` | `Huashan.Kuihua1`（20 步 `:timer.apply_after` 偷听链，对应 LPC `call_out("do_talk1..20", 4/6)`） |
| `do_mianbi` | `sgyhole.c` / `sgyhole2.c` / `sgyhole3.c` / `sgyhole4.c` | `Huashan.Sgyhole.Mianbi` |
| `do_think` | `sgyhole2.c` | `Huashan.Sgyhole.Mianbi`（`think 万剑焚云 from wall`） |
| `close` / `close_out` / `do_break` | `sgyhole1.c` | `Huashan.Sgyhole1.Break`（`Break.reveal/5` 5 秒后封洞） |
| `long` | `shandong.c` | `Room.dynamic_long/3`（独孤求败在场/战斗动态渲染） |
| `do_cross` / `look_hongshui` | `shanhongpb.c` | `Huashan.Shanhongpb` + UCL `item_desc.hongshui`（静态文案） |
| `do_zhengli` | `shufang.c` | `Huashan.Shufang` |
| `init_data` / `openlock` | `tsr_dugu-jiujian.c` | `Huashan.LockPuzzle`（随机分配 + 对称差解锁） |
| `close_men` / `do_kick` / `do_knock` / `do_push` / `force_open` | `xiaolu2.c` | `Huashan.Xiaolu2.{Kick,Knock,Push}` + `Huashan.DoorTimer` |
| `close_men` / `do_close` / `do_open` | `xiuxishi.c` | `Huashan.Xiuxishi.{Open,Close}` + `Huashan.DoorTimer` |
| `do_accept` | `npc/doctor.c` | `NpcActions.HuashanDoctor`（`accept zigong`） |
| `relay_emote` | `npc/lao-denuo.c` | `NpcActions.RelayEmote`（`beg` 分支写 `beg_huashan`） |
| `die` | `npc/lin-pingzhi.c` | UCL `loot = [clone_lib:pixie_book]`（击杀掉落） |
| `accept_fight` / `goway` | `npc/ren-yingying.c` | UCL `engage.fight.accept = false` + `NpcGreeting.HuashanRenYingying` |
| `destroy` / `do_forge` | `npc/teller.c` | `HuashanTellerAccept`（赠纸即被收走，等价 `destruct`）+ `InquiryHandlers.HuashanTellerForge` |
| `accept_fight` | `npc/yue-lingshan.c` | UCL `engage.fight.accept = false`（msg「小女子怎会是你的对手?」） |
| `reset` | `chufang.c` / `jushi.c` / `shufang.c` | 引擎无房间 reset 心跳（项目既有约定，同 `wanjiegu` 先例）：`ricewater` 默认 5 / `book_count` 默认 1 由 handler 首次使用时补种；`jushi` 的 `had_yunu` / `had_sword` 仅置位一次（见「已知差异」） |

### 3. 本批顺带修复

- `huashan.ucl` `jianzhong` 的 `sec_sword` / `thi_sword` 两个 `room_state_tiers` 原先只有「你要看什么？」两个分支，缺 LPC `look_sword2` / `look_sword3` 在「已挪石且剑未被取走」时的正文（会回落成「这里没有这个东西。」）。已补兜底 tier：「一把黑黝黝的铁剑，下面有一个石片（sec piece）。」/「只见此剑长约四尺，青光闪闪，似是利器。下面有一个石片（thi piece）。」。
- 已知差异补充：`teller.c` 的 `call_out("destroy", 1, ob)` 在 EX 由赠予流程直接收走信纸（时序 1 秒 → 立即）；`chufang` / `jushi` / `shufang` 的房间 `reset()` 无定时心跳（见上表 `reset` 行）。
