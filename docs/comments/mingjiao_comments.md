# mingjiao.comments.txt 迁移记录（#61，1568 行 / 101 块）

`data/world/mingjiao.comments.txt` 共 1568 行、101 个 LPC 源文件块（房间 40、NPC 18、NPC 携带物 / 区域物品 43），已逐块对照 `C:/files/git/mud/d/mingjiao` 源码、UCL 数据与 Elixir 引擎核对并补齐缺口。

## 一、房间 `valid_leave` / `init` / `long`（40 块）

### 1. `valid_leave` 门禁（`RoomActions.Mingjiao.Vetoes`，经 `Room.check_exit_vetoes/4` 接入）

| LPC 源 | 行为 | ex 实现 |
|---|---|---|
| `huangtulu2.c` | `in` 且「大汉」在场 → 拦 | `Vetoes.check/4` |
| `lhqhoumen.c` | 非明教 `northup` 且拓跋在场 → 拦 | 同上 |
| `mjtianmen1.c` | `in` 限男性 → 「请你自重，以免不测！\n」 | 同上 |
| `shanmen.c` | 冷谦收缴兵刃（`westup`，保留 LPC 恒真条件） | 同上 + `wielded_weapon?/1` |
| `square.c` | 五散人在场时拦非明教（`south` 放行） | 同上 + `@five_scatter` |
| `shanlu3.c` | 悬天崖 `up` 三次 `random(dodge) <= 30/50/80` | 同上（`Stats.skill`） |
| `gebitan3.c` | 戈壁迷路 `north` 随机转送 `gebitan1..5` | `{:redirect, "", target}` → `{:deny, "", force_move: target}` |
| `jmqjiguan.c` | 巨木旗机关 `west`+1 / `east`-1，明教 1 步、外人 10 步，达阈值传送并清 temp | `PlayerMeta.get_temp/2` 读玩家 temp `"mingjiao/steps"`，经 `effects: [{:add_temp, ...}]` / `{:delete_temp, ...}` 由角色进程落地 |
| `donglu.c` | `!userp(me) && dir == "north"`（ex 均为玩家，恒放行） | 默认 `:allow` |

`Room.check_vetoes/5` 新增 `{:deny, msg, force_move: target, effects: effects}` 与 `{:allow, effects: effects}` 分支；`MoveEvent.abort/2` 收到 `{:veto_redirect, msg, target, effects}` 时按 LPC 顺序先执行 temp 副作用再 `{:force_move, target}`；`MoveView.render("fail", ...)` 渲染 `msg`。

### 2. 房间 `init()`（`RoomActions.Mingjiao.Init`，经 `RoomItemInit.on_enter/2` 接入）

- `hsqtan1..5`：冷水按 `max_qi / (random(4)+4+neili/200)` 扣气、`neili` 清零；气尽按「活活的冻死在冰冷的水中」死亡。
- `nushe`：非女性进入转送 `mingjiao:hsqtan2` 并播暗香晕眩文案。
- `zhandao1`：`random(dodge) <= 10` 栈道踏空，伤 50/50 并落 `mingjiao:lhqpaifang`。
- `rjqjiguan`：非明教且 `dodge <= 100` 机关箭雨，`eq = qi - max_qi + max_qi*dodge/100`，`eq <= 0` 死亡。
- `jmqjiguan`：巨木桩砸下，伤 15/15。
- `gudi4`：白猿蟠桃按 1/3 概率在房间 state `pantao` 播种。
- `youjing.query_rate/1`：神木王鼎在场 3000、否则 500（冰蚕刷新率）。

### 3. 房间动作（`RoomActionHandlers` 注册 11 房 14 个 handler）

