# wanjiegu.comments.txt 迁移记录（#53，822 行 / 47 块）

`data/world/wanjiegu.comments.txt` 共 822 行，47 个 LPC 源文件块（房间 7、NPC 4、装备/物品 36），已逐块对照 LPC 源码、UCL 数据和 Elixir 引擎核对。

## 本轮实现与补齐（按主题）

### 一、房间（7 块）

1. **`backyard.c` `do_push` / `pushstone` / `check_trigger` / `reset`**：新增 `Kantele.World.RoomActions.Wanjiegu.Backyard.Push`，注册为 `"wanjiegu:backyard"` 的 `"do_push"`（UCL 已有 `actions.push = "do_push"`）。门序按 LPC 逐条对齐：`is_busy` → 「你的上一个动作还没有完成！」；缺参 → 「你要干什么？」；非 `rock` → `:not_handled`；`query_str() < 25` → 「你的力气太小了，用点内力试试看！」；否则播 `$N气运丹田，发内力推动大石头。`，2 秒后经 `:timer.apply_after/4` + `trap/effect` 回调 `pushstone/4` 播「大石头动了一下。」、扣 `neili_factor` 内力、房间 `trigger + 1`；同步调用 `check_trigger/2`，`trigger == 9 && !exits/north` 时开 `north -> wanjiegu:stone_room`、播「大石终于被推开了，露出通向石屋的通道。」、清 `trigger`。`reset/1` 清 `trigger` 与 `north`。
   - **原版两处细节忠实保留**：① 全 LPC 树仅本文件读 `neili_factor`，无任何 `set("neili_factor", ...)`，故恒为 0，「你的内力不够了，休息一会再推吧！」在原版不可达；本实现读 `meta.env["neili_factor"]`（缺省 0），数据补上即生效。② `do_push` 在 `call_out("pushstone", 2, me)` 后同步 `check_trigger()`，而 `pushstone` 不调 `check_trigger()`，故第 9 次推的计数在 2 秒后到 9，实际要第 10 次推才开通道；`start_busy(2)` 紧跟 `stop_busy()` 亦按原版立即清空。
2. **`drug_room.c` `reset`**：石臼 `wanjiegu:mortar` 按 LPC `sizeof(inv) != 1` 时清空并 50% 概率装入 `wanjiegu:x_drug`（「阴阳合和散」）。UCL 补 `no_shown = 1`；装填在 `RoomItemInit.on_enter/3` 的 `ensure_wanjiegu_container_init/1` 中按 `meta["init"]` 一次性执行。
3. **`right_room.c` `reset`**：同 2，容器 `wanjiegu:cao`、产物 `wanjiegu:flower`（「绝情花」）；UCL 补 `no_shown = 1`。
4. **`entrance.c` `do_push` / `close_passage`**：既有 `RoomActions.Wanjiegu.Entrance.Push`（`pushaside 草丛/grass` 开 `enter -> tree_hole`，10 秒自关），本轮把关闭文案对齐 LPC 原文「一阵风吹来，长草将树洞盖住了。」。
5. **`grassland.c` `do_knock` / `close_passage`**：既有 `RoomActions.Wanjiegu.Grassland.Knock`（`knock 段/duan` 开 `north -> xiaoting`，10 秒自关）已等价覆盖。
6. **`tree_hole.c` `do_pull` / `close_passage`**：既有 `RoomActions.Wanjiegu.TreeHole.Pull`（`pull 大铁环/ring` 开 `enter -> tunnel1`，10 秒自关）已等价覆盖。
7. **`stone_room.c` `do_give`**：仅有一条 `int do_give(object me, object obj, object who);` 前向声明，无函数体且 `replace_program(ROOM)`，无行为缺口。

### 二、NPC（4 块）

