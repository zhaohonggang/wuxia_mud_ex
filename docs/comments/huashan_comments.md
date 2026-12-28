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