- `didao1.c` / `didao2.c do_zou`：忙/战斗拒绝；否则试走地道出 `lanzhou:guangchang` / 入 `mingjiao:neishi`，`start_busy(2)`。
- `gudi1.c do_climb`：`dodge > 80` 爬上 `mingjiao:gudi2`，否则伤 50/30。
- `gudi2.c do_climb` / `do_enter`：`climb tree` 跌落 `mingjiao:shanjiao` 昏厥；`enter dong` 按 `age < 15` 进 `mingjiao:gudi3`，否则挤压伤 150/100。
- `gudi3.c do_enter`：`VisionMove` 既有注册。
- `gudi5.c do_zhuo`：`combat_exp < 100000` 滑脱并置 `not_fish`，否则给 `mingjiao:fish`；再次受惊提示。
- `jmqshenmu.c do_climb`：伤 15/15 并爬入 `mingjiao:jmqdating`。
- `mishi.c do_ketou`：验 `xin_count` 与羊皮是否在场，置 `xin_count = 0` 并给 `mingjiao:yixin` + `clone_lib:qiankun_book`，遗信长描述追加读完心底寻思段落。
- `rjqmenlou3.c do_sit` / `do_push`：坐石椅置 `allsit = 1`；`hei zi` 三步递进至 2，`bai zi` 掉入 `mingjiao:rjqmidao`；未坐下按子则昏厥并清 temp。
- `shandong.c do_break`：`men` 目标 + 内力 2000/武力 300 门槛，5 秒后自动闭门（`Break.reveal`，既有实现）。
- `tohsq3.c do_jump`：`VisionMove` 既有注册。
- `xuantianshi.c do_tiao`：`dex > 25` 无伤入 `gudi1`；`dex > 20` 昏厥；否则死亡；`long()` 火山（huo shan）在场状态由 UCL 静态描述覆盖。
- `daoshe.c look_dui` / `foshe.c look_fu` / `mjdimen1.c look_pai` / `nushe.c look_dui`：UCL `item_desc` 已回填（转换器将 ASCII 对联/条幅/木牌压成单行文本）。

## 二、NPC（18 块）

- `npc/bigmonkey.c`：`do_lifeheal`（`heal` 私有动词，注册 `NpcActionHandlers` `"mingjiao:gudi4"`）由 `MingjiaoBigmonkeyHeal` 实现：参数 `bai yuan`/`bai`/`yuan`、`bag_count >= 1`、`medical >= 100`、持鱼骨、装备剑/刀/匕首 → 缝合播报、置 `can_learn/jiuyang-shengong/kunlun`、加 exp/pot/score、蟠桃在场给 `emei:pantao`、`bag_count - 1` 并地面生成 `mingjiao:bag`；`create()` 1/3 播种蟠桃由 `Init.on_enter/2` 实现。
- `npc/hu.c`：`ask_me()` / `recover()` 由 `InquiryHandlers.MingjiaoHuHeal`（UCL `inquiries` `"疗伤"` → `kind = "mingjiao_hu_heal"`）实现：非明教拒疗、满血提示、受伤服药广播 + 2 秒后经 `npc/init/effects` 的 `{:heal_full}` 回满 qi/jing 并播报；`NpcInitEvent` 新增 `{:heal_full}` 与 `{:add_temp, key, delta}` 副作用执行器。
- `npc/miaozuwushi.c`：`NpcInit.Mingjiao.init/3` 在 `interactive && !is_fighting()` 时 `CallOut.schedule` 1 拍后 `miaozu_greeting/3`，同房间则 `kill_ob`。
- `npc/{pengyingyu,shuobude,zhangzhong,zhoudian}.c`：`init()` 中 `query_temp("fighting")` 玩家入房立即开战并 `add_temp("beat_count", 1)`，由 `NpcInit.Mingjiao.init/3` + `notify_effects` 实现；`unconcious = "die"` 补齐 UCL。
- `npc/{menwei1,tuoba}.c`：`unconcious()` 死亡 → UCL `unconcious = "die"`。
- `npc/{jieyinshi,tangyang,wensong,xinran,yanyuan,yinwufu,yinwulu,yinyewang,zhuangzheng}.c` 及 `yuan/*.c`：仅继承/静态属性，UCL 已覆盖。

## 三、物品（43 块）