8. **`monk.c` `savemu`**：UCL `characters.monk.inquiries` 中 `"救人"`/`"救木婉清"`/`"help"` 的 `"(: savemu :)"` 改为 `{ kind = "wanjiegu_savemu" }`；新增 `Kantele.World.InquiryHandlers.WanjieguMonkSavemu`（`InquiryHandlers` 注册 `"wanjiegu_savemu"`）。同房有 `duan:duanyq`（段延庆）时播「黄眉大师说道：好吧，你拿解药给木姑娘，我来缠住段延庆。」并经 `npc/call-out` 投 `fight_duan/1` 回 NPC 进程，由 `NpcAttack.kill_ob/2` 发双向 `combat/start`；否则播「黄眉大师说道：木姑娘在里面，快拿解药给她。」。
9. **`mu.c` `accept_object` / `do_give`**：UCL `characters.mu.accept` 由错误的泛 `any` 拒绝规则改为 `[{ kind = "wanjiegu_flower" }]`，并在 `Loader.parse_accept_rules/1` 白名单加入 `"wanjiegu_flower"` / `"wanjiegu_diao"`（否则新 kind 会被解析为 `nil` 静默丢弃，运行期收受规则不可达）；新增 `Kantele.World.WanjieguMuAccept`（`GiveEvent` 注册 `{:wanjiegu_flower}`）。非绝情花拒收；收「绝情花」播 `$N拿出一朵绝情花给木婉清。`、`CallOut.schedule(..., 1, ...)` 回调 `do_give/2`、回执消耗物品实例。`do_give/2` 播四段文案（服药解除阴阳合和散 / 道谢离别 / 彩菱飞出 / 脚步声远去），按 `random(60)+20` / `random(30)+20` 给玩家加 `combat_exp` 与 `potential`（`TrapEvent.apply_effect` 新增 `:potential` 分支），并从房间移除木婉清实例（`destruct(this_object())`）。
10. **`zhong.c` `init`**：新增 `Kantele.World.NpcInit.Wanjiegu`（`NpcInit.init/3` 接入），玩家进屋播「钟万仇对{name}说道：想要救木婉清？你去死吧！\n」并经 `CallOut.schedule(..., 0, ...)` 投 `kill_ob/3` 回 NPC 进程双向开战。
11. **`zhongling.c` `init` / `accept_object` / `die`**：
    - `init()`：`WanjieguNpcInit` 播「钟灵对{name}说道：快去救木姐姐，木姐姐被关在后面的石屋里！\n」，不开战。
    - `accept_object()`：UCL `characters.zhongling.accept` 改为 `[{ kind = "wanjiegu_diao" }]`；新增 `Kantele.World.WanjieguZhonglingAccept`（`GiveEvent` 注册 `{:wanjiegu_diao}`），收「闪电貂」私发两句「谢谢你帮我找回了闪电貂！」「下次你见到段誉时，告诉他我已经回家了。」并消耗物品。
      - **原版不可达分支**：`if(!sizeof(inv)) for(i=0; i<sizeof(inv); i++)` 循环体永不执行，且体内 `tell_object("who, 钟灵脱下一双绣花鞋。\n")` 把字符串当对象传；全 LPC 树亦无名为「闪电貂」的物品定义。故「脱绣花鞋带给段誉」在原版不可达，这里不发明行为。
    - `die()`：`CombatEvent.enemy_died/2` 在击杀 `钟灵` 时经 `PlayerMeta.put_temp(meta, "marks/murder_zhongling", 1)` 置位临时标记，对应 `killer->set_temp("marks/murder_zhongling", 1)`。

### 三、装备与物品（36 块）

12. 33 个 `npc/obj/*.c` 与 `obj/*.c` 块（`belt`、`blake_cloth`、`boots`、`bu_shoes`、`cloth`、`color_dress`、`dress`、`feature`、`fu_cloth`、`gui_dress`、`hat`、`jade_belt`、`liu_dress`、`marry_dress`、`mini_dress`、`moon_dress`、`muyu`、`pink_cloth`、`pink_dress`、`qi_dress`、`qing_cloth`、`red_dress`、`scarf`、`sha_dress`、`shoes`、`shoes2`、`tie_gan`、`xian_cloth`、`xiu_cloth`、`xiu_scarf`、`yan_dress`、`zi_dress`、`cao`、`flower`、`mortar`、`x_drug`）中的 `# if (clonep()) → else` 均为 LPC 蓝图/副本属性模板（`set_default_object(__FILE__)`），静态属性已由 UCL `characters`/`items` 等价覆盖，无行为缺口。
13. `feature.c::query_autoload()` 返回 1：LPC 由 `feature/autoload.c::save_autoload` 在玩家存盘时按 `query_autoload` 决定哪些物品写进 `autoload` 列表；ex 的 `Records.save/1` 直接持久化全部 `inventory` 物品实例，语义上更宽（不会漏存），无需单独字段。
14. `cao.c` / `mortar.c` 的 `no_shown = 1` 已补入 UCL；`no_get = 1`、`value`、`weight` 原本已在 UCL 中。

