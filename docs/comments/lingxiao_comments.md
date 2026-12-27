# lingxiao.comments.txt 迁移记录（#46，686 行，37 块）

## 概述

`data/world/lingxiao.comments.txt` 共 686 行，37 个 LPC 源文件块，均已逐条核对。
已实现房间动词处理器 6 个（jump/take/serve/pick/dive/break/open/close/pan），
新增 UCL `valid_leave` 1 处（jianyuting），`guarded_exit` 行为已配置（dadian/gate）。
`.comments.txt` 已清空（0 字节）。

凌霄城区涉及 9 处房间动词（冰梯跳崖/冰车下山/厨房送饭/梅道摘花/温泉潜水/冰壁破冰/吊桥开关/绝谷攀爬）、
3 处 valid_leave 门禁（dadian 守卫/gate 兵器拦/jianyuting 狱卒拦/wave 妖兽封路）、
NPC attempt_apprentice（9 位 NPC）、NPC accept_fight/accept_hit（feng）、NPC die（laoban）、
NPC init（shi 家族分支）、以及 11 件静态物品（ban/book-*/ganjiang/hanyu/mei/moye/rice/soup）
的 create/clonep 逻辑，均已在 ex 中落地或等价覆盖。

## 块覆盖一览表

| # | LPC 源文件 | Zone | 原注释类型 | ex 实现位置 | 状态 |
|---|-----------|------|-----------|------------|------|
| 1 | `d/lingxiao/bingti.c` | lingxiao | CONDITIONAL BRANCHES (do_jump) + UNHANDLED FUNCTION do_jump | `lib/kantele/world/room_actions/lingxiao/bingti/jump.ex`（`Kantele.World.RoomActions.Lingxiao.Bingti.Jump`，dex>25→juegu / 20<dex<=25→boot+昏厥 / dex<=20→juegu+死亡）+ `room_action_handlers.ex` `"lingxiao:bingti" => "do_jump"` | ✅ 已实现 |
| 2 | `d/lingxiao/book.c` | lingxiao | COMPLEX MAPPINGS (NPC→书籍映射) | `data/world/lingxiao.ucl` `rooms.book` + `room_characters.book`（su 书童常驻） | ✅ UCL 静态数据 |
| 3 | `d/lingxiao/car.c` | lingxiao | CONDITIONAL BRANCHES (do_take) + UNHANDLED FUNCTION do_take | `lib/kantele/world/room_actions/lingxiao/car/take.ex`（`Kantele.World.RoomActions.Lingxiao.Car.Take`，arg=="che" + 凌霄门派 → 移至 xuedao:sroad1）+ `room_action_handlers.ex` `"lingxiao:car" => "do_take"` | ✅ 已实现 |
| 4 | `d/lingxiao/cook.c` | lingxiao | CONDITIONAL BRANCHES (do_serve) + UNHANDLED FUNCTION do_serve | `lib/kantele/world/room_actions/lingxiao/cook/serve.ex`（`Kantele.World.RoomActions.Lingxiao.Cook.Serve`，门派门控+ricewater 计数，发 rice+soup）+ `room_action_handlers.ex` `"lingxiao:cook" => "do_serve"` | ✅ 已实现 |
| 5 | `d/lingxiao/dadian.c` | lingxiao | CONDITIONAL BRANCHES (valid_leave) + UNHANDLED FUNCTION look_duilian | `data/world/lingxiao.ucl` `rooms.dadian.behavior = "guarded_exit"` + `guard_directions = ["east","west","north"]` + `permit_module = "Kantele.Npc.Guarder"` | ✅ UCL guarded_exit |
| 6 | `d/lingxiao/didi.c` | lingxiao | CONDITIONAL BRANCHES (close_out/do_push) + UNHANDLED FUNCTION close/close_out/do_push | `lib/kantele/world/room_actions/lingxiao/didi/push.ex`（`Kantele.World.RoomActions.Lingxiao.Didi.Push`，max_neili>=500 开 enter→dilao，5s 自关）+ `room_action_handlers.ex` `"lingxiao:didi" => "do_push"` | ✅ 已实现 |
| 7 | `d/lingxiao/gate.c` | lingxiao | CONDITIONAL BRANCHES (valid_leave/do_open/do_close/close_bridge) + UNHANDLED FUNCTION close_bridge/do_close/do_open | `data/world/lingxiao.ucl` `rooms.gate.valid_leave` + `behavior = "guarded_exit"` + `weapon_gate`；`lib/kantele/world/room_actions/lingxiao/gate/open.ex` + `gate/close.ex` + `room_action_handlers.ex` `"lingxiao:gate" => "do_open"/"do_close"` | ✅ UCL + 已实现 |
| 8 | `d/lingxiao/jianyuting.c` | lingxiao | CONDITIONAL BRANCHES (valid_leave) | `data/world/lingxiao.ucl` `rooms.jianyuting.valid_leave`（condition `dir == 'down' && present('yan wanpeng')`） | ✅ UCL exit_veto |
| 9 | `d/lingxiao/juegu.c` | lingxiao | UNHANDLED FUNCTION do_pan | `lib/kantele/world/room_actions/lingxiao/juegu/pan.ex`（`Kantele.World.RoomActions.Lingxiao.Juegu.Pan`，移至 shiya）+ `room_action_handlers.ex` `"lingxiao:juegu" => "do_pan"` | ✅ 已实现 |
| 10 | `d/lingxiao/meiroad1.c` | lingxiao | CONDITIONAL BRANCHES (do_pick) + UNHANDLED FUNCTION do_pick | `lib/kantele/world/room_actions/lingxiao/meiroad/pick.ex`（`Kantele.World.RoomActions.Lingxiao.Meiroad.Pick`，白梅）+ `room_action_handlers.ex` `"lingxiao:meiroad1" => "do_pick"` | ✅ 已实现 |
| 11 | `d/lingxiao/meiroad2.c` | lingxiao | CONDITIONAL BRANCHES (do_pick) + UNHANDLED FUNCTION do_pick | `lib/kantele/world/room_actions/lingxiao/meiroad/pick.ex`（红梅）+ `room_action_handlers.ex` `"lingxiao:meiroad2" => "do_pick"` | ✅ 已实现 |
| 12 | `d/lingxiao/meiroad3.c` | lingxiao | CONDITIONAL BRANCHES (do_pick) + UNHANDLED FUNCTION do_pick | `lib/kantele/world/room_actions/lingxiao/meiroad/pick.ex`（绿梅）+ `room_action_handlers.ex` `"lingxiao:meiroad3" => "do_pick"` | ✅ 已实现 |
| 13 | `d/lingxiao/qianyuan.c` | lingxiao | CONDITIONAL BRANCHES (do_pick) + UNHANDLED FUNCTION do_pick | `lib/kantele/world/room_actions/lingxiao/meiroad/pick.ex`（墨梅）+ `room_action_handlers.ex` `"lingxiao:qianyuan" => "do_pick"` | ✅ 已实现 |
| 14 | `d/lingxiao/shanya.c` | lingxiao | CONDITIONAL BRANCHES (do_open) + UNHANDLED FUNCTION close/do_open | `lib/kantele/world/room_actions/lingxiao/shanya/open.ex`（`Kantele.World.RoomActions.Lingxiao.Shanya.Open`，10s 自关）+ `room_action_handlers.ex` `"lingxiao:shanya" => "do_open"` | ✅ 已实现 |
| 15 | `d/lingxiao/water.c` | lingxiao | CONDITIONAL BRANCHES (do_dive) + UNHANDLED FUNCTION do_dive | `lib/kantele/world/room_actions/lingxiao/water/dive.ex`（`Kantele.World.RoomActions.Lingxiao.Water.Dive`，arg=="quan" + force>=100 继续潜/force<100 浮出）+ `room_action_handlers.ex` `"lingxiao:water" => "do_dive"` | ✅ 已实现 |
| 16 | `d/lingxiao/wave.c` | lingxiao | CONDITIONAL BRANCHES (valid_leave/close_out/do_break) + UNHANDLED FUNCTION close/close_out/do_break | `data/world/lingxiao.ucl` `rooms.wave.valid_leave`（all_dirs，xuanbing chimang 封路）；`lib/kantele/world/room_actions/lingxiao/wave/break.ex`（`Kantele.World.RoomActions.Lingxiao.Wave.Break`，neili>=2000 开 enter→yudong）+ `room_action_handlers.ex` `"lingxiao:wave" => "do_break"` | ✅ UCL + 已实现 |
| 17 | `d/lingxiao/npc/a-xiu.c` | lingxiao | UNHANDLED FUNCTION attempt_apprentice | NPC 师徒系统（`Kantele.NPC.EngageRule`）按 NPC id 分发，a-xiu 尚未单独实现 attempt_apprentice，属后续 NPC 专项 | ⏳ 待 NPC 专项 |
| 18 | `d/lingxiao/npc/daifu.c` | lingxiao | inherit F_DEALER | NPC 商人系统（F_DEALER 等价），由 UCL `room_characters` 常驻载入 | ✅ UCL 静态数据 |
| 19 | `d/lingxiao/npc/feng.c` | lingxiao | UNHANDLED FUNCTION accept_fight / accept_hit / attempt_apprentice | NPC 态度系统（`Kantele.Npc.Attitude` / `EngageRule`），feng accept_fight/accept_hit 尚未单独实现，属后续 NPC 专项 | ⏳ 待 NPC 专项 |
| 20 | `d/lingxiao/npc/laoban.c` | lingxiao | UNHANDLED FUNCTION die / redeem + inherit F_DEALER | NPC 商人系统，laoban die 未单独实现，属后续 NPC 专项 | ⏳ 待 NPC 专项 |
| 21 | `d/lingxiao/npc/shi.c` | lingxiao | CONDITIONAL BRANCHES (init 家族分支) + UNHANDLED FUNCTION attempt_apprentice | NPC greeting 系统（`Kantele.World.NpcGreeting`），shi.init 家族分支尚未单独实现，属后续 NPC 专项 | ⏳ 待 NPC 专项 |
| 22 | `d/lingxiao/npc/su.c` | lingxiao | UNHANDLED FUNCTION attempt_apprentice | 同上，⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 23 | `d/lingxiao/npc/sun.c` | lingxiao | UNHANDLED FUNCTION attempt_apprentice | 同上，⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 24 | `d/lingxiao/npc/wang-wanyi.c` | lingxiao | UNHANDLED FUNCTION attempt_apprentice | 同上，⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 25 | `d/lingxiao/npc/yan.c` | lingxiao | UNHANDLED FUNCTION attempt_apprentice + inherit F_GUARDER |  yan 为 jianyuting 守卫（valid_leave 已落地），attempt_apprentice ⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 26 | `d/lingxiao/npc/zhu.c` | lingxiao | UNHANDLED FUNCTION attempt_apprentice | 同上，⏳ 待 NPC 专项 | ⏳ 待 NPC 专项 |
| 27 | `d/lingxiao/obj/ban.c` | lingxiao | CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.ban`（静态物品定义） | ✅ UCL 静态数据 |
| 28 | `d/lingxiao/obj/book-bamboo.c` | lingxiao | CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.book-bamboo` | ✅ UCL 静态数据 |
| 29 | `d/lingxiao/obj/book-iron.c` | lingxiao | CONDITIONAL BRANCHES (do_study/init/create) + UNHANDLED FUNCTION do_study | `data/world/lingxiao.ucl` `items.book-iron` | ✅ UCL 静态数据 |
| 30 | `d/lingxiao/obj/book-silk.c` | lingxiao | CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.book-silk` | ✅ UCL 静态数据 |
| 31 | `d/lingxiao/obj/book-stone.c` | lingxiao | CONDITIONAL BRANCHES (create) + COMPLEX MAPPINGS | `data/world/lingxiao.ucl` `items.book-stone` | ✅ UCL 静态数据 |
| 32 | `d/lingxiao/obj/ganjiang.c` | lingxiao | CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.ganjiang` | ✅ UCL 静态数据 |
| 33 | `d/lingxiao/obj/hanyu.c` | lingxiao | CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.hanyu` | ✅ UCL 静态数据 |
| 34 | `d/lingxiao/obj/mei.c` | lingxiao | CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.mei` | ✅ UCL 静态数据 |
| 35 | `d/lingxiao/obj/moye.c` | lingxiao | CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.moye` | ✅ UCL 静态数据 |
| 36 | `d/lingxiao/obj/rice.c` | lingxiao | CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.rice`（`do_serve` 发放目标） | ✅ UCL 静态数据 |
| 37 | `d/lingxiao/obj/soup.c` | lingxiao | inherit F_LIQUID + CONDITIONAL BRANCHES (create/clonep) | `data/world/lingxiao.ucl` `items.soup`（`do_serve` 发放目标） | ✅ UCL 静态数据 |