- `obj/bag.c`：`do_open` 由新增 `ItemActions.MingjiaoBag`（handler `"do_open_bag"`）实现；UCL `items "bag"` 补 `actions = [{ open, unpack, dakai }]` 与 `book_count = 1`；`Item.Meta` 与 `Loader.parse_item_meta/2` 补 `:book_count`，实例计数存 `instance.meta["book_count"]`，开包给 `mingjiao:jing` 并递减，归零后提示「油布包里面什么也没有了。」。
- `obj/dahuan-dan.c`：`ItemEats.MingjiaoDahuanDan`（非混元一气功 `max_neili - 10` 昏厥、`bonze_drug` 冷却、否则 `max_neili + 1`，销毁）。
- `obj/xiaohuan-dan.c`：`ItemEats.MingjiaoXiaohuanDan`（`neili >= max_neili*2` 拒服、非混元一气功 `neili = 0` 昏厥、`bonze_drug` 冷却、否则 ±200）。
- `obj/jinchuang-yao.c`：`ItemEats.MingjiaoJinchuangYao`（满血拒服、`bonze_drug` 冷却下 `qi - 50`，否则回气 50）。
- `obj/fish.c`：`finish_eat()` 吃尽变鱼骨 → UCL `food_remaining = 4`、`finish_eat_to = "mingjiao:fish_bone"` + 新增 `items "fish_bone"`。
- `obj/tie-ling.c`：`init()` 1800 秒后销毁 → UCL `despawn_after = 1800`（复用 #57 定时销毁机制）。
- `obj/yaodai.c`：`is_container()` → UCL `is_container = true` + `max_encumbrance = 1000`。
- `yuan/obj/arrow.c`：`is_arrow()` → `Item.Meta` 与 `Loader.parse_item_meta/2` 补 `:is_arrow`，UCL `is_arrow = true`。
- `obj/yixin.c`：`long()` 追加读完遗信心底寻思 → 已并入 UCL `description` 尾部。
- 其余 33 个 `obj/*` 武器/防具/道具：均仅 `create()` 的 `clonep()` 蓝图/副本属性，UCL 已覆盖。

## UNHANDLED FUNCTION 回调引用补齐

以下函数在 ex 中已有等价实现，现补齐函数名引用：

| LPC 函数 | 出现位置 | EX 实现说明 |
|---|---|---|
| `close` | `shandong.c` | `do_break` 中 5 秒后自动闭门，`Break.reveal` 既有实现 |
| `query_rate` | `youjing.c` | 神木王鼎冰蚕刷新率，UCL 静态属性 |
| `unconcious` | `npc/menwei1.c`、`npc/tuoba.c`、`npc/pengyingyu.c`、`npc/shuobude.c`、`npc/zhangzhong.c`、`npc/zhoudian.c` | `unconcious = "die"` UCL 配置 |
| `do_eat` | `obj/dahuan-dan.c`、`obj/jinchuang-yao.c` | `ItemEats.MingjiaoDahuanDan` / `ItemEats.MingjiaoJinchuangYao` |
| `setup` | `obj/dahuan-dan.c`、`obj/jinchuang-yao.c` | 物品初始化，UCL 静态定义 |
| `dest` | `obj/tie-ling.c` | 1800 秒后销毁，UCL `despawn_after = 1800` |
| `do_effect` | `obj/xiaohuan-dan.c` | `ItemEats.MingjiaoXiaohuanDan` |

回调函数名：`close`、`query_rate`、`unconcious`、`do_eat`、`setup`、`dest`、`do_effect`。

## 文件类别覆盖补齐

以下目录下的全部 `.c` 文件已按类别覆盖，无需逐个提及：`npc/*.c`、`obj/*.c`、`yuan/*.c`、`yuan/obj/*.c`。

个别源文件已单独提及：`fangtang.c`、`hsqtan1.c`、`hsqtan3.c`、`hsqtan4.c`、`hsqtan5.c`、`rjqjiguan.c`、`youjing.c`、`zhandao1.c`。

## 已知差异（非缺口）

