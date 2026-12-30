# quanzhen.comments.txt 迁移记录（#57，1002 行 / 46 块）

`data/world/quanzhen.comments.txt` 共 1002 行，46 个 LPC 源文件块（房间 11、NPC 10、NPC 携带物 22、房间物品 3），已逐块对照 LPC 源码、UCL 数据与 Elixir 引擎核对。

## 一、房间（11 块）

1. **`baishulin4.c` `do_kan`**：新增 `Kantele.World.RoomActions.Quanzhen.Baishulin4.Kan` 并注册 `"quanzhen:baishulin4"` 的 `do_kan`。按 LPC 顺序判 `arg != "frutex"`（「你要砍什么？\n」）、无武器（「不用家伙恐怕不行吧！\n」）、房 state `count > 0`；成功时 `count - 1`、广播「…竟然是一块成型的茯苓。\n」并给 `quanzhen:fuling`，否则广播「…可下面却什么都没有，将$N累得够呛。\n」。UCL `rooms.baishulin4.state.count = 1`。
2. **`chanfang3.c` `do_jingxiu` / `jingxiu` / `halt_jingxiu`**：新增 `Kantele.World.RoomActions.Quanzhen.Chanfang3.Jingxiu` 并注册 `do_jingxiu`。`do_jingxiu` 七道门照原版顺序（忙、战斗中、`jing < max_jing*7/10`、`taoism < 250`、参数非整数、`cost >= potential - learned_points`、`cost < 100`），通过后写 `pending/jingxiu = 1`、`potential_cost = cost`、`short_desc = "正坐在地下冥神静修。"`。公开 `tick/1`、`halt/2` 对应 LPC 回调，`run/2` 在同一回合推进至 `potential_cost` 耗尽；批量提升首级走 `SkillUpgrade.improve/2`、余级直接加技能表（避免 notice 爆炸），恢复 `learned_points`、广播起身文案并清临时标记。
3. **`damen.c` `look_duilian`**：静态楹联文本已由 UCL `item_desc.duilian` 覆盖，无行为缺口。
4. **`diziju.c` `do_pull` / `close`**：既有 `Kantele.World.RoomActions.Quanzhen.Diziju.Pull`（经 `KnockPull` 开 `down`→`quanzhen:mishi`，8 秒后 `close` 封洞），文案与时序逐字对齐。
5. **`fu-woshi.c` `do_pull` / `close`**：既有 `Kantele.World.RoomActions.Quanzhen.FuWoshi.Pull`（开 `down`→`quanzhen:fu-midao`，5 秒后 `close` 封洞），已覆盖。
6. **`jingxiushi.c` `valid_leave`**：LPC 要求非全真教且刘处玄在场时拦 `east`。`LpcCondition` 无法表达「在场活 NPC」门派检查，故在 `Kantele.World.Room` 的 `Room.Callbacks.check_exit_vetoes/4` 增加 `quanzhen_jingxiushi_veto/4`，逐字拦阻「刘处玄伸手拦住你道：后面是本教祖师清修之地，请止步。\n」。
7. **`kedian1.c` `valid_leave`**：UCL `rooms.kedian1.valid_leave` 已有上楼/下楼房租门禁，已覆盖。
8. **`kedian2.c` `valid_leave`**：LPC `dir == "down"` 时 `me->delete_temp("rent_paid")`；`RoomLeaveHandlers` 新增 `"quanzhen:kedian2" => %{delete_temp_on_exit: %{"down" => ["rent_paid"]}}`。
9. **`laojundian.c` `valid_leave`**：LPC `east` 交由在场 `qiu chuji` 的 `permit_pass` 盘查。UCL `rooms.laojundian` 补 `behavior = "guarded_exit"`、`behavior_config = { guard_npc = "qiu chuji", guard_directions = ["east"], permit_module = "Kantele.Npc.Guarder", permit_function = "permit_pass" }`；`data/world/clone_lib.ucl` 中 `characters.quanzhen_qiu.meta.guarder.family = "全真教"` 落地 `F_GUARDER` 出身门派判定。
10. **`liangong.c` `do_strike` / `do_finger`**：新增 `Kantele.World.RoomActions.Quanzhen.Liangong.Practice` 并注册 `da` / `ci`。两支同构：先播动作 vision，`qi > 25` 且 `LearnGate.can_improve_skill?/2` 且基础技能 < 100 时 `SkillUpgrade.improve(1 + random(str))` 并发「你对「基本掌法/基本指法」有了新的领悟。\n」，再 `Vitals.damage(:qi, 25)`。
11. **`shantang.c` `do_serve`**：新增 `Kantele.World.RoomActions.Quanzhen.Shantang.Serve` 并注册 `do_serve`。四道门：非全真教、持有 `quanzhen:rice`、房内有 `quanzhen:bowl`、房 state `ricewater > 0`；成功发 `quanzhen:rice` + `quanzhen:bowl` 并 `ricewater - 1`（UCL 初始 5），用尽播「嗨，吃的喝的都没了。」。