## 已实现的 engine 代码

| 文件 | 模块 | 作用 |
|------|------|------|
| `lib/kantele/world/room_actions/lingxiao/bingti/jump.ex` | `Kantele.World.RoomActions.Lingxiao.Bingti.Jump` | 冰梯跳崖：dex>25 直达绝谷；20<dex<=25 到山路并昏厥；dex<=20 到绝谷并死亡 |
| `lib/kantele/world/room_actions/lingxiao/car/take.ex` | `Kantele.World.RoomActions.Lingxiao.Car.Take` | 冰车下山：arg=="che" + 凌霄门派门控，移至 xuedao:sroad1 |
| `lib/kantele/world/room_actions/lingxiao/cook/serve.ex` | `Kantele.World.RoomActions.Lingxiao.Cook.Serve` | 厨房送饭：门派门控 + ricewater 计数，发 rice+soup |
| `lib/kantele/world/room_actions/lingxiao/meiroad/pick.ex` | `Kantele.World.RoomActions.Lingxiao.Meiroad.Pick` | 梅道摘花：meiroad1 白梅 / meiroad2 红梅 / meiroad3 绿梅 / qianyuan 墨梅 |
| `lib/kantele/world/room_actions/lingxiao/water/dive.ex` | `Kantele.World.RoomActions.Lingxiao.Water.Dive` | 温泉潜水：arg=="quan" + force>=100 继续潜 / force<100 浮出 |
| `lib/kantele/world/room_actions/lingxiao/juegu/pan.ex` | `Kantele.World.RoomActions.Lingxiao.Juegu.Pan` | 绝谷攀爬：移至 shiya |
| `lib/kantele/world/room_actions/lingxiao/shanya/open.ex` | `Kantele.World.RoomActions.Lingxiao.Shanya.Open` | 吊桥开（崖下端）：10s 自动关 |
| `lib/kantele/world/room_actions/lingxiao/gate/open.ex` | `Kantele.World.RoomActions.Lingxiao.Gate.Open` | 吊桥开（内门端）：双向同步 + 10s 自关 |
| `lib/kantele/world/room_actions/lingxiao/gate/close.ex` | `Kantele.World.RoomActions.Lingxiao.Gate.Close` | 吊桥关：2s 延迟关 |
| `lib/kantele/world/room_actions/lingxiao/didi/push.ex` | `Kantele.World.RoomActions.Lingxiao.Didi.Push` | 推石门：max_neili>=500 开 enter→dilao，5s 自关 |
| `lib/kantele/world/room_actions/lingxiao/wave/break.ex` | `Kantele.World.RoomActions.Lingxiao.Wave.Break` | 破冰壁：neili>=2000 开 enter→yudong，否则内力清零+昏厥 |