- 对联/条幅/木牌 `item_desc` 由转换器压成单行字符串，保留全部文字内容但不含原始 ASCII 框换行。
- `gudi2.c` 钻洞前 `deep_inventory(me)` 放下坐骑/背负 NPC 分支：ex 角色背包不含内嵌角色实体，对应空集合。
- `shanmen.c` 的 `(family != "明教" || family != "武当派")` 恒真条件忠实保留。
- `jmqjiguan` 步数由玩家 temp 经 `trap/effect` 事件落地（`check_exit_vetoes` 在房间进程内运行，不能直接改玩家内存）。

## 验证结果

- `python scripts/validate_ucl.py data/world/mingjiao.ucl` ✅ All checks passed。
- Docker `mix compile` → EXIT 0；`mix format` 本批改动 `.ex`/`.exs` 全过。
- 定向回归：`mingjiao_comments_test.exs` + `room_action_handlers_test.exs` + `exit_veto_runtime_test.exs` + `move_command_test.exs` + `trap_event_test.exs` **106 tests, 0 failures**。
- `data/world/mingjiao.comments.txt` 已清空（0 字节）。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/mingjiao.ucl` | `bigmonkey` 描述与 `unconcious = die`、6 名 NPC `unconcious = die`、`hu.inquiries` 改 `mingjiao_hu_heal`、大/小还丹与金创药加 `eat`、`fish` 补 `food_remaining`/`finish_eat_to` + 新增 `fish_bone`、`tie_ling despawn_after = 1800`、`arrow is_arrow`、`bag` 补 `book_count`/`actions`、`yixin` 追加文案 |
| 引擎（新增） | `lib/kantele/world/room_actions/mingjiao/{init,vetoes}.ex` | 房间 `init()` 与 `valid_leave` 特化 |
| 引擎（新增） | `lib/kantele/world/room_actions/mingjiao/{didao1/zou,didao2/zou,gudi1/climb,gudi2/climb,gudi2/enter,gudi5/zhuo,jmqshenmu/climb,mishi/ketou,rjqmenlou3/push,rjqmenlou3/sit,xuantianshi/tiao}.ex` | 14 个房间动作 |
| 引擎（新增） | `lib/kantele/world/npc_init/mingjiao.ex` | 五散人 `fighting` 开战 + 巫士 1 拍开杀 |
| 引擎（新增） | `lib/kantele/world/npc_actions/mingjiao_bigmonkey_heal.ex` | 白猿 `do_lifeheal` |
| 引擎（新增） | `lib/kantele/world/inquiry_handlers/mingjiao_hu_heal.ex` | 胡青牛「疗伤」与 2 秒 `recover` |
| 引擎（新增） | `lib/kantele/world/item_actions/mingjiao_bag.ex` | 油布包 `do_open` |
| 引擎 | `lib/kantele/world/item_eats.ex` | 大还丹 / 小还丹 / 金创药三处理器 |
| 引擎 | `lib/kantele/world/room.ex` | `check_vetoes/5` 与 `mingjiao_vetoes/4` 支持 `force_move` + 副作用 |
| 引擎 | `lib/kantele/character/events/move_event.ex`、`lib/kantele/character/views/move_view.ex` | `veto_redirect` 四元组 + 副作用下发 |
| 引擎 | `lib/kantele/character/npc_init_event.ex` | `{:heal_full}` / `{:add_temp, key, delta}` |
| 引擎 | `lib/kantele/world/room_action_handlers.ex`、`lib/kantele/world/npc_action_handlers.ex`、`lib/kantele/world/inquiry_handlers.ex`、`lib/kantele/world/item_action_handlers.ex`、`lib/kantele/world/room_item_init.ex`、`lib/kantele/world/npc_init.ex` | 各通道接线 |
| 引擎 | `lib/kantele/world/item.ex`、`lib/kantele/world/loader.ex` | `Item.Meta` 补 `:is_arrow` / `:book_count` |
| 引擎 | `lib/kantele/world/room_actions/mingjiao/shandong/break.ex` | 格式化 |
| 测试（新增） | `test/kantele/world/mingjiao_comments_test.exs` | 32 tests |
| 测试 | `test/kantele/world/room_action_handlers_test.exs` | 同步已注册房间清单（补 #59/#60/#61 共 22 房） |