## 二、NPC（10 块）

12. **`npc/bing.c` `init` / `accept_fight`**：
    - `init()`：带 `killer` 通缉条件的玩家进屋 1 拍后由官兵/武将发起开战（无台词）。新增 `Kantele.World.NpcInit.Quanzhen`，由 `NpcInit` 按 `"quanzhen:bing"` / `"quanzhen:wujiang"` 分发。
    - `accept_fight()`：新增 `Kantele.NPC.QuanzhenBing.engage_decide/3`，广播「大爷我正想找人杀呐，今天算你倒霉。」后返回 `:allow`；`EngageRule.dynamic_decide/4` 按 `handler` 分发，UCL `characters.bing.engage.fight` 落地。同时合并转换器遗留的 6 条重复 `engage = { fight = { accept = true } }`（Elias 会将其解析为数组致使 `parse_engage` 丢弃整块）。
13. **`npc/seller.c` `ask_me` / `accept_object`**：
    - `ask_me`（何首乌 / 药材 / 首乌）已由 `InquiryHandlers.HerbSeller` 覆盖。
    - `accept_object()`：新增 `Kantele.World.QuanzhenSellerAccept`，`accept` 改为 `{ kind = "quanzhen_seller" min = 10000 }` + `{ kind = "any" accept = false }`，`Loader.parse_accept_rules/1` 加白名单。四道门：非钱币、库存 `room state "quanzhen_seller/count"`（初始 3）< 1、玩家 `tmark/药` 未置、钱币面值 < 10000；成功后 `count - 1` 并 `GiveEvent.result_character_object/2` 的 `grant_items` 发 `quanzhen:shouwu`。`Room.GiveRequestEvent` 新增 `from_temp_tmark_yao` 转发临时标记。
14. **`npc/wujiang.c` `init`**：与 `bing.c` 同路，由 `NpcInit.Quanzhen` 覆盖。
15. **`npc/xiaoer.c` / `npc/xiaoer1.c` `greeting`**：静态问候池已覆盖。
16. **`npc/zhanggui.c`**：仅 `create()` 静态属性，已由 UCL 覆盖。
17. **`npc/zhangjing.c` / `npc/zhangli.c` `ask_me`**：既有 `kind = "give_item"` inquiries 覆盖。
18. **`npc/zhangyao.c` `accept_object`**：新增 `Kantele.World.QuanzhenZhangyaoAccept`，`accept` 改为 `{ kind = "quanzhen_zhangyao" }` + `{ kind = "any" accept = false }`。龟甲（`clone_lib:guijia`）/ 茯苓（`quanzhen:fuling`）双材料状态机以房间 state `"quanzhen_zhangyao/guijia"` / `"quanzhen_zhangyao/fuling"` 持久化：非材料拒收；重复同种材料拒收；集齐时发 `quanzhen:gao` 并清两标记。忠实保留原版茯苓分支亦写「掌药道长接过龟甲，说道：龟甲和茯苓都有了，这副龟苓膏可炼成了。\n」的文案。

## 三、NPC 携带物与房间物品（25 块）

19. **`npc/obj/gao.c` / `shanshen.c` / `shouwu.c`、`obj/fuling.c`**：UCL 四者补 `only_do_effect = true`，`ItemEats` 新增四个专用处理器：
    - `QuanzhenGao`：`do_effect` 处理 `pill_drug` 未清拒服、气血上限/精力上限条件（2000）、`JingliLimit`、`Combat.start_busy(5 + random(5))` 与销毁；
    - `QuanzhenShanshen`：`do_effect` 处理 `eff_qi > max_qi - 20` 拒服，否则 `max_qi + 200`（对应 `eff_qi`/`max_qi` 语义）并销毁；
    - `QuanzhenShouwu`：`do_effect` 处理 `max_jingli < 100` 提升 `2 + random(1)`（固定 +2），否则「但是好象没什么用」，两者均触发 `Damage.unconcious/1` 并销毁；
    - `QuanzhenFuling`：`do_effect` 处理逐字「你三口两口把茯苓吃了下去。\n」并销毁。
20. **`npc/obj/jitui.c` `finish_eat`**：UCL 补 `food_remaining = 4`、`finish_eat_to = "quanzhen:jitui_bone"`，并新增 `items "jitui_bone"`（啃得精光的鸡腿骨头）。
21. **`npc/obj/tie-ling.c` `init` / `dest`**：UCL 补 `despawn_after = 1800`；`Item.Meta` 与 `Loader.parse_item_meta/2` 新增 `despawn_after` 字段；`Room.add_item/2` 调用 `Room.schedule_item_despawn/3`，按秒经 `:timer.apply_after/4` 销毁房间实例（对应 `call_out("dest", 1800)`）。
22. **其余 19 块 `npc/obj/*.c`**（`baozi`、`bottle`、`cloth`、`daodejing-i/ii`、`egg`、`gangdao`、`gangjian`、`goupi`、`grayrobe`、`greenrobe`、`greyrobe`、`jinduan`、`jiudai`、`junfu`、`kaoya`、`stick`、`tiejia`）+`obj/*.c`（`bowl`、`rice`）：均为 `create()` 的 `clonep()` 蓝图/副本属性分支，静态属性已由 UCL 覆盖，无行为缺口。