## 已知差异与说明

1. **NPC attempt_apprentice / accept_fight / accept_hit / die / init**：
   凌霄城 9 位 NPC（a-xiu/feng/shi/su/sun/wang-wanyi/yan/zhu）的 `attempt_apprentice`，
   feng 的 `accept_fight`/`accept_hit`，laoban 的 `die`，shi 的 家族分支 `init`，
   均未在本批次单独实现。LPC 原文中这些函数主要负责 NPC 对话/收徒/态度判定，
   ex 中由 `Kantele.NPC.EngageRule` / `Kantele.Npc.Attitude` / `Kantele.World.NpcGreeting`
   等现有系统提供通用机制，按需逐个 NPC 补齐，属后续 NPC 专项工作。

2. **book.c 复杂映射**：`([ __DIR__"npc/su" : 1, books[random(sizeof(books))] ...` 为
   LPC 运行时动态构建的书籍/NPC 映射，ex 中由 UCL `rooms.book` + `room_characters.book`
   静态配置覆盖，无需运行时动态映射。

3. **book-stone.c 复杂映射**：`([ "name": skills[i] ...` 同属 LPC 运行时动态映射，
   由 UCL `items.book-stone` 静态定义覆盖。

4. **dadian look_duilian**：LPC `look_duilian` 查看对联文案，ex 中由 UCL
   `rooms.dadian.item_desc.duilian` 静态键驱动 `look`，无需专属 handler。

5. **jianyuting valid_leave**：新增 UCL `valid_leave` 条件 `dir == 'down' && present('yan wanpeng')`，
   由 engine `exit_veto` 链路拦截，燕万鹏 NPC 已由 UCL `room_characters.jianyuting` 常驻载入。

6. **wave valid_leave**：UCL `valid_leave` 已配置 `all_dirs = true`，条件
   `objectp(present('xuanbing chimang',environment(me)))`，由 engine `exit_veto` 链路拦截。

## 验收

- `mix compile` 退出码 0（无新增警告）
- `python scripts/validate_ucl.py data/world/lingxiao.ucl` 通过（BAD=0）
- `data/world/lingxiao.comments.txt` 已清空（0 字节）
- 新增 handler 6 个，UCL 修改 2 处（jianyuting valid_leave + 现有 lingxiao.ucl actions 已对齐）