## 已知差异（非缺口）

- `grassland.c::do_knock` 与 `tree_hole.c::do_pull` 的既有实现对错词/无参渲染「你要敲什么？」「你要拉什么？」，而 LPC 为 `return 0`（静默放行）；为保持既有测试与历史批次一致性未改，属提示文案差异。
- `entrance.c::do_push` 的既有实现走 `RoomActions.Push.reveal`，关闭定时器 key 为 `exit_timer:push`（而非 `exit_timer:knockpull:<room>`），运行期开门/关出口行为等价。
- UCL `rooms.hall` 的 `up = stone_room` 与 `rooms.stone_room` 的 `down = hall` 是转换器按全图补齐的额外出口，原版 `hall.c`/`stone_room.c` 没有；本轮未改动既有出口数据。
- LPC `give.c::do_give` 在调用 `accept_object` 前会先广播一次通用 `$N拿出<obj>给$n。`；ex 的 `GiveCommand` 无该通用广播，故木婉清/钟灵收受时只出现 `accept_object` 自有的那一句（不重复两遍）。

## 变更文件清单

| 类型 | 文件 | 内容 |
|---|---|---|
| UCL | `data/world/wanjiegu.ucl` | `monk.inquiries` → `wanjiegu_savemu`；`mu.accept` → `wanjiegu_flower`；`zhongling.accept` → `wanjiegu_diao`；`cao`/`mortar` 补 `no_shown = 1` |
| 引擎 | `lib/kantele/world/room_actions/wanjiegu/backyard/push.ex`（新增） | `do_push`/`pushstone`/`check_trigger`/`reset` |
| 引擎 | `lib/kantele/world/room_actions/wanjiegu/entrance/push.ex` | 关闭文案对齐 LPC |
| 引擎 | `lib/kantele/world/room_action_handlers.ex` | 注册 `"wanjiegu:backyard"` `"do_push"` |
| 引擎 | `lib/kantele/world/room_item_init.ex` | `ensure_wanjiegu_container_init/1`（石臼/药草装填） |
| 引擎 | `lib/kantele/world/inquiry_handlers/wanjiegu_monk_savemu.ex`（新增） | `savemu()` |
| 引擎 | `lib/kantele/world/inquiry_handlers.ex` | 注册 `"wanjiegu_savemu"` |
| 引擎 | `lib/kantele/world/wanjiegu_mu_accept.ex`（新增） | `mu.c::accept_object` / `do_give` |
| 引擎 | `lib/kantele/world/wanjiegu_zhongling_accept.ex`（新增） | `zhongling.c::accept_object` |
| 引擎 | `lib/kantele/character/events/give_event.ex` | 注册 `{:wanjiegu_flower}` / `{:wanjiegu_diao}` |
| 引擎 | `lib/kantele/world/loader.ex` | `parse_accept_rules/1` 白名单加入 `"wanjiegu_flower"` / `"wanjiegu_diao"` |
| 引擎 | `lib/kantele/character/events/trap_event.ex` | `{:add, :potential, delta}` 支持 |
| 引擎 | `lib/kantele/world/npc_init/wanjiegu.ex`（新增） | `zhong.c` / `zhongling.c::init()` |
| 引擎 | `lib/kantele/world/npc_init.ex` | 接入 `wanjiegu_init?/2` |
| 引擎 | `lib/kantele/character/events/combat_event.ex` | `enemy_died/2` 置 `marks/murder_zhongling` |
| 测试 | `test/kantele/world/wanjiegu_comments_test.exs`（新增） | #53 定向回归 19 tests |
| 测试 | `test/kantele/world/room_action_handlers_test.exs` | 同步已注册房间清单（含 `"wanjiegu:backyard"` 与历史批次房间） |

## 验收

- `python scripts/validate_ucl.py data/world/wanjiegu.ucl` → ✅ All checks passed。
- `mix compile` → exit 0。
- 定向回归：`test/kantele/world/wanjiegu_comments_test.exs`、`room_action_handlers_test.exs`、`room_actions_push_test.exs`、`room_actions_knock_pull_test.exs`、`accept_rule_plumbing_test.exs` → **91 tests, 0 failures**。