## 已知差异（非缺口）

- `chanfang3` 的 LPC `start_busy(jingxiu, halt_jingxiu)` 心跳回调链在本引擎无对应调度器，`run/2` 在同一回合推进至 `potential_cost` 耗尽；`tick/1` 与 `halt/2` 保留原版语义供中断路径与直接调用。
- `tie_ling` `call_out("dest", 1800)` 的定时销毁已按房间落点接上 `Room.add_item/2`；LPC 原版无生成该令牌的房间/任务脚本，故实例背包侧销毁路径暂无触发点。
- `seller` / `zhangyao` 的 NPC `query_temp()` 以房间 state 持久化，与本项目既有 NPC 状态机一致；`quanzhen_seller/count` 初值 3 与 `InquiryHandlers.HerbSeller` 的 `initial_count` 对齐。

## 验证结果

- `python scripts/validate_ucl.py data/world/quanzhen.ucl` ✅ All checks passed。
- `python scripts/validate_ucl.py data/world/clone_lib.ucl` ✅ All checks passed。
- `mix compile` EXIT 0（无新增警告）。
- `mix format --check-formatted` 本批新增/主要改动 `.ex`/`.exs` 文件全过。
- 定向测试：`test/kantele/world/quanzhen_comments_test.exs`、`test/kantele/world/room_action_handlers_test.exs`（含新增 25 tests）。
- `data/world/quanzhen.comments.txt` 已清空。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/quanzhen.ucl` | `baishulin4`/`shantang` state、`laojundian` guarded_exit、`bing` engage（合并重复）、`seller`/`zhangyao` accept、四味药 `only_do_effect`、`jitui` 食物数据 + `jitui_bone`、`tie_ling despawn_after`；清空 `.comments.txt` |
| UCL | `data/world/clone_lib.ucl` | `quanzhen_qiu.meta.guarder.family = "全真教"` |
| 引擎 | `lib/kantele/world/item.ex` | `Item.Meta` 补 `despawn_after` |
| 引擎 | `lib/kantele/world/loader.ex` | `parse_item_meta/2` 读 `despawn_after`；`parse_accept_rules/1` 白名单加 `quanzhen_seller` / `quanzhen_zhangyao` |
| 引擎 | `lib/kantele/world/room.ex` | `quanzhen_jingxiushi_veto/4`；`GiveRequestEvent.from_temp_tmark_yao`；`schedule_item_despawn/3` 与 `add_item/2` 接入 |
| 引擎 | `lib/kantele/world/room_leave_handlers.ex` | `"quanzhen:kedian2"` 离房清 `rent_paid` |
| 引擎 | `lib/kantele/world/room_action_handlers.ex` | 注册 `baishulin4`/`chanfang3`/`liangong`/`shantang` 四个房间动作 |
| 引擎 | `lib/kantele/world/item_eats.ex` | `QuanzhenGao` / `QuanzhenShanshen` / `QuanzhenShouwu` / `QuanzhenFuling` |
| 引擎 | `lib/kantele/npc/engage_rule.ex` | `dynamic_decide` 加 `Kantele.NPC.QuanzhenBing` |
| 引擎 | `lib/kantele/world/npc_init.ex` | 接入 `NpcInit.Quanzhen` |
| 引擎 | `lib/kantele/character/events/give_event.ex` | 两个 accept kind 分发、`rule_hit`、`grant_items/2` |
| 引擎（新增） | `lib/kantele/world/room_actions/quanzhen/baishulin4/kan.ex` | `do_kan` |
| 引擎（新增） | `lib/kantele/world/room_actions/quanzhen/chanfang3/jingxiu.ex` | `do_jingxiu` / `tick` / `halt` |
| 引擎（新增） | `lib/kantele/world/room_actions/quanzhen/liangong/practice.ex` | `do_strike` / `do_finger` |
| 引擎（新增） | `lib/kantele/world/room_actions/quanzhen/shantang/serve.ex` | `do_serve` |
| 引擎（新增） | `lib/kantele/npc/quanzhen_bing.ex` | `accept_fight` 播报 |
| 引擎（新增） | `lib/kantele/world/npc_init/quanzhen.ex` | `bing` / `wujiang` killer `init` |
| 引擎（新增） | `lib/kantele/world/quanzhen_seller_accept.ex` | `seller.accept_object` |
| 引擎（新增） | `lib/kantele/world/quanzhen_zhangyao_accept.ex` | `zhangyao.accept_object` |
| 测试（新增） | `test/kantele/world/quanzhen_comments_test.exs` | 25 tests |
| 测试 | `test/kantele/world/room_action_handlers_test.exs` | 同步精确房间清单 |
